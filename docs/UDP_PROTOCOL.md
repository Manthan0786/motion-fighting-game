# UDP pose protocol (v1)

Local transport from the Swift **motion-tracker** to the Godot **game** on the same Mac.

| Property | Value |
|----------|--------|
| Transport | UDP |
| Bind address | `127.0.0.1` (loopback only) |
| Default port | `47777` |
| Encoding | UTF-8 JSON (first spike; binary may follow after profiling) |
| `version` field | `1` |

## Packet schema

Each datagram contains one JSON object.

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `version` | int | yes | Protocol version; must be `1` for this schema |
| `seq` | int | yes | Monotonic sequence per tracker session (wrap allowed) |
| `capture_timestamp_ns` | int | yes | Pose sample time, monotonic clock, nanoseconds |
| `send_timestamp_ns` | int | yes | UDP send time, same clock domain |
| `camera_id` | string | yes | Stable device label (e.g. `macbook_builtin`, `iphone_continuity`) |
| `pose_mode` | string | yes | `vision_3d` or `vision_2d_fallback` |
| `tracking_state` | string | yes | `ok`, `degraded`, or `lost` |
| `joints` | object | yes | Map of joint name → joint record (may be empty when `lost`) |

### Joint record

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `x`, `y`, `z` | number | yes | **Root-relative meters** from Vision 3D (tracker default). v1 has **no** `normalization` flag — Godot does not assume Swift applied session neutral. |
| `valid` | bool | yes | Whether this joint was observed |
| `confidence` | number | no | Only if the Vision API exposes a value; never invented |

Wire joint names use Godot `PoseBoneMap` landmarks (`left_shoulder`, etc.). The Swift tracker maps Vision keys (`human_left_shoulder_3D`) before send. See [TRACKER_GODOT_UDP.md](TRACKER_GODOT_UDP.md).

## Normalization / calibration (compatibility)

- **UDP v1** does not carry a normalization or calibration-applied field.
- **Swift (default):** sends **raw** root-relative landmark meters each launch. The UI toggle *Apply calibration normalization to UDP* is optional and off by default; when off, Godot must treat packets as raw tracker space.
- **Godot:** session neutral and bone reference are captured only via explicit **Calibrate (C)** / training neutral step (`PoseCalibration.capture_now`). Do not infer normalized vs raw from joint magnitudes.

## Validation (game side)

- Reject packets with wrong `version`, missing required fields, or invalid JSON.
- Reject **stale** packets: if `receive_time_ns - capture_timestamp_ns` exceeds `stale_threshold_ms` (default 500 ms), drop without applying pose.
- **Out-of-order**: apply only if `seq` is newer than the last accepted seq (with uint32-style wrap handling).
- **Heartbeat**: if no valid packet for `tracker_timeout_ms` (default 1000 ms), treat tracking as lost.

## Example

```json
{
  "version": 1,
  "seq": 42,
  "capture_timestamp_ns": 123456789000,
  "send_timestamp_ns": 123456790000,
  "camera_id": "macbook_builtin",
  "pose_mode": "vision_3d",
  "tracking_state": "ok",
  "joints": {
    "left_shoulder": {"x": -0.2, "y": 1.4, "z": 0.1, "valid": true},
    "right_shoulder": {"x": 0.2, "y": 1.4, "z": 0.1, "valid": true}
  }
}
```

## Synthetic testing

- `tools/protocol-test/send_pose.py` — Godot reference sender
- `tools/protocol-test/send_pose_packet.py` — same schema (`--validate-only`)
- `tools/protocol-test/validate_swift_packet.sh` — builds motion-tracker