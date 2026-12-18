import AVFoundation
import Combine
import Foundation
import QuartzCore

@MainActor
final class TrackingViewModel: ObservableObject, CameraFrameSink {
    @Published var cameras: [CameraDeviceInfo] = []
    @Published var selectedMacCameraID: String?
    @Published var selectediPhoneCameraID: String?
    @Published var activeCameraSource: CameraSourceChoice = .macBuiltIn
    @Published var poseMode: PoseStreamMode = .vision3D
    @Published var showDebugSkeletonLabels = true
    @Published var udpStreamingEnabled = true
    @Published var applyCalibrationToUDP = false
    @Published var errorMessage: String?
    @Published var lastPose: PoseProcessingResult?
    @Published var permissionGranted = false
    @Published private(set) var cameraAuthorizationStatus: AVAuthorizationStatus = .notDetermined
    @Published private(set) var cameraStatusMessage: String?
    @Published private(set) var cameraFeedActive = false
    @Published private(set) var trackingQuality: TrackingQuality = .lost
    @Published private(set) var trackingDetail = "—"
    @Published private(set) var trainingGuidance: PoseTrainingGuidance = .none

    let captureService = CameraCaptureService()
    let metrics = PerformanceMetrics()
    let calibration = CalibrationSession()

    private let poseProcessor = BodyPoseProcessor()
    private let udpSender = PoseUDPSender()
    private var udpSequence: UInt64 = 0
    private var trackingEvaluator = TrackingStateEvaluator()
    private var wasRunningBeforeSwitch = false
    private var heartbeatTimer: Timer?
    private var cameraHealthTimer: Timer?

    enum CameraSourceChoice: String, CaseIterable, Identifiable {
        case macBuiltIn = "MacBook camera"
        case continuityiPhone = "iPhone (Continuity)"

        var id: String { rawValue }
    }

    var macCameras: [CameraDeviceInfo] {
        cameras.filter { $0.category == .macBuiltIn }
    }

    var iPhoneCameras: [CameraDeviceInfo] {
        cameras.filter { $0.isContinuityiPhone }
    }

    var resolvedSelectedDevice: CameraDeviceInfo? {
        switch activeCameraSource {
        case .macBuiltIn:
            if let id = selectedMacCameraID {
                return macCameras.first { $0.id == id }
            }
            return macCameras.first
        case .continuityiPhone:
            if let id = selectediPhoneCameraID {
                return iPhoneCameras.first { $0.id == id }
            }
            return iPhoneCameras.first
        }
    }

    init() {
        captureService.frameSink = self
        captureService.onDeviceDisconnected = { [weak self] message in
            Task { @MainActor in self?.errorMessage = message }
        }
        refreshCameras()
        syncAuthorizationStatus()
        udpSender.start()
        ProcessShutdownCoordinator.registerShutdown { [weak self] in
            self?.shutdownForTermination()
        }
    }

    deinit {
        heartbeatTimer?.invalidate()
        cameraHealthTimer?.invalidate()
        udpSender.stop()
    }

    func shutdownForTermination() {
        heartbeatTimer?.invalidate()
        heartbeatTimer = nil
        cameraHealthTimer?.invalidate()
        cameraHealthTimer = nil
        captureService.shutdownSynchronously()
        udpSender.stopSynchronously()
        captureService.frameSink = nil
    }

    var cameraPrivacyAppLabel: String { CameraAuthorization.privacySettingsAppLabel() }

    var cameraAuthorizationDescription: String {
        switch cameraAuthorizationStatus {
        case .authorized: return "Allowed"
        case .denied: return "Denied"
        case .restricted: return "Restricted"
        case .notDetermined: return "Not requested yet"
        @unknown default: return "Unknown"
        }
    }

    var cameraVideoFeedDescription: String {
        if cameraFeedActive {
            return String(format: "Live (FPS %.1f)", captureService.reportedFPS)
        }
        if captureService.isRunning {
            return String(format: "No frames (FPS %.1f)", captureService.reportedFPS)
        }
        return "Preview stopped"
    }

    func onAppear() {
        refreshCameras()
        syncAuthorizationStatus()
        startCameraHealthTimerIfNeeded()
    }

    func refreshCameras() {
        cameras = CameraDiscovery.discoverCameras()
        if selectedMacCameraID == nil { selectedMacCameraID = macCameras.first?.id }
        if selectediPhoneCameraID == nil { selectediPhoneCameraID = iPhoneCameras.first?.id }
        if cameras.isEmpty, cameraStatusMessage == nil {
            cameraStatusMessage = CameraAuthorization.emptyDeviceListMessage()
        }
    }

    func syncAuthorizationStatus() {
        let status = CameraAuthorization.videoStatus()
        cameraAuthorizationStatus = status
        permissionGranted = status == .authorized
        if status == .denied || status == .restricted {
            cameraStatusMessage = CameraAuthorization.deniedMessage()
        }
    }

    func requestCameraAccess() async {
        let status = CameraAuthorization.videoStatus()
        if status == .authorized {
            permissionGranted = true
            cameraAuthorizationStatus = .authorized
            cameraStatusMessage = nil
            return
        }
        if status == .denied || status == .restricted {
            permissionGranted = false
            cameraAuthorizationStatus = status
            errorMessage = CameraAuthorization.deniedMessage()
            cameraStatusMessage = errorMessage
            return
        }
        let granted = await CameraAuthorization.requestVideoAccess()
        permissionGranted = granted
        cameraAuthorizationStatus = CameraAuthorization.videoStatus()
        if !granted {
            errorMessage = CameraAuthorization.deniedMessage()
            cameraStatusMessage = errorMessage
        } else {
            errorMessage = nil
            cameraStatusMessage = nil
            refreshCameras()
        }
    }

    func startSelectedCamera() {
        Task {
            syncAuthorizationStatus()
            if cameraAuthorizationStatus == .notDetermined {
                await requestCameraAccess()
            }
            guard permissionGranted else {
                errorMessage = errorMessage ?? CameraAuthorization.deniedMessage()
                cameraStatusMessage = errorMessage
                return
            }
            guard let info = resolvedSelectedDevice else {
                errorMessage = activeCameraSource == .continuityiPhone
                    ? "No Continuity iPhone camera found. Connect iPhone or use MacBook camera."
                    : "No Mac built-in camera found."
                cameraStatusMessage = CameraAuthorization.emptyDeviceListMessage()
                return
            }
            do {
                metrics.reset()
                cameraStatusMessage = nil
                try captureService.configure(device: info.device)
                captureService.start()
                trackingEvaluator.reset()
                startHeartbeatIfNeeded()
                startCameraHealthTimerIfNeeded()
                errorMessage = nil
                lastPose = nil
                trackingQuality = .lost
                trackingDetail = "Waiting for camera frames…"
            } catch {
                errorMessage = error.localizedDescription
                cameraStatusMessage = error.localizedDescription
            }
        }
    }

    func stopCamera() {
        captureService.stop()
        heartbeatTimer?.invalidate()
        heartbeatTimer = nil
        cameraHealthTimer?.invalidate()
        cameraHealthTimer = nil
        cameraFeedActive = false
        trackingDetail = "Preview stopped"
    }

    private func startCameraHealthTimerIfNeeded() {
        cameraHealthTimer?.invalidate()
        cameraHealthTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.evaluateCameraHealth() }
        }
    }

    private func evaluateCameraHealth() {
        let delivering = captureService.isDeliveringVideoFrames
        cameraFeedActive = delivering

        guard captureService.isRunning else {
            cameraStatusMessage = nil
            return
        }

        if !permissionGranted {
            cameraStatusMessage = CameraAuthorization.deniedMessage()
            return
        }

        let warmup = captureService.sessionStartHostTime > 0
            && CACurrentMediaTime() - captureService.sessionStartHostTime < 2.0
        if delivering {
            cameraStatusMessage = nil
            if trackingDetail == "Waiting for camera frames…" {
                trackingDetail = "Camera live — point at body for Vision 3D"
            }
            return
        }
        if warmup {
            return
        }

        cameraStatusMessage = CameraAuthorization.noFramesMessage(fps: captureService.reportedFPS)
        if !captureService.session.isRunning {
            cameraStatusMessage = (cameraStatusMessage ?? "") + " Capture session failed to start."
        }
    }

    private func startHeartbeatIfNeeded() {
        heartbeatTimer?.invalidate()
        heartbeatTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.sendHeartbeatIfNeeded() }
        }
    }

    private func sendHeartbeatIfNeeded() {
        guard udpStreamingEnabled, captureService.isRunning else { return }
        guard let device = resolvedSelectedDevice else { return }
        guard lastPose == nil || lastPose?.trackingQuality == .lost else { return }
        emitUDP(
            pose: lastPose ?? emptyLostPose(),
            cameraUniqueID: device.uniqueID,
            captureTime: CACurrentMediaTime()
        )
    }

    private func emptyLostPose() -> PoseProcessingResult {
        PoseProcessingResult(
            mode: .vision3D,
            joints: [],
            samples3D: [],
            boneConnections: [],
            jointCount: 0,
            supportedJointNames: [],
            processingSeconds: 0,
            captureHostTime: CACurrentMediaTime(),
            pipelineLatencySeconds: 0,
            observationAvailable: false,
            trackingQuality: .lost,
            trackingDetail: "heartbeat",
            missingRequiredJoints: [],
            coordinateNotes: "",
            heightEstimationNote: ""
        )
    }

    private func emitUDP(pose: PoseProcessingResult, cameraUniqueID: String, captureTime: TimeInterval) {
        guard udpStreamingEnabled else { return }
        udpSequence += 1
        let packet = PosePacketBuilder.make(
            sequence: udpSequence,
            captureTime: captureTime,
            sendTime: CACurrentMediaTime(),
            camera: resolvedSelectedDevice,
            pose: pose,
            calibrationApplied: applyCalibrationToUDP && calibration.profile != nil,
            calibratedProfile: calibration.profile
        )
        udpSender.send(packet)
    }

    func switchCameraSourceAndRestart() {
        wasRunningBeforeSwitch = captureService.isRunning
        stopCamera()
        if wasRunningBeforeSwitch {
            startSelectedCamera()
        }
    }

    func applyHotCameraSwitch() {
        guard captureService.isRunning else { return }
        startSelectedCamera()
    }

    func startCalibration() {
        guard let device = resolvedSelectedDevice else {
            errorMessage = "Select a camera before calibration."
            return
        }
        guard captureService.isRunning else {
            errorMessage = "Start preview before calibration."
            return
        }
        calibration.beginCapture(cameraUniqueID: device.uniqueID) { [weak self] in
            self?.lastPose
        }
    }

    nonisolated func captureService(
        _ service: CameraCaptureService,
        didOutput sampleBuffer: CMSampleBuffer,
        hostTime: TimeInterval
    ) {
        Task { @MainActor in
            metrics.updateCameraFPS(service.reportedFPS)
            cameraFeedActive = service.isDeliveringVideoFrames
            guard service.isDeliveringVideoFrames else { return }
            guard metrics.beginPoseFrame() else { return }
            poseProcessor.process(
                sampleBuffer: sampleBuffer,
                captureHostTime: hostTime,
                mode: poseMode,
                showDebugLabels: showDebugSkeletonLabels
            ) { result in
                let evaluated = self.trackingEvaluator.evaluate(
                    observationAvailable: result.observationAvailable,
                    detectedJointKeys: Set(result.samples3D.map(\.id)),
                    mode: result.mode
                )
                let merged: PoseProcessingResult
                if result.mode == .vision3D {
                    self.trackingQuality = evaluated.0
                    self.trackingDetail = evaluated.1
                    merged = PoseProcessingResult(
                        mode: result.mode,
                        joints: result.joints,
                        samples3D: result.samples3D,
                        boneConnections: result.boneConnections,
                        jointCount: result.jointCount,
                        supportedJointNames: result.supportedJointNames,
                        processingSeconds: result.processingSeconds,
                        captureHostTime: result.captureHostTime,
                        pipelineLatencySeconds: result.pipelineLatencySeconds,
                        observationAvailable: result.observationAvailable,
                        trackingQuality: evaluated.0,
                        trackingDetail: evaluated.1,
                        missingRequiredJoints: evaluated.2,
                        coordinateNotes: result.coordinateNotes,
                        heightEstimationNote: result.heightEstimationNote
                    )
                } else {
                    self.trackingQuality = result.trackingQuality
                    self.trackingDetail = result.trackingDetail
                    merged = result
                }
                self.lastPose = merged
                self.trainingGuidance = PoseTrainingGuidanceAnalyzer.analyze(
                    pose: merged,
                    trackingQuality: self.trackingQuality,
                    calibrationUpperBodyOnly: self.calibration.profile?.coverage == .upperBodyOnly
                )
                self.metrics.endPoseFrame(
                    processingSeconds: merged.processingSeconds,
                    pipelineSeconds: merged.pipelineLatencySeconds
                )
                if let device = self.resolvedSelectedDevice {
                    self.emitUDP(pose: merged, cameraUniqueID: device.uniqueID, captureTime: merged.captureHostTime)
                }
            }
        }
    }
}