# Vision ↔ Godot bone / landmark map

## UDP landmarks (tracker → game)

| Vision `human_*_3D` | Wire key |
|---------------------|----------|
| `human_root_3D` | `root` |
| `human_spine_3D` | `spine` |
| `human_center_shoulder_3D` | `center_shoulder` |
| `human_center_head_3D` / `human_top_head_3D` | `head` |
| `human_left_shoulder_3D` | `left_shoulder` |
| `human_right_shoulder_3D` | `right_shoulder` |
| `human_left_elbow_3D` | `left_elbow` |
| `human_right_elbow_3D` | `right_elbow` |
| `human_left_wrist_3D` | `left_wrist` |
| `human_right_wrist_3D` | `right_wrist` |
| `human_left_hip_3D` | `left_hip` |
| `human_right_hip_3D` | `right_hip` |
| `human_left_knee_3D` | `left_knee` |
| `human_right_knee_3D` | `right_knee` |
| `human_left_ankle_3D` | `left_ankle` |
| `human_right_ankle_3D` | `right_ankle` |

Ingress: `Vector3(x, y, -z)` from **raw UDP meters** (tracker normalization OFF by default). Subtract per-joint neutral only after **explicit** calibrate (`PoseCalibration.capture_now` via rig-debug **C** or training neutral step). Do not guess normalized vs raw from magnitudes. Collapsed shoulders/segments are rejected on **C** and do not overwrite an existing session reference. Until calibrate, the avatar stays on mirror idle while UDP runs.

## Rig root basis (`PoseRigSpace.character_basis`)

- **Y:** `normalize(spine - root)`
- **X:** `normalize(right_shoulder - left_shoulder)` (or hips width fallback)
- **Z:** `X × Y` (re-orthonormalized)

Used as hips/root orientation when parent bone is skeleton root.

## PoseSkeleton logical bones (`pose_bone_map.gd`)

| Bone | Segment (landmark → landmark) |
|------|------------------------------|
| `spine` | `root` → `spine` |
| `neck` | `spine` → `center_shoulder` |
| `head` | `center_shoulder` → `head` |
| `left_upper_arm` | `left_shoulder` → `left_elbow` |
| `left_forearm` | `left_elbow` → `left_wrist` |
| (right arm mirrored) | |
| legs | hip → knee → ankle |

Solve order: `PoseRigSpace.SOLVE_ORDER` (parents before children). Target direction is expressed in **parent bone global basis** before `from_to(rest_axis, dir_parent)`.

## CesiumMan display (`humanoid_bone_retarget.gd`)

| Mesh bone | Pose bone |
|-----------|-----------|
| `torso_joint_3` | `spine` |
| `Skeleton_neck_joint_1/2` | `neck` |
| `Skeleton_arm_joint_L__4_` | `left_upper_arm` |
| `Skeleton_arm_joint_L__3_` | `left_forearm` |
| (right arm) | |
| `leg_joint_L_1/2` | `left_upper_leg` / `left_lower_leg` |

Mesh idle offsets match relaxed mirror idle on `PoseSkeleton`.

## Debug

Rig debug scene: green landmark stick figure **left** (`LandmarkDebug`), avatar **right**. Calibrate with **C** while neutral (seated OK).