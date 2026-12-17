import Foundation
import simd
import Vision

struct PoseTrainingGuidance: Equatable {
    enum Severity: Equatable {
        case none
        case caution
        case important
    }

    let severity: Severity
    let headline: String
    let tips: [String]
    let likelySeated: Bool
    let incompleteSkeleton: Bool

    static let none = PoseTrainingGuidance(
        severity: .none,
        headline: "",
        tips: [],
        likelySeated: false,
        incompleteSkeleton: false
    )
}

/// User-facing hints for game/training mode (warnings only — never blocks UDP).
enum PoseTrainingGuidanceAnalyzer {
    /// Root-relative hip→ankle distance below this suggests seated or knees raised toward camera.
    private static let minStandingLegLengthMeters: Float = 0.30

    static func analyze(
        pose: PoseProcessingResult?,
        trackingQuality: TrackingQuality,
        calibrationUpperBodyOnly: Bool
    ) -> PoseTrainingGuidance {
        guard let pose, pose.mode == .vision3D else {
            return standingReminder(headline: "Use 3D pose mode for game/training")
        }

        var tips: [String] = []
        var severity: PoseTrainingGuidance.Severity = .none
        var headline = ""
        var likelySeated = false
        var incompleteSkeleton = false

        func bump(to level: PoseTrainingGuidance.Severity) {
            if level == .important {
                severity = .important
            } else if severity == .none {
                severity = .caution
            }
        }

        let detected = Set(pose.samples3D.filter(\.isDetected).map(\.id))
        let trackingKeys = PoseRequiredJoints.stableKeys(for: PoseRequiredJoints.trackingMinimum)
        let missingTracking = trackingKeys.filter { !detected.contains($0) }

        if !missingTracking.isEmpty {
            incompleteSkeleton = true
            bump(to: .important)
            headline = "Full body not visible"
            tips.append("Step back so the camera sees hips, legs, and feet.")
            if missingTracking.contains(where: { $0.contains("ankle") }) {
                tips.append("Feet must be in frame for standing calibration and a stable avatar.")
            }
        }

        if trackingQuality == .lost {
            bump(to: .important)
            if headline.isEmpty { headline = "Body pose not detected" }
            tips.append("Face the camera with your upper body and arms in frame.")
        } else if trackingQuality == .degraded {
            bump(to: .caution)
            if headline.isEmpty { headline = "Pose quality is low" }
            tips.append(pose.trackingDetail)
        }

        if pose.observationAvailable {
            let legLengths = standingLegLengths(from: pose.samples3D)
            let anklesMissing = !detected.contains(VNHumanBodyPose3DObservation.JointName.leftAnkle.stableKey)
                && !detected.contains(VNHumanBodyPose3DObservation.JointName.rightAnkle.stableKey)
            let shortLegs = !legLengths.isEmpty && legLengths.allSatisfy { $0 < minStandingLegLengthMeters }

            if shortLegs || (anklesMissing && hipsPresent(detected)) {
                likelySeated = true
                bump(to: .important)
                headline = headline.isEmpty ? "Stand for training" : headline
                tips.append("Stand upright for game/training — seated poses often break the avatar (arms up, head down).")
                tips.append("Calibrate neutral pose while standing, arms at your sides.")
            }
        }

        if calibrationUpperBodyOnly {
            bump(to: .caution)
            if headline.isEmpty { headline = "Upper-body calibration only" }
            tips.append("Last calibration had no feet — stand, show full body, then recalibrate neutral.")
        }

        if headline.isEmpty, severity == .none {
            return .none
        }

        if tips.isEmpty {
            tips.append("Stand with full body in frame, then tap Calibrate neutral pose.")
        }

        var seen = Set<String>()
        let uniqueTips = tips.filter { seen.insert($0).inserted }

        return PoseTrainingGuidance(
            severity: severity,
            headline: headline,
            tips: uniqueTips,
            likelySeated: likelySeated,
            incompleteSkeleton: incompleteSkeleton
        )
    }

    private static func standingReminder(headline: String) -> PoseTrainingGuidance {
        PoseTrainingGuidance(
            severity: .caution,
            headline: headline,
            tips: ["Stand with full body visible, then recalibrate neutral."],
            likelySeated: false,
            incompleteSkeleton: false
        )
    }

    private static func hipsPresent(_ detected: Set<String>) -> Bool {
        detected.contains(VNHumanBodyPose3DObservation.JointName.leftHip.stableKey)
            && detected.contains(VNHumanBodyPose3DObservation.JointName.rightHip.stableKey)
    }

    private static func standingLegLengths(from samples: [Pose3DJointSample]) -> [Float] {
        func pos(_ joint: VNHumanBodyPose3DObservation.JointName) -> SIMD3<Float>? {
            let key = joint.stableKey
            guard let sample = samples.first(where: { $0.id == key && $0.isDetected }) else { return nil }
            return sample.rootRelativeTranslation
        }

        var lengths: [Float] = []
        if let hip = pos(.leftHip), let ankle = pos(.leftAnkle) {
            lengths.append(simd_distance(hip, ankle))
        }
        if let hip = pos(.rightHip), let ankle = pos(.rightAnkle) {
            lengths.append(simd_distance(hip, ankle))
        }
        return lengths
    }
}