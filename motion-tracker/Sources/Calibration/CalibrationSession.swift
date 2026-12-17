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

enum CalibrationCoverage: String, Equatable {
    case fullBody
    case upperBodyOnly
}

struct CalibratedBodyProfile: Equatable {
    let capturedAt: Date
    let cameraUniqueID: String
    let jointNeutral: [String: SIMD3<Float>]
    let bodyScaleMeters: Float
    let sampleCount: Int
    let coverage: CalibrationCoverage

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
        statusMessage = "Stand upright, full body in frame (feet visible), arms relaxed…"
        progress = 0

        captureTask = Task {
            var accumulators: [String: (sum: SIMD3<Float>, count: Int)] = [:]
            var framesUsed = 0
            let start = Date()

            while framesUsed < targetSamples, !Task.isCancelled {
                if Date().timeIntervalSince(start) > maxWaitSeconds { break }
                try? await Task.sleep(nanoseconds: 42_000_000)
                guard let pose = poseStream() else { continue }
                guard pose.mode == .vision3D else { continue }
                guard pose.trackingQuality != .lost else { continue }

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
            let jointNeutral: [String: SIMD3<Float>] = accumulators.compactMapValues { pair in
                guard pair.count > 0 else { return nil }
                return pair.sum / Float(pair.count)
            }

            let fullRequired = PoseRequiredJoints.stableKeys(for: PoseRequiredJoints.calibrationMinimum)
            let upperRequired = PoseRequiredJoints.stableKeys(for: PoseRequiredJoints.calibrationUpperBodyMinimum)

            let missingFull = fullRequired.filter { jointNeutral[$0] == nil }
            let coverage: CalibrationCoverage
            let scale: Float

            if missingFull.isEmpty {
                coverage = .fullBody
                guard let fullScale = bodyScaleEstimate(from: jointNeutral) else {
                    phase = .failed
                    statusMessage = "Calibration failed — could not estimate body scale"
                    return
                }
                scale = fullScale
            } else {
                let missingUpper = upperRequired.filter { jointNeutral[$0] == nil }
                guard missingUpper.isEmpty,
                      let torsoScale = upperBodyScaleEstimate(from: jointNeutral)
                else {
                    phase = .failed
                    statusMessage = "Calibration failed — stand with full body visible, or at least torso + hips in frame. Missing: \(missingFull.joined(separator: ", "))"
                    return
                }
                coverage = .upperBodyOnly
                scale = torsoScale
            }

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
                sampleCount: framesUsed,
                coverage: coverage
            )
            phase = .completed
            switch coverage {
            case .fullBody:
                statusMessage = "Calibrated standing (\(framesUsed) frames, scale \(String(format: "%.2f", scale)) m)"
            case .upperBodyOnly:
                statusMessage = "Upper-body neutral saved (\(framesUsed) frames) — stand + show feet and recalibrate for fighting"
            }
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

    private func bodyScaleEstimate(from joints: [String: SIMD3<Float>]) -> Float? {
        guard let ls = joints[VNHumanBodyPose3DObservation.JointName.leftShoulder.stableKey],
              let rs = joints[VNHumanBodyPose3DObservation.JointName.rightShoulder.stableKey],
              let la = joints[VNHumanBodyPose3DObservation.JointName.leftAnkle.stableKey],
              let ra = joints[VNHumanBodyPose3DObservation.JointName.rightAnkle.stableKey]
        else { return nil }
        let shoulderWidth = simd_distance(ls, rs)
        let legSpan = (simd_distance(ls, la) + simd_distance(rs, ra)) / 2
        return max(shoulderWidth * 2, legSpan)
    }

    private func upperBodyScaleEstimate(from joints: [String: SIMD3<Float>]) -> Float? {
        guard let ls = joints[VNHumanBodyPose3DObservation.JointName.leftShoulder.stableKey],
              let rs = joints[VNHumanBodyPose3DObservation.JointName.rightShoulder.stableKey],
              let lh = joints[VNHumanBodyPose3DObservation.JointName.leftHip.stableKey],
              let rh = joints[VNHumanBodyPose3DObservation.JointName.rightHip.stableKey]
        else { return nil }
        let shoulderWidth = simd_distance(ls, rs)
        let hipWidth = simd_distance(lh, rh)
        let torsoHeight = simd_distance(
            (ls + rs) / 2,
            (lh + rh) / 2
        )
        return max(shoulderWidth * 2.1, hipWidth * 2.5, torsoHeight * 1.4)
    }
}