# Pose coordinates

## Motion tracker (Vision)

| `pose_mode` | Vision API | Use in game |
|-------------|------------|-------------|
| `vision_3d` | `VNDetectHumanBodyPose3DRequest` | Primary player control |
| `vision_2d_fallback` (wire) | `VNDetectHumanBodyPoseRequest` (UI: 2D comparison) | Diagnostics only |

Vision exposes 17 landmarks (`human_*_3D` keys). Root-relative 3D uses `VNHumanBodyRecognizedPoint3D.position` (meters). Overlay uses `pointInImage(_:)`.

`CalibrationSession` (Swift) averages neutral poses for session scale; optional normalization on UDP when enabled.

Tracker tracking quality maps to wire `ok` / `degraded` / `lost`.

## Game ↔ rig

Tracker sends **calibration-relative meters** in JSON (`x`, `y`, `z`).

| Tracker | Godot rig space |
|---------|-----------------|
| +X | character right |
| +Y | up |
| +Z | toward camera (forward in arena is −Z) |

Incoming Z is negated when building rig-space landmark positions so the character faces the arena opponent.

## Joint → bone

See `game/scripts/pose/pose_bone_map.gd`. Unknown joint keys are ignored.