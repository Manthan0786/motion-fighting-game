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
        udpSender.start()
    }

    deinit {
        heartbeatTimer?.invalidate()
        udpSender.stop()
    }

    func refreshCameras() {
        cameras = CameraDiscovery.discoverCameras()
        if selectedMacCameraID == nil { selectedMacCameraID = macCameras.first?.id }
        if selectediPhoneCameraID == nil { selectediPhoneCameraID = iPhoneCameras.first?.id }
    }

    func requestCameraAccess() async {
        let granted = await AVCaptureDevice.requestAccess(for: .video)
        permissionGranted = granted
        if !granted {
            errorMessage = "Camera permission denied. Enable in System Settings → Privacy → Camera."
        }
    }

    func startSelectedCamera() {
        Task {
            await requestCameraAccess()
            guard permissionGranted else { return }
            guard let info = resolvedSelectedDevice else {
                errorMessage = activeCameraSource == .continuityiPhone
                    ? "No Continuity iPhone camera found. Connect iPhone or use MacBook camera."
                    : "No Mac built-in camera found."
                return
            }
            do {
                metrics.reset()
                try captureService.configure(device: info.device)
                captureService.start()
                trackingEvaluator.reset()
                startHeartbeatIfNeeded()
                errorMessage = nil
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func stopCamera() {
        captureService.stop()
        heartbeatTimer?.invalidate()
        heartbeatTimer = nil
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