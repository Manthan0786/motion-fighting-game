# Pose coordinate conventions

## Tracker (Swift)

| `pose_mode` | Vision API | Use in game |
|-------------|------------|-------------|
| `vision_3d` | `VNDetectHumanBodyPose3DRequest` | Primary player control |
| `vision_2d_comparison` | `VNDetectHumanBodyPoseRequest` | Diagnostics only — **not** equivalent to 3D |

### 3D landmarks (17)

Joint identifiers match Vision SDK keys (examples): `human_root_3D`, `human_left_hip_3D`, `human_right_wrist_3D`, etc. Left/right are from the **subject’s** anatomy in the camera view (mirrored preview does not swap Vision joint names).

### Coordinate spaces

1. **Root-relative 3D** — meters relative to the body root (UDP packet values).
2. **Camera-relative** — use for depth/locomotion experiments; not Godot world space directly.

Never apply raw Vision values directly to Godot `Skeleton3D` without the retargeting map.

### Calibration (session)

Tracker may set `calibration_applied: true` after neutral capture; Godot can also subtract session neutrals in `PoseCalibration`.

### Tracking quality

| State | Meaning |
|-------|---------|
| `tracking` | Observation + required landmarks |
| `degraded` | Partial landmarks or brief gaps |
| `lost` | No observation or sustained failure |

## Game ↔ rig (Godot)

| Tracker | Godot rig space |
|---------|-----------------|
| +X | character right |
| +Y | up |
| +Z | toward camera (forward in arena is −Z) |

Incoming Z is negated when building rig-space landmark positions so the character faces the arena opponent.

### Joint → bone

See `game/scripts/pose/pose_bone_map.gd`. Vision `human_*_3D` names are aliased to bone drivers. Unknown joint keys are ignored.