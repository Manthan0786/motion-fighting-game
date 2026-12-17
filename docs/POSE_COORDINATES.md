# Pose coordinate conventions (Motion Tracker)

## Modes

| `pose_mode` | Vision API | Use in game |
|-------------|------------|-------------|
| `vision_3d` | `VNDetectHumanBodyPose3DRequest` | Primary player control |
| `vision_2d_comparison` | `VNDetectHumanBodyPoseRequest` | Diagnostics only — **not** equivalent to 3D |

## 3D landmarks (17)

Joint identifiers match Vision SDK keys (examples): `human_root_3D`, `human_left_hip_3D`, `human_right_wrist_3D`, etc. Left/right are from the **subject’s** anatomy in the camera view (mirrored preview does not swap Vision joint names).

## Coordinate spaces

1. **Root-relative 3D** — `VNHumanBodyRecognizedPoint3D.position` (`simd_float4x4`). Translation column is in **meters**, relative to the body root. Used for calibration neutrals and game normalization.
2. **Image projection** — `pointInImage(_:)` → normalized image coordinates for debug overlay (Y flipped for SwiftUI).
3. **Camera-relative** — `cameraRelativePosition(_:)` → transform vs camera (use for depth/locomotion experiments; not Godot world space directly).

Never apply raw Vision values directly to Godot `Skeleton3D` without the retargeting map (Milestone 3).

## Calibration (session)

`CalibrationSession` averages root-relative translations over ~1 s while tracking quality is `tracking`. Required joints: root, hips, shoulders (L/R), ankles (L/R), center shoulder. Produces:

- `jointNeutral` map (meters)
- `bodyScaleMeters` (shoulder width / leg span heuristic)

Normalized offsets: `(current - neutral) / bodyScale`.

## Tracking quality

| State | Meaning |
|-------|---------|
| `tracking` | Observation + required landmarks |
| `degraded` | Partial landmarks or brief gaps |
| `lost` | No observation or sustained failure |

No per-joint confidence is emitted for the 3D path unless Apple exposes it in a future SDK revision.