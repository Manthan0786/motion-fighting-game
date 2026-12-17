"""
Reference parser/validator for UDP pose protocol v1.

Godot receiver should mirror this logic. Used by unit tests and the synthetic sender.
"""
from __future__ import annotations

import json
import math
from dataclasses import dataclass, field
from typing import Any, Mapping, Sequence

PROTOCOL_VERSION = 1
DEFAULT_STALE_THRESHOLD_NS = 200_000_000
COORDINATE_SPACE = "normalized_calibration_v1"

POSE_MODES = frozenset({"vision_3d", "vision_2d_fallback"})
TRACKING_STATES = frozenset(
    {"no_observation", "calibrating", "tracking", "degraded", "lost"}
)
MESSAGE_TYPES = frozenset({"pose_frame", "heartbeat"})

VISION_3D_JOINT_IDS = frozenset(
    {
        "human_top_head_3D",
        "human_center_head_3D",
        "human_center_shoulder_3D",
        "human_left_shoulder_3D",
        "human_right_shoulder_3D",
        "human_spine_3D",
        "human_left_elbow_3D",
        "human_right_elbow_3D",
        "human_left_wrist_3D",
        "human_right_wrist_3D",
        "human_root_3D",
        "human_left_hip_3D",
        "human_right_hip_3D",
        "human_left_knee_3D",
        "human_right_knee_3D",
        "human_left_ankle_3D",
        "human_right_ankle_3D",
    }
)

WRAP_GUARD = 1_000_000


class PoseProtocolError(Exception):
    """Raised when a packet fails validation."""


@dataclass
class Joint:
    id: str
    x: float
    y: float
    z: float | None
    valid: bool
    confidence: float | None = None


@dataclass
class PoseFrame:
    sequence: int
    capture_time_ns: int
    send_time_ns: int
    camera_id: str
    pose_mode: str
    tracking_state: str
    joints: list[Joint]
    camera_label: str | None = None
    calibration_id: str | None = None


@dataclass
class Heartbeat:
    sequence: int
    send_time_ns: int
    tracking_state: str


@dataclass
class ParseResult:
    message: PoseFrame | Heartbeat
    raw: Mapping[str, Any] = field(repr=False)


def decode_datagram(payload: bytes) -> Mapping[str, Any]:
    try:
        text = payload.decode("utf-8")
    except UnicodeDecodeError as e:
        raise PoseProtocolError("invalid utf-8") from e
    try:
        data = json.loads(text)
    except json.JSONDecodeError as e:
        raise PoseProtocolError(f"invalid json: {e}") from e
    if not isinstance(data, dict):
        raise PoseProtocolError("root must be a json object")
    return data


def _require_int(obj: Mapping[str, Any], key: str) -> int:
    if key not in obj:
        raise PoseProtocolError(f"missing field: {key}")
    val = obj[key]
    if not isinstance(val, int) or isinstance(val, bool):
        raise PoseProtocolError(f"{key} must be integer")
    if val < 0:
        raise PoseProtocolError(f"{key} must be non-negative")
    return val


def _require_str(obj: Mapping[str, Any], key: str) -> str:
    if key not in obj:
        raise PoseProtocolError(f"missing field: {key}")
    val = obj[key]
    if not isinstance(val, str):
        raise PoseProtocolError(f"{key} must be string")
    return val


def _finite_number(val: Any, field_name: str) -> float:
    if not isinstance(val, (int, float)) or isinstance(val, bool):
        raise PoseProtocolError(f"{field_name} must be number")
    f = float(val)
    if not math.isfinite(f):
        raise PoseProtocolError(f"{field_name} must be finite")
    return f


def _parse_joint(entry: Any, pose_mode: str) -> Joint:
    if not isinstance(entry, dict):
        raise PoseProtocolError("joint must be object")
    jid = _require_str(entry, "id")
    if "x" not in entry:
        raise PoseProtocolError("joint missing x")
    if "y" not in entry:
        raise PoseProtocolError("joint missing y")
    x = _finite_number(entry["x"], "joint.x")
    y = _finite_number(entry["y"], "joint.y")
    if "valid" not in entry or not isinstance(entry["valid"], bool):
        raise PoseProtocolError("joint.valid must be boolean")
    valid = entry["valid"]
    if "z" not in entry:
        raise PoseProtocolError("joint missing z")
    z_raw = entry["z"]
    z: float | None
    if z_raw is None:
        z = None
    else:
        z = _finite_number(z_raw, "joint.z")
    if pose_mode == "vision_2d_fallback" and z is not None:
        raise PoseProtocolError("vision_2d_fallback requires z null")
    confidence = None
    if "confidence" in entry and entry["confidence"] is not None:
        confidence = _finite_number(entry["confidence"], "joint.confidence")
        if confidence < 0 or confidence > 1:
            raise PoseProtocolError("joint.confidence out of range")
    return Joint(id=jid, x=x, y=y, z=z, valid=valid, confidence=confidence)


def _validate_envelope(data: Mapping[str, Any]) -> str:
    if _require_int(data, "protocol_version") != PROTOCOL_VERSION:
        raise PoseProtocolError("unsupported protocol_version")
    message_type = _require_str(data, "message_type")
    if message_type not in MESSAGE_TYPES:
        raise PoseProtocolError("unknown message_type")
    return message_type


def parse_message(data: Mapping[str, Any]) -> ParseResult:
    message_type = _validate_envelope(data)
    if message_type == "heartbeat":
        hb = Heartbeat(
            sequence=_require_int(data, "sequence"),
            send_time_ns=_require_int(data, "send_time_ns"),
            tracking_state=_require_str(data, "tracking_state"),
        )
        if hb.tracking_state not in TRACKING_STATES:
            raise PoseProtocolError("invalid tracking_state")
        return ParseResult(message=hb, raw=data)

    pose_mode = _require_str(data, "pose_mode")
    if pose_mode not in POSE_MODES:
        raise PoseProtocolError("invalid pose_mode")
    tracking_state = _require_str(data, "tracking_state")
    if tracking_state not in TRACKING_STATES:
        raise PoseProtocolError("invalid tracking_state")
    if _require_str(data, "coordinate_space") != COORDINATE_SPACE:
        raise PoseProtocolError("invalid coordinate_space")
    joints_raw = data.get("joints")
    if not isinstance(joints_raw, list):
        raise PoseProtocolError("joints must be array")
    joints = [_parse_joint(j, pose_mode) for j in joints_raw]
    if pose_mode == "vision_3d" and len(joints) == 0:
        raise PoseProtocolError("vision_3d requires joints")
    frame = PoseFrame(
        sequence=_require_int(data, "sequence"),
        capture_time_ns=_require_int(data, "capture_time_ns"),
        send_time_ns=_require_int(data, "send_time_ns"),
        camera_id=_require_str(data, "camera_id"),
        pose_mode=pose_mode,
        tracking_state=tracking_state,
        joints=joints,
        camera_label=data.get("camera_label") if isinstance(data.get("camera_label"), str) else None,
        calibration_id=data.get("calibration_id") if isinstance(data.get("calibration_id"), str) else None,
    )
    return ParseResult(message=frame, raw=data)


def sequence_is_newer(sequence: int, last_sequence: int | None) -> bool:
    if last_sequence is None:
        return True
    if sequence > last_sequence:
        return True
    if last_sequence > (2**32 - WRAP_GUARD) and sequence < WRAP_GUARD:
        return True
    return False


def is_stale(capture_time_ns: int, now_monotonic_ns: int, threshold_ns: int = DEFAULT_STALE_THRESHOLD_NS) -> bool:
    if capture_time_ns > now_monotonic_ns:
        return False
    return (now_monotonic_ns - capture_time_ns) > threshold_ns


def validate_pose_frame(
    frame: PoseFrame,
    *,
    now_monotonic_ns: int,
    last_sequence: int | None,
    stale_threshold_ns: int = DEFAULT_STALE_THRESHOLD_NS,
    strict_3d_joint_set: bool = True,
) -> None:
    if not sequence_is_newer(frame.sequence, last_sequence):
        raise PoseProtocolError("out-of-order sequence")
    if is_stale(frame.capture_time_ns, now_monotonic_ns, stale_threshold_ns):
        raise PoseProtocolError("stale capture_time")
    if frame.pose_mode == "vision_3d" and strict_3d_joint_set:
        ids = {j.id for j in frame.joints}
        unknown = ids - VISION_3D_JOINT_IDS
        if unknown:
            raise PoseProtocolError(f"unknown 3d joint ids: {sorted(unknown)}")


def parse_and_validate_pose_frame(
    payload: bytes,
    *,
    now_monotonic_ns: int,
    last_sequence: int | None,
    stale_threshold_ns: int = DEFAULT_STALE_THRESHOLD_NS,
) -> PoseFrame:
    data = decode_datagram(payload)
    result = parse_message(data)
    if not isinstance(result.message, PoseFrame):
        raise PoseProtocolError("expected pose_frame")
    validate_pose_frame(
        result.message,
        now_monotonic_ns=now_monotonic_ns,
        last_sequence=last_sequence,
        stale_threshold_ns=stale_threshold_ns,
    )
    return result.message


def build_pose_frame(
    *,
    sequence: int,
    capture_time_ns: int,
    send_time_ns: int,
    camera_id: str,
    pose_mode: str = "vision_3d",
    tracking_state: str = "tracking",
    joints: Sequence[Joint],
    camera_label: str | None = "synthetic",
) -> dict[str, Any]:
    return {
        "protocol_version": PROTOCOL_VERSION,
        "message_type": "pose_frame",
        "sequence": sequence,
        "capture_time_ns": capture_time_ns,
        "send_time_ns": send_time_ns,
        "camera_id": camera_id,
        "camera_label": camera_label,
        "pose_mode": pose_mode,
        "tracking_state": tracking_state,
        "coordinate_space": COORDINATE_SPACE,
        "joints": [
            {
                "id": j.id,
                "x": j.x,
                "y": j.y,
                "z": j.z,
                "valid": j.valid,
                **({"confidence": j.confidence} if j.confidence is not None else {}),
            }
            for j in joints
        ],
    }


def encode_pose_frame(frame_dict: Mapping[str, Any]) -> bytes:
    return json.dumps(frame_dict, separators=(",", ":")).encode("utf-8")