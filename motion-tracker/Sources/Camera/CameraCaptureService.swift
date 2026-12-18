import AVFoundation
import CoreMedia
import Foundation
import Combine
import QuartzCore

protocol CameraFrameSink: AnyObject {
    func captureService(
        _ service: CameraCaptureService,
        didOutput sampleBuffer: CMSampleBuffer,
        hostTime: TimeInterval
    )
}

/// AVFoundation capture with latest-frame semantics (drops if consumer is slow).
final class CameraCaptureService: NSObject, ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var activeFormatDescription = "—"
    @Published private(set) var reportedFPS: Double = 0
    @Published private(set) var depthAvailabilityNote = "—"
    @Published private(set) var lastFrameHostTime: TimeInterval = 0
    @Published private(set) var sessionStartHostTime: TimeInterval = 0

    weak var frameSink: CameraFrameSink?
    var onDeviceDisconnected: ((String) -> Void)?

    let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "camera.session", qos: .userInitiated)
    private let outputQueue = DispatchQueue(label: "camera.output", qos: .userInitiated)
    private var videoOutput: AVCaptureVideoDataOutput?
    private var currentDevice: AVCaptureDevice?
    private var frameCounter = 0
    private var fpsWindowStart = TimeInterval(0)
    private var isProcessingFrame = false

    override init() {
        super.init()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(deviceDisconnected(_:)),
            name: .AVCaptureDeviceWasDisconnected,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func deviceDisconnected(_ notification: Notification) {
        guard let device = notification.object as? AVCaptureDevice else { return }
        sessionQueue.async {
            self.stopLocked()
            DispatchQueue.main.async {
                self.onDeviceDisconnected?("Camera disconnected: \(device.localizedName). Select another source or reconnect.")
            }
        }
    }

    func configure(device: AVCaptureDevice) throws {
        try sessionQueue.sync {
            try configureLocked(device: device)
        }
    }

    private func configureLocked(device: AVCaptureDevice) throws {
        stopLocked()
        session.beginConfiguration()
        defer { session.commitConfiguration() }

        session.inputs.forEach { session.removeInput($0) }
        session.outputs.forEach { session.removeOutput($0) }
        videoOutput = nil

        if session.canSetSessionPreset(.high) {
            session.sessionPreset = .high
        } else if session.canSetSessionPreset(.medium) {
            session.sessionPreset = .medium
        }

        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else {
            throw CaptureError.cannotAddInput
        }
        session.addInput(input)
        currentDevice = device

        let video = AVCaptureVideoDataOutput()
        video.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ]
        video.alwaysDiscardsLateVideoFrames = true
        video.setSampleBufferDelegate(self, queue: outputQueue)
        guard session.canAddOutput(video) else {
            throw CaptureError.cannotAddOutput
        }
        session.addOutput(video)
        videoOutput = video

        if let connection = video.connection(with: .video), connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = true
        }

        let depthNote = CameraDiscovery.depthFormatSummary(for: device)
        let dims = CMVideoFormatDescriptionGetDimensions(device.activeFormat.formatDescription)
        let formatLine =
            "\(dims.width)×\(dims.height) @ \(device.activeFormat.videoSupportedFrameRateRanges.first?.maxFrameRate ?? 0) fps max (active)"
        DispatchQueue.main.async {
            self.depthAvailabilityNote = depthNote
            self.activeFormatDescription = formatLine
        }
    }

    func start() {
        sessionQueue.async {
            guard !self.session.isRunning else {
                DispatchQueue.main.async { self.isRunning = true }
                return
            }
            let startHost = CACurrentMediaTime()
            self.session.startRunning()
            DispatchQueue.main.async {
                self.isRunning = self.session.isRunning
                self.sessionStartHostTime = startHost
                if !self.session.isRunning {
                    self.reportedFPS = 0
                }
            }
        }
    }

    func stop() {
        sessionQueue.async { self.stopLocked() }
    }

    /// Call before process exit (signals / app terminate). Stops capture session on the session queue.
    func shutdownSynchronously() {
        sessionQueue.sync {
            videoOutput?.setSampleBufferDelegate(nil, queue: nil)
            stopLocked()
        }
        let apply = {
            self.isRunning = false
            self.reportedFPS = 0
            self.lastFrameHostTime = 0
            self.sessionStartHostTime = 0
        }
        if Thread.isMainThread {
            apply()
        } else {
            DispatchQueue.main.sync(execute: apply)
        }
    }

    private func stopLocked() {
        if session.isRunning {
            session.stopRunning()
        }
        DispatchQueue.main.async {
            self.isRunning = false
            self.reportedFPS = 0
            self.lastFrameHostTime = 0
            self.sessionStartHostTime = 0
        }
    }

    /// True when frames have arrived recently (camera alive; distinct from Vision body lost).
    var isDeliveringVideoFrames: Bool {
        guard isRunning, lastFrameHostTime > 0 else { return false }
        return CACurrentMediaTime() - lastFrameHostTime < 1.25
    }

    enum CaptureError: Error, LocalizedError {
        case cannotAddInput
        case cannotAddOutput

        var errorDescription: String? {
            switch self {
            case .cannotAddInput: return "Could not add camera input to capture session."
            case .cannotAddOutput: return "Could not add video output to capture session."
            }
        }
    }
}

extension CameraCaptureService: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        let hostTime = CACurrentMediaTime()
        frameCounter += 1
        if fpsWindowStart == 0 {
            fpsWindowStart = hostTime
        }
        let elapsed = hostTime - fpsWindowStart
        DispatchQueue.main.async {
            self.lastFrameHostTime = hostTime
        }
        if elapsed >= 1.0 {
            let fps = Double(frameCounter) / elapsed
            DispatchQueue.main.async { self.reportedFPS = fps }
            frameCounter = 0
            fpsWindowStart = hostTime
        }

        guard !isProcessingFrame else { return }
        isProcessingFrame = true
        frameSink?.captureService(self, didOutput: sampleBuffer, hostTime: hostTime)
        isProcessingFrame = false
    }
}