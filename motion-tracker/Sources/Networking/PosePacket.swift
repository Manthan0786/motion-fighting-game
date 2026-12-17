import Foundation

struct PosePacketJoint: Codable, Equatable {
    let name: String
    let x: Float
    let y: Float
    let z: Float
    let valid: Bool
    let confidence: Float?

    init(name: String, x: Float, y: Float, z: Float, valid: Bool, confidence: Float? = nil) {
        self.name = name
        self.x = x
        self.y = y
        self.z = z
        self.valid = valid
        self.confidence = confidence
    }
}

struct PosePacket: Codable, Equatable {
    static let protocolVersion = 1
    static let defaultPort: UInt16 = 49377

    let protocol_version: Int
    let sequence: UInt64
    let timestamp_monotonic_s: Double
    let send_timestamp_monotonic_s: Double
    let camera_unique_id: String
    let pose_mode: String
    let tracking_state: String
    let joints: [PosePacketJoint]
    let calibration_applied: Bool
}

enum PosePacketBuilder {
    static func make(
        sequence: UInt64,
        captureTime: TimeInterval,
        sendTime: TimeInterval,
        cameraUniqueID: String,
        pose: PoseProcessingResult,
        calibrationApplied: Bool,
        calibratedProfile: CalibratedBodyProfile?
    ) -> PosePacket {
        let joints: [PosePacketJoint] = pose.samples3D.map { sample in
            var x = sample.rootRelativeTranslation.x
            var y = sample.rootRelativeTranslation.y
            var z = sample.rootRelativeTranslation.z
            if calibrationApplied, let profile = calibratedProfile,
               let delta = profile.normalizedDelta(for: sample.id, current: sample.rootRelativeTranslation) {
                x = delta.x
                y = delta.y
                z = delta.z
            }
            return PosePacketJoint(name: sample.id, x: x, y: y, z: z, valid: sample.isDetected)
        }

        return PosePacket(
            protocol_version: PosePacket.protocolVersion,
            sequence: sequence,
            timestamp_monotonic_s: captureTime,
            send_timestamp_monotonic_s: sendTime,
            camera_unique_id: cameraUniqueID,
            pose_mode: pose.mode.rawValue,
            tracking_state: pose.trackingQuality.rawValue,
            joints: joints,
            calibration_applied: calibrationApplied
        )
    }
}