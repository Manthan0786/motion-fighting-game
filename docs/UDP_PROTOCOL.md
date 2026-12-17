# UDP pose protocol (localhost)

**Transport:** UDP to `127.0.0.1:49377` (loopback only; not multiplayer).  
**Encoding:** UTF-8 JSON, one datagram per pose update.  
**Version:** `protocol_version: 1`

Authoritative schema from the Swift **motion-tracker** (`motion-tracker/Sources/Networking/PosePacket.swift`). Godot implements the same rules in `game/scripts/networking/pose_udp_receiver.gd`.

## Packet schema

```json
{
  "protocol_version": 1,
  "sequence": 12045,
  "timestamp_monotonic_s": 81234.5621,
  "send_timestamp_monotonic_s": 81234.5623,
  "camera_unique_id": "6C707041-…",
  "pose_mode": "vision_3d",
  "tracking_state": "tracking",
  "joints": [
    {
      "name": "human_root_3D",
      "x": 0.0,
      "y": 0.91,
      "z": 0.0,
      "valid": true
    }
  ],
  "calibration_applied": false
}
```

### Fields

| Field | Type | Notes |
|-------|------|--------|
| `protocol_version` | int | Must be `1` for this schema |
| `sequence` | uint | Monotonic per tracker process; Godot rejects stale/out-of-order |
| `timestamp_monotonic_s` | float | `CACurrentMediaTime()` at capture callback |
| `send_timestamp_monotonic_s` | float | When datagram was sent |
| `camera_unique_id` | string | AVFoundation `uniqueID` |
| `pose_mode` | string | `vision_3d` or `vision_2d_comparison` |
| `tracking_state` | string | `tracking`, `degraded`, `lost` |
| `joints` | array | Root-relative meters (3D) or normalized 2D (comparison mode only) |
| `calibration_applied` | bool | If joint positions are normalized using session calibration |

**Confidence:** Omitted for 3D (not exposed by Vision 3D API). 2D comparison packets may add `confidence` only when sourced from Vision 2D points.

### Joint entry

| Field | Type |
|-------|------|
| `name` | string (Vision joint key) |
| `x`, `y`, `z` | float |
| `valid` | bool |
| `confidence` | optional float (2D only) |

## Receiver rules (Godot)

1. Reject if `protocol_version != 1` or JSON parse fails.
2. Reject if `sequence` ≤ last accepted sequence (allow equal only for duplicate datagram).
3. Reject if `timestamp_monotonic_s` older than **250 ms** relative to local monotonic clock at receive.
4. On silence **> 1.0 s**, mark tracker disconnected.

## Heartbeat

When preview is running but tracking is `lost`, sender still emits packets at ~10 Hz with empty `joints` and `tracking_state: lost` so the game can idle safely.

## Test tools

- `tools/protocol-test/send_pose_packet.py` — synthetic packets (matches Swift schema).
- `tools/protocol-test/send_pose.py` — legacy shim; delegates to the same field names.