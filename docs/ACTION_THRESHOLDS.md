# Combat action thresholds (M5)

Deterministic geometry on calibrated normalized joints. Tune via `game/scripts/pose/pose_action_classifier.gd` exports.

| Action | Entry conditions |
|--------|------------------|
| **Punch** | Dominant wrist forward velocity ≤ `punch_forward_velocity` (default −1.2 m/s) over `window_s` (0.2 s); shoulder–wrist distance ≥ `punch_extension_min` (0.35 m). |
| **Kick** | Either ankle Δy ≥ `kick_lift_min` (0.25 m) over `window_s`; knee above hip on that side. |
| **Block** | Both wrists valid; wrist–shoulder distance ≤ `block_shoulder_dist_max` (0.35 m); wrists above elbow height. |
| **Crouch** | Root/spine Δy ≤ `crouch_drop_min` (−0.12 m) vs recent median. |

Debounce: `action_cooldown_s` (0.45 s) per action class. Pose quality: ≥ `min_valid_joints` (8) valid landmarks.

**Training mode** (`pose_training_evaluator.gd`) reuses classifier geometry for punch/block (`detect_without_cooldown`) and adds neutral hold, arms-up, and step-left checks documented in that script.