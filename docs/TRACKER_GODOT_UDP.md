# Tracker ↔ Godot UDP integration

**Godot reference branch:** `cursor/m3-rig-response-6bb6` (`PosePacketParser`, `GameConfig.UDP_PORT`).

| Setting | Value |
|---------|--------|
| Host | `127.0.0.1` |
| Port | **47777** |
| Schema | `version`, `seq`, `capture_timestamp_ns`, `send_timestamp_ns`, `camera_id`, `pose_mode`, `tracking_state`, `joints` (object map) |
| `tracking_state` | `ok`, `degraded`, `lost` |
| `pose_mode` | `vision_3d`, `vision_2d_fallback` |

Swift **motion-tracker** on branch `cursor/mtracker-udp-godot-align-b7b4` emits this schema and maps Vision keys (e.g. `human_left_shoulder_3D`) to rig landmarks (`left_shoulder`).

## Smoke tests (tracker side)

```bash
tools/protocol-test/validate_swift_packet.sh
python3 tools/protocol-test/send_pose_packet.py --count 30
```

With Godot running the M3/M4 project, packets should increment `PoseBus.packets_accepted`.