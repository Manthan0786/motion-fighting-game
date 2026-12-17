# Pose coordinates (game)

Tracker sends **calibration-relative meters** in JSON (`x`, `y`, `z`).

## Game ↔ rig

| Tracker | Godot rig space |
|---------|-----------------|
| +X | character right |
| +Y | up |
| +Z | toward camera (forward in arena is −Z) |

Incoming Z is negated when building rig-space landmark positions so the character faces the arena opponent.

## Joint → bone

See `game/scripts/pose/pose_bone_map.gd`. Unknown joint keys are ignored. Derived bones (neck, chest) use blends of shoulders/spine when present.