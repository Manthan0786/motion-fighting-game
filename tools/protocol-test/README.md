# Protocol test tools (Milestone 2)

Synthetic UDP pose sender and a **reference parser** for [docs/UDP_PROTOCOL.md](../../docs/UDP_PROTOCOL.md).

## Requirements

- Python 3.10+
- Optional: `pytest` for unit tests (`pip install pytest` or use stdlib only via manual runs)

## Send synthetic pose packets

```bash
# Default: 127.0.0.1:17351 @ 30 Hz
python3 tools/protocol-test/send_synthetic_pose.py

# One JSON line (no network)
python3 tools/protocol-test/send_synthetic_pose.py --dry-run

# Burst for automated smoke tests
python3 tools/protocol-test/send_synthetic_pose.py --count 60 --hz 30
```

Point the Godot pose receiver at the same host/port before starting the game scene.

## Parser unit tests

```bash
cd tools/protocol-test
python3 -m pytest tests -q
```

These tests define expected acceptance/rejection behaviour for malformed, stale, and out-of-order packets. Port the same rules to GDScript when `game/scripts/networking/` exists.

## Layout

| File | Role |
|------|------|
| `pose_protocol.py` | Decode, validate, build v1 frames |
| `send_synthetic_pose.py` | UDP synthetic sender |
| `schemas/pose_frame_v1.schema.json` | JSON Schema (documentation / CI) |
| `tests/test_pose_protocol.py` | Parser tests |

## Swift tracker alignment

When `motion-tracker/Sources/Networking/` is implemented:

- Map `PoseStreamMode.vision2DComparison` → wire `vision_2d_fallback`
- Use `stableKey` joint ids and monotonic `capture_time_ns` / `send_time_ns`
- Default destination `127.0.0.1:17351`