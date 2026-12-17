import Foundation
import Vision

/// Classifies tracking quality from 3D pose observations (no invented confidence).
struct TrackingStateEvaluator {
    private var consecutiveLostFrames = 0
    private let lostFrameThreshold: Int

    init(lostFrameThreshold: Int = 12) {
        self.lostFrameThreshold = lostFrameThreshold
    }

    mutating func evaluate(
        observationAvailable: Bool,
        detectedJointKeys: Set<String>,
        mode: PoseStreamMode
    ) -> (TrackingQuality, String, [String]) {
        guard mode == .vision3D else {
            consecutiveLostFrames = 0
            if observationAvailable {
                return (.tracking, "2D comparison path — not used for gameplay pose", [])
            }
            return (.lost, "No 2D observation", [])
        }

        guard observationAvailable else {
            consecutiveLostFrames += 1
            if consecutiveLostFrames >= lostFrameThreshold {
                return (.lost, "No body observation for \(consecutiveLostFrames) frames", [])
            }
            return (.degraded, "Brief gap — \(consecutiveLostFrames) frame(s) without observation", [])
        }

        let required = PoseRequiredJoints.stableKeys(for: PoseRequiredJoints.trackingMinimum)
        let missing = required.filter { !detectedJointKeys.contains($0) }
        let legKeys = Set(PoseRequiredJoints.stableKeys(for: PoseRequiredJoints.legDominantTrackingLandmarks))
        let upperKeys = PoseRequiredJoints.stableKeys(for: PoseRequiredJoints.upperBodyStreamingMinimum)
        let upperDetected = upperKeys.filter { detectedJointKeys.contains($0) }.count
        let missingNonLeg = missing.filter { !legKeys.contains($0) }

        // Seated / cropped legs: keep streaming upper body at full rate with `degraded`, not `lost`.
        if upperDetected >= 4, missingNonLeg.count <= 1 {
            consecutiveLostFrames = 0
            if missing.isEmpty {
                return (.tracking, "Required landmarks present", [])
            }
            return (
                .degraded,
                "Upper body streaming; leg landmarks omitted when not detected",
                missing
            )
        }

        if missing.count >= 3 {
            consecutiveLostFrames += 1
            let quality: TrackingQuality = consecutiveLostFrames >= lostFrameThreshold ? .lost : .degraded
            return (quality, "Missing \(missing.count) required landmarks", missing)
        }

        if !missing.isEmpty {
            consecutiveLostFrames = 0
            return (.degraded, "Partial body — missing: \(missing.joined(separator: ", "))", missing)
        }

        consecutiveLostFrames = 0
        return (.tracking, "Required landmarks present", [])
    }

    mutating func reset() {
        consecutiveLostFrames = 0
    }
}