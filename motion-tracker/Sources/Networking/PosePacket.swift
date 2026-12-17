import Foundation

struct PosePacketJointRecord: Codable, Equatable {
    let x: Float
    let y: Float
    let z: Float
    let valid: Bool
    let confidence: Float?
}

/// Godot-compatible v1 packet (`game/scripts/pose/pose_packet_parser.gd`, port 47777).
struct PosePacket: Codable, Equatable {
    static let protocolVersion = 1
    static let defaultPort: UInt16 = 47777

    let version: Int
    let seq: Int
    let capture_timestamp_ns: Int64
    let send_timestamp_ns: Int64
    let camera_id: String
    let pose_mode: String
    let tracking_state: String
    let joints: [String: PosePacketJointRecord]
}

enum PosePacketBuilder {
    static func monotonicNanos(_ seconds: TimeInterval) -> Int64 {
        Int64(seconds * 1_000_000_000.0)
    }

    static func cameraLabel(for info: CameraDeviceInfo?) -> String {
        guard let info else { return "unknown" }
        switch info.category {
        case .macBuiltIn: return "macbook_builtin"
        case .continuityiPhone: return "iphone_continuity"
        case .external: return "external_\(info.modelID)"
        }
    }

    static func trackingStateWire(_ quality: TrackingQuality) -> String {
        switch quality {
        case .tracking: return "ok"
        case .degraded: return "degraded"
        case .lost: return "lost"
        }
    }

    static func poseModeWire(_ mode: PoseStreamMode) -> String {
        switch mode {
        case .vision3D: return "vision_3d"
        case .vision2DComparison: return "vision_2d_fallback"
        }
    }

    static func make(
        sequence: UInt64,
        captureTime: TimeInterval,
        sendTime: TimeInterval,
        camera: CameraDeviceInfo?,
        pose: PoseProcessingResult,
        calibrationApplied: Bool,
        calibratedProfile: CalibratedBodyProfile?
    ) -> PosePacket {
        var jointMap: [String: PosePacketJointRecord] = [:]

        if pose.mode == .vision3D {
            for sample in pose.samples3D where sample.isDetected {
                let key = GodotJointNames.godotKey(forVisionKey: sample.id)
                var x = sample.rootRelativeTranslation.x
                var y = sample.rootRelativeTranslation.y
                var z = sample.rootRelativeTranslation.z
                if calibrationApplied, let profile = calibratedProfile,
                   let delta = profile.normalizedDelta(for: sample.id, current: sample.rootRelativeTranslation) {
                    x = delta.x
                    y = delta.y
                    z = delta.z
                }
                jointMap[key] = PosePacketJointRecord(x: x, y: y, z: z, valid: true, confidence: nil)
            }
        } else {
            for joint in pose.joints where joint.isValid {
                let name = joint.label.replacingOccurrences(of: "2D:", with: "")
                jointMap[name] = PosePacketJointRecord(
                    x: Float(joint.normalizedX),
                    y: Float(joint.normalizedY),
                    z: 0,
                    valid: true,
                    confidence: nil
                )
            }
        }

        return PosePacket(
            version: PosePacket.protocolVersion,
            seq: Int(sequence),
            capture_timestamp_ns: monotonicNanos(captureTime),
            send_timestamp_ns: monotonicNanos(sendTime),
            camera_id: cameraLabel(for: camera),
            pose_mode: poseModeWire(pose.mode),
            tracking_state: trackingStateWire(pose.trackingQuality),
            joints: jointMap
        )
    }
}