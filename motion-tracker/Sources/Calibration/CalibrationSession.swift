import Foundation
import simd
import Vision

enum CalibrationPhase: String, Equatable {
    case idle
    case instructNeutral
    case capturing
    case completed
    case failed
}

struct CalibratedBodyProfile: Equatable {
    let capturedAt: Date
    let cameraUniqueID: String
    let jointNeutral: [String: SIMD3<Float>]
    let bodyScaleMeters: Float
    let sampleCount: Int

    func normalizedDelta(for key: String, current: SIMD3<Float>) -> SIMD3<Float>? {
        guard let neutral = jointNeutral[key], bodyScaleMeters > 0 else { return nil }
        return (current - neutral) / bodyScaleMeters
    }
}

/// Session calibration: average neutral 3D root-relative translations over a short stable window.
@MainActor
final class CalibrationSession: ObservableObject {
    @Published private(set) var phase: CalibrationPhase = .idle
    @Published private(set) var profile: CalibratedBodyProfile?
    @Published private(set) var statusMessage = "Not calibrated"
    @Published private(set) var progress: Double = 0

    private var captureTask: Task<Void, Never>?
    private let targetSamples = 24
    private let maxWaitSeconds: TimeInterval = 4.0

    func beginCapture(cameraUniqueID: String, poseStream: @escaping () -> PoseProcessingResult?) {
        cancelCapture()
        phase = .capturing
        statusMessage = "Stand upright, full body visible, arms relaxed…"
        progress = 0

        captureTask = Task {
            var accumulators: [String: (sum: SIMD3<Float>, count: Int)] = [:]
            var framesUsed = 0
            let start = Date()

            while framesUsed < targetSamples, !Task.isCancelled {
                if Date().timeIntervalSince(start) > maxWaitSeconds { break }
                try? await Task.sleep(nanoseconds: 42_000_000)
                guard let pose = poseStream() else { continue }
                guard pose.mode == .vision3D, pose.trackingQuality == .tracking else { continue }

                for sample in pose.samples3D where sample.isDetected {
                    var entry = accumulators[sample.id] ?? (SIMD3<Float>(0, 0, 0), 0)
                    entry.sum += sample.rootRelativeTranslation
                    entry.count += 1
                    accumulators[sample.id] = entry
                }
                framesUsed += 1
                progress = Double(framesUsed) / Double(targetSamples)
            }

            guard !Task.isCancelled else { return }
            let required = PoseRequiredJoints.stableKeys(for: PoseRequiredJoints.calibrationMinimum)
            let jointNeutral: [String: SIMD3<Float>] = accumulators.compactMapValues { pair in
                guard pair.count > 0 else { return nil }
                return pair.sum / Float(pair.count)
            }

            let missing = required.filter { jointNeutral[$0] == nil }
            guard missing.isEmpty else {
                phase = .failed
                statusMessage = "Calibration failed — missing: \(missing.joined(separator: ", "))"
                return
            }

            let scale = bodyScaleEstimate(from: jointNeutral)
            guard scale > 0.05 else {
                phase = .failed
                statusMessage = "Calibration failed — could not estimate body scale"
                return
            }

            profile = CalibratedBodyProfile(
                capturedAt: Date(),
                cameraUniqueID: cameraUniqueID,
                jointNeutral: jointNeutral,
                bodyScaleMeters: scale,
                sampleCount: framesUsed
            )
            phase = .completed
            statusMessage = "Calibrated (\(framesUsed) frames, scale \(String(format: "%.2f", scale)) m)"
        }
    }

    func reset() {
        cancelCapture()
        profile = nil
        phase = .idle
        statusMessage = "Not calibrated"
        progress = 0
    }

    func cancelCapture() {
        captureTask?.cancel()
        captureTask = nil
    }

    private func bodyScaleEstimate(from joints: [String: SIMD3<Float>]) -> Float {
        guard let ls = joints[VNHumanBodyPose3DObservation.JointName.leftShoulder.stableKey],
              let rs = joints[VNHumanBodyPose3DObservation.JointName.rightShoulder.stableKey],
              let la = joints[VNHumanBodyPose3DObservation.JointName.leftAnkle.stableKey],
              let ra = joints[VNHumanBodyPose3DObservation.JointName.rightAnkle.stableKey]
        else {
            if let lh = joints[VNHumanBodyPose3DObservation.JointName.leftHip.stableKey],
               let rh = joints[VNHumanBodyPose3DObservation.JointName.rightHip.stableKey] {
                return simd_distance(lh, rh)
            }
            return 0
        }
        let shoulderWidth = simd_distance(ls, rs)
        let legSpan = (simd_distance(ls, la) + simd_distance(rs, ra)) / 2
        return max(shoulderWidth * 2, legSpan)
    }
}