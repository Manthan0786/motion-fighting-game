import Foundation
import simd
import Vision

enum PoseStreamMode: String, CaseIterable {
    case vision3D = "vision_3d"
    case vision2DComparison = "vision_2d_comparison"
}

enum TrackingQuality: String, Equatable {
    case tracking = "tracking"
    case degraded = "degraded"
    case lost = "lost"

    var displayName: String {
        switch self {
        case .tracking: return "Tracking"
        case .degraded: return "Degraded"
        case .lost: return "Lost"
        }
    }
}

struct PoseJointOverlay: Identifiable {
    let id: String
    let normalizedX: CGFloat
    let normalizedY: CGFloat
    let isValid: Bool
    let label: String
    let showDebugLabel: Bool
}

struct Pose3DJointSample: Identifiable, Equatable {
    let id: String
    let rootRelativeTranslation: SIMD3<Float>
    let imageNormalizedX: CGFloat
    let imageNormalizedY: CGFloat
    let isDetected: Bool
}

struct PoseProcessingResult {
    let mode: PoseStreamMode
    let joints: [PoseJointOverlay]
    let samples3D: [Pose3DJointSample]
    let boneConnections: [(String, String)]
    let jointCount: Int
    let supportedJointNames: [String]
    let processingSeconds: TimeInterval
    let captureHostTime: TimeInterval
    let pipelineLatencySeconds: TimeInterval
    let observationAvailable: Bool
    let trackingQuality: TrackingQuality
    let trackingDetail: String
    let missingRequiredJoints: [String]
    let coordinateNotes: String
    let heightEstimationNote: String
}

extension simd_float4x4 {
    var translationVector: SIMD3<Float> {
        SIMD3<Float>(columns.3.x, columns.3.y, columns.3.z)
    }
}

enum PoseRequiredJoints {
    static let trackingMinimum: [VNHumanBodyPose3DObservation.JointName] = [
        .root, .spine, .centerShoulder, .leftHip, .rightHip, .leftAnkle, .rightAnkle,
    ]

    /// Used so seated / desk framing does not downgrade to `lost` while arms are still tracked.
    static let upperBodyStreamingMinimum: [VNHumanBodyPose3DObservation.JointName] = [
        .leftShoulder, .rightShoulder, .leftElbow, .rightElbow, .leftWrist, .rightWrist,
    ]

    static let legDominantTrackingLandmarks: [VNHumanBodyPose3DObservation.JointName] = [
        .leftHip, .rightHip, .leftKnee, .rightKnee, .leftAnkle, .rightAnkle,
    ]

    static let calibrationMinimum: [VNHumanBodyPose3DObservation.JointName] = [
        .root, .leftHip, .rightHip, .centerShoulder, .leftShoulder, .rightShoulder,
        .leftAnkle, .rightAnkle,
    ]

    /// When ankles are out of frame (desk / seated), still allow a neutral capture from torso landmarks.
    static let calibrationUpperBodyMinimum: [VNHumanBodyPose3DObservation.JointName] = [
        .root, .leftHip, .rightHip, .centerShoulder, .leftShoulder, .rightShoulder,
    ]

    static func stableKeys(for joints: [VNHumanBodyPose3DObservation.JointName]) -> [String] {
        joints.map(\.stableKey)
    }
}