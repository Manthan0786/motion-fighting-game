import AVFoundation
import Combine
import Foundation

@MainActor
final class TrackingViewModel: ObservableObject, CameraFrameSink {
    @Published var cameras: [CameraDeviceInfo] = []
    @Published var selectedCameraID: String?
    @Published var poseMode: PoseStreamMode = .vision3D
    @Published var errorMessage: String?
    @Published var lastPose: PoseProcessingResult?
    @Published var permissionGranted = false

    let captureService = CameraCaptureService()
    let metrics = PerformanceMetrics()
    private let poseProcessor = BodyPoseProcessor()

    init() {
        captureService.frameSink = self
        refreshCameras()
    }

    func refreshCameras() {
        cameras = CameraDiscovery.discoverCameras()
        if selectedCameraID == nil {
            selectedCameraID = cameras.first?.id
        }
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
            guard let id = selectedCameraID,
                  let info = cameras.first(where: { $0.id == id })
            else {
                errorMessage = "No camera selected."
                return
            }
            do {
                metrics.reset()
                try captureService.configure(device: info.device)
                captureService.start()
                errorMessage = nil
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func stopCamera() {
        captureService.stop()
    }

    nonisolated func captureService(
        _ service: CameraCaptureService,
        didOutput sampleBuffer: CMSampleBuffer,
        hostTime: TimeInterval
    ) {
        Task { @MainActor in
            metrics.updateCameraFPS(service.reportedFPS)
            guard metrics.beginPoseFrame() else { return }
            poseProcessor.process(sampleBuffer: sampleBuffer, captureHostTime: hostTime, mode: poseMode) { result in
                self.lastPose = result
                self.metrics.endPoseFrame(
                    processingSeconds: result.processingSeconds,
                    pipelineSeconds: result.pipelineLatencySeconds
                )
            }
        }
    }
}