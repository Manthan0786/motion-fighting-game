import Foundation
import QuartzCore

/// Rolling stats for Milestone 0 measurements (internal pipeline, not glass-to-glass).
final class PerformanceMetrics: ObservableObject {
    @Published private(set) var cameraFPS: Double = 0
    @Published private(set) var poseUpdatesPerSecond: Double = 0
    @Published private(set) var droppedPoseFrames: Int = 0
    @Published private(set) var poseInFlight: Bool = false

    @Published private(set) var lastProcessingMs: Double = 0
    @Published private(set) var medianProcessingMs: Double = 0
    @Published private(set) var p95ProcessingMs: Double = 0
    @Published private(set) var medianPipelineMs: Double = 0
    @Published private(set) var p95PipelineMs: Double = 0

    private var processingSamples: [Double] = []
    private var pipelineSamples: [Double] = []
    private let maxSamples = 240

    private var poseCounter = 0
    private var poseWindowStart = TimeInterval(0)

    func updateCameraFPS(_ fps: Double) {
        cameraFPS = fps
    }

    func beginPoseFrame() -> Bool {
        if poseInFlight {
            droppedPoseFrames += 1
            return false
        }
        poseInFlight = true
        return true
    }

    func endPoseFrame(processingSeconds: TimeInterval, pipelineSeconds: TimeInterval) {
        poseInFlight = false
        let procMs = processingSeconds * 1000
        let pipeMs = pipelineSeconds * 1000
        lastProcessingMs = procMs
        append(&processingSamples, procMs)
        append(&pipelineSamples, pipeMs)
        medianProcessingMs = Self.median(processingSamples)
        p95ProcessingMs = Self.percentile(processingSamples, 0.95)
        medianPipelineMs = Self.median(pipelineSamples)
        p95PipelineMs = Self.percentile(pipelineSamples, 0.95)

        poseCounter += 1
        let now = CACurrentMediaTime()
        if poseWindowStart == 0 { poseWindowStart = now }
        let elapsed = now - poseWindowStart
        if elapsed >= 1.0 {
            poseUpdatesPerSecond = Double(poseCounter) / elapsed
            poseCounter = 0
            poseWindowStart = now
        }
    }

    func reset() {
        processingSamples = []
        pipelineSamples = []
        droppedPoseFrames = 0
        poseCounter = 0
        poseWindowStart = 0
        poseInFlight = false
        cameraFPS = 0
        poseUpdatesPerSecond = 0
        lastProcessingMs = 0
        medianProcessingMs = 0
        p95ProcessingMs = 0
        medianPipelineMs = 0
        p95PipelineMs = 0
    }

    func exportSnapshot() -> [String: Any] {
        [
            "camera_fps": cameraFPS,
            "pose_updates_per_second": poseUpdatesPerSecond,
            "dropped_pose_frames": droppedPoseFrames,
            "last_processing_ms": lastProcessingMs,
            "median_processing_ms": medianProcessingMs,
            "p95_processing_ms": p95ProcessingMs,
            "median_pipeline_ms": medianPipelineMs,
            "p95_pipeline_ms": p95PipelineMs,
        ]
    }

    private func append(_ array: inout [Double], _ value: Double) {
        array.append(value)
        if array.count > maxSamples {
            array.removeFirst(array.count - maxSamples)
        }
    }

    private static func median(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let mid = sorted.count / 2
        if sorted.count.isMultiple(of: 2) {
            return (sorted[mid - 1] + sorted[mid]) / 2
        }
        return sorted[mid]
    }

    private static func percentile(_ values: [Double], _ p: Double) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let idx = min(sorted.count - 1, max(0, Int((Double(sorted.count) * p).rounded(.down))))
        return sorted[idx]
    }
}