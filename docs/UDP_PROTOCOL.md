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
| `capture_timestamp_ns` | int | yes | Pose sample time, macOS monotonic clock (`mach_absolute_time` domain), nanoseconds |
| `send_timestamp_ns` | int | yes | UDP send time, same clock domain |
| `camera_id` | string | yes | Stable device label (e.g. `macbook_builtin`, `iphone_continuity`) |
| `pose_mode` | string | yes | `vision_3d` or `vision_2d_fallback` |
| `tracking_state` | string | yes | `ok`, `degraded`, or `lost` |
| `joints` | object | yes | Map of joint name → joint record (may be empty when `lost`) |

### Joint record

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `x`, `y`, `z` | number | yes | Normalized game coordinates (meters, calibration-relative); `z` omitted semantically for 2D fallback |
| `valid` | bool | yes | Whether this joint was observed |
| `confidence` | number | no | Only if the Vision API exposes a value; never invented |

Joint names follow Vision 3D `supportedJointNames` string keys (e.g. `left_shoulder`, `right_wrist`). Godot accepts any string key but ignores unknown names until mapped.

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

See `tools/protocol-test/send_pose.py` — sends packets without a camera.