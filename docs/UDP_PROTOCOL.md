# UDP pose protocol (Milestone 2)

**Protocol version:** `1` (wire integer `protocol_version`)  
**Status:** Authoritative schema for Swift `motion-tracker` → Godot `game`; motion-tracker **Networking** sender not merged yet — implement against this document.  
**Last updated:** 2026-12-17 (pose protocol specialist)

See [PROJECT_SPEC.md](../PROJECT_SPEC.md) §5 (Communication), §6 (architecture), §8 (coordinates), and Milestone 2 acceptance.

## Transport

| Property | Value |
|----------|--------|
| Protocol | UDP |
| Bind address | `127.0.0.1` only (localhost; not LAN multiplayer) |
| Default port | `17351` (configurable on both sides; must match) |
| Max datagram size | **65507** bytes (IPv4 UDP payload limit). v1 JSON frames are typically &lt; 4 KB. |
| Encoding | UTF-8 JSON, one complete JSON object per datagram |
| Direction | Tracker → Game (unidirectional for v1) |

Godot must **not** block the main/render thread on socket I/O; receive on a worker thread or use non-blocking polling and push validated frames to the game thread.

## Clocks and timestamps

All times on the wire are **uint64 nanoseconds** from the **same monotonic clock domain on the Mac**:

- **Sender (Swift):** use `mach_continuous_time()` converted to nanoseconds (`timebase_info`), or equivalent monotonic API. Do **not** use `Date` / wall clock for latency or stale detection.
- **Receiver (Godot):** compare against local monotonic time in the same domain (document Godot’s monotonic source in `LATENCY_TESTING.md` when added).

| Field | Message types | Meaning |
|-------|---------------|---------|
| `capture_time_ns` | `pose_frame` | When the camera sample used for this pose entered the tracker pipeline (capture callback time). |
| `send_time_ns` | `pose_frame`, `heartbeat` | Immediately before `sendto()` |

**Stale packets:** the receiver rejects a `pose_frame` when  
`now_monotonic_ns - capture_time_ns > stale_threshold_ns`.  
Default **200 ms** (`stale_threshold_ns = 200_000_000`); expose as a configurable game setting.

**Out-of-order packets:** reject when `sequence <= last_accepted_sequence` (see §Sequence), except after an explicit session reset (tracker restart).

## Message envelope

Every datagram is one JSON object with:

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `protocol_version` | integer | yes | Must be `1` for this schema |
| `message_type` | string | yes | `pose_frame` or `heartbeat` |

Unknown `message_type` or unsupported `protocol_version` → **reject** (log once, do not apply).

---

## `message_type`: `pose_frame`

Primary pose update. Sent at pose rate (target ~30 Hz; may drop if Vision is behind).

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `sequence` | integer | yes | `uint32` semantics: monotonic per tracker run, wraps at 2³² |
| `capture_time_ns` | integer | yes | Monotonic ns at capture callback |
| `send_time_ns` | integer | yes | Monotonic ns at send |
| `camera_id` | string | yes | Active camera id (`AVCaptureDevice.uniqueID`) |
| `camera_label` | string | no | Human-readable name for debug HUD |
| `pose_mode` | string | yes | `vision_3d` or `vision_2d_fallback` |
| `tracking_state` | string | yes | See §Tracking state |
| `coordinate_space` | string | yes | Always `normalized_calibration_v1` for this version |
| `calibration_id` | string | no | Opaque session id after calibration (omit before cal) |
| `joints` | array | yes | See §Joints; full array each frame (no deltas in v1) |

### Tracking state

| Value | Meaning |
|-------|---------|
| `no_observation` | Vision returned no usable body observation |
| `calibrating` | Calibration capture in progress; game should not fight |
| `tracking` | Normal operation; required landmarks valid |
| `degraded` | Partial pose or quality below threshold; apply safely |
| `lost` | Tracking lost beyond short tolerance; blend to neutral |

### `pose_mode`

| Wire value | Swift tracker (`PoseStreamMode`) | Notes |
|------------|----------------------------------|--------|
| `vision_3d` | `vision_3d` | Primary path; 17 Vision 3D joints |
| `vision_2d_fallback` | Map from `vision_2d_comparison` at send time | **Not** equivalent to 3D; `z` must be omitted or JSON `null` |

Never label 2D fallback as `vision_3d`.

### `coordinate_space`: `normalized_calibration_v1`

Joint positions are **unitless, calibration-normalized** body coordinates (not raw Vision meters, not Godot world space). Convert in the tracker after Vision → calibration; convert again in Godot for the rig.

- **X:** player’s left (−) / right (+) relative to camera-facing calibration.
- **Y:** up (+).
- **Z:** toward (+) / away (−) from the camera when `pose_mode` is `vision_3d`. For `vision_2d_fallback`, **`z` must be `null`** for every joint — do not invent depth.

Neutral pose and scale come from calibration ([PROJECT_SPEC.md](../PROJECT_SPEC.md) §8). Until calibration completes, the tracker may still send packets with `tracking_state: calibrating` or `degraded`.

### Joints

Each element:

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `id` | string | yes | Vision joint key (see §Joint identifiers) |
| `x` | number | yes | Normalized X |
| `y` | number | yes | Normalized Y |
| `z` | number or `null` | yes* | Normalized Z; must be `null` in 2D fallback |
| `valid` | boolean | yes | Whether this joint is usable this frame |
| `confidence` | number | no | Include **only** if the active Vision API returns a real confidence in \[0, 1\]. Omit otherwise — do not fabricate. |

**3D path:** include **all 17** joints every frame; set `valid: false` when a point cannot be read.  
**2D fallback:** use 2D joint ids from `VNDetectHumanBodyPoseRequest` (distinct from 3D ids); document in tracker when fallback is implemented.

#### Joint identifiers (`vision_3d`)

Keys MUST match `VNDetectHumanBodyPose3DRequest` / `observation.availableJointNames` string form (see `VisionJointName.stableKey` in `motion-tracker`). Enumerated on macOS 27 SDK (Milestone 0 probe):

1. `human_top_head_3D`
2. `human_center_head_3D`
3. `human_center_shoulder_3D`
4. `human_left_shoulder_3D`
5. `human_right_shoulder_3D`
6. `human_spine_3D`
7. `human_left_elbow_3D`
8. `human_right_elbow_3D`
9. `human_left_wrist_3D`
10. `human_right_wrist_3D`
11. `human_root_3D`
12. `human_left_hip_3D`
13. `human_right_hip_3D`
14. `human_left_knee_3D`
15. `human_right_knee_3D`
16. `human_left_ankle_3D`
17. `human_right_ankle_3D`

Re-run `MotionTrackerProbe` after SDK upgrades; do not hard-code guesses in the game without checking this list.

### Example `pose_frame` (abbreviated)

```json
{
  "protocol_version": 1,
  "message_type": "pose_frame",
  "sequence": 42,
  "capture_time_ns": 123456789012345678,
  "send_time_ns": 123456789045678901,
  "camera_id": "6C707041-05AC-0010-0008-000000000001",
  "camera_label": "MacBook Pro Camera",
  "pose_mode": "vision_3d",
  "tracking_state": "tracking",
  "coordinate_space": "normalized_calibration_v1",
  "joints": [
    {
      "id": "human_root_3D",
      "x": 0.0,
      "y": 0.0,
      "z": 0.0,
      "valid": true
    },
    {
      "id": "human_left_wrist_3D",
      "x": -0.35,
      "y": 0.1,
      "z": 0.05,
      "valid": true
    }
  ]
}
```

---

## `message_type`: `heartbeat`

Sent when the tracker is alive but no fresh pose should be applied (or between poses at low rate, e.g. 1 Hz). Godot uses this for connection timeout.

| Field | Type | Required |
|-------|------|----------|
| `sequence` | integer | yes |
| `send_time_ns` | integer | yes |
| `tracking_state` | string | yes |

```json
{
  "protocol_version": 1,
  "message_type": "heartbeat",
  "sequence": 100,
  "send_time_ns": 123456789100000000,
  "tracking_state": "lost"
}
```

**Connection timeout:** if no valid `pose_frame` or `heartbeat` is received for **> 500 ms**, treat the tracker as disconnected (UI + safe idle pose).

---

## Sequence

- Starts at `0` or `1` on tracker launch; increments by `1` per sent `pose_frame` or `heartbeat`.
- Receiver keeps `last_accepted_sequence`.
- **Accept** iff `sequence > last_accepted_sequence` (32-bit wrap: if `last > 2³² − 10⁶` and `sequence < 10⁶`, treat as wrap-forward).
- **Reject** otherwise (malformed replay or extreme reorder).

---

## Receiver validation (Godot and tests)

Apply in order; stop at first failure:

1. Datagram size ≤ max; UTF-8 decode JSON.
2. `protocol_version === 1`.
3. Known `message_type`.
4. Required fields present and types match.
5. `pose_frame`: `pose_mode` enum; `tracking_state` enum; `coordinate_space === normalized_calibration_v1`.
6. `pose_frame`: age check on `capture_time_ns` vs monotonic now (stale threshold).
7. `pose_frame`: sequence check.
8. `pose_frame`: for each joint, required fields; if `pose_mode === vision_2d_fallback`, every `z === null`.
9. `pose_frame`: if `pose_mode === vision_3d`, every `id` ∈ known 3D set (warn on unexpected ids; reject on empty `joints`).
10. Optional: reject non-finite `x`/`y`/`z`/`confidence`.

Malformed or stale packets must **not** update the skeleton.

Reference implementation (Python, for tests and synthetic sender): `tools/protocol-test/pose_protocol.py`.

---

## Swift sender checklist (when Networking lands)

Target: `motion-tracker/Sources/Networking/`.

- UDP client to `127.0.0.1:17351` (configurable).
- Encode `pose_frame` at pose rate; map `PoseStreamMode.vision2DComparison` → `vision_2d_fallback`.
- Populate `camera_id` from active `AVCaptureDevice`.
- Set `capture_time_ns` from existing `captureHostTime` (convert to monotonic ns).
- Include `confidence` on a joint only when Vision exposes it for that joint in the active mode.
- On pause / no observation, send `heartbeat` and/or `pose_frame` with `tracking_state: lost` or `no_observation`.
- Drop late Vision results locally; do not increase `sequence` for undelivered stale poses.

---

## Godot receiver checklist (when `game/` exists)

Target: `game/scripts/networking/pose_udp_receiver.gd` (or equivalent).

- Parse with the same rules as `pose_protocol.py`.
- Align field names exactly (snake_case JSON).
- Port validation logic from tests in `tools/protocol-test/tests/`.
- Expose last packet age, sequence, and `tracking_state` to the debug HUD.

---

## Synthetic testing without a camera

From repo root:

```bash
python3 tools/protocol-test/send_synthetic_pose.py --port 17351 --hz 30
```

Sends valid `pose_frame` packets with animated joints for rig testing. Use `--dry-run` to print one frame JSON without UDP.

Run parser unit tests (any OS):

```bash
python3 -m pytest tools/protocol-test/tests -q
```

---

## Version history

| Version | Change |
|---------|--------|
| 1 | Initial JSON UDP schema for M2; 17× `vision_3d` joints; heartbeat; stale/sequence rules |

Future binary encoding must bump `protocol_version` and remain documented here before use.