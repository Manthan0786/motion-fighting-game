import Foundation

/// Maps Vision SDK joint keys to Godot `PoseBoneMap` landmark names (M3 rig branch).
enum GodotJointNames {
    private static let visionToGodot: [String: String] = [
        "human_root_3D": "root",
        "human_spine_3D": "spine",
        "human_center_head_3D": "head",
        "human_top_head_3D": "head",
        "human_center_shoulder_3D": "center_shoulder",
        "human_left_shoulder_3D": "left_shoulder",
        "human_right_shoulder_3D": "right_shoulder",
        "human_left_elbow_3D": "left_elbow",
        "human_right_elbow_3D": "right_elbow",
        "human_left_wrist_3D": "left_wrist",
        "human_right_wrist_3D": "right_wrist",
        "human_left_hip_3D": "left_hip",
        "human_right_hip_3D": "right_hip",
        "human_left_knee_3D": "left_knee",
        "human_right_knee_3D": "right_knee",
        "human_left_ankle_3D": "left_ankle",
        "human_right_ankle_3D": "right_ankle",
    ]

    static func godotKey(forVisionKey visionKey: String) -> String {
        visionToGodot[visionKey] ?? visionKey
    }
}