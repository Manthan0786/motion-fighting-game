# Tracker ↔ Godot UDP integration

**Godot reference branch:** `cursor/m3-rig-response-6bb6` (`PosePacketParser`, `GameConfig.UDP_PORT`).

| Setting | Value |
|---------|--------|
| Host | `127.0.0.1` |
| Port | **47777** |
| Schema | `version`, `seq`, `capture_timestamp_ns`, `send_timestamp_ns`, `camera_id`, `pose_mode`, `tracking_state`, `joints` (object map) |
| `tracking_state` | `ok`, `degraded`, `lost` |
| `pose_mode` | `vision_3d`, `vision_2d_fallback` |

Swift **motion-tracker** maps Vision keys to rig landmarks (`left_shoulder`, `center_shoulder`, `spine`, etc.). `human_center_shoulder_3D` and `human_spine_3D` are **separate** wire keys (do not collapse to one `spine` entry).

### Normalization (leave tracker default)

- Keep **Apply calibration normalization to UDP** **OFF** (default on fresh launch).
- Packets stay raw root-relative meters; Godot subtracts neutral only after **C** / training calibrate.
- Godot rejects collapsed geometry on calibrate and skips corrupting drive frames (`PoseGeometryGuard`).

### Seated / partial body

- **UDP is never blocked** by UI warnings; pose packets still send at the normal Vision rate (subject to in-flight frame dropping only).
- **Joints:** only landmarks Vision reports are included, each with `valid: true`. Undetected joints are **omitted** from the `joints` map (not zero-filled or dampened).
- **Legs when seated:** hip/knee/ankle keys may be absent from JSON while shoulders/elbows/wrists continue to update.
- **`tracking_state`:** stays `degraded` (not `lost`) when at least four upper-body arm landmarks are present, so Godot can still drive the torso/arms mirror while legs are out of frame.

## Smoke tests (tracker side)

```bash
tools/protocol-test/validate_swift_packet.sh
python3 tools/protocol-test/send_pose_packet.py --count 30
```

With Godot running the M3/M4 project, packets should increment `PoseBus.packets_accepted`.