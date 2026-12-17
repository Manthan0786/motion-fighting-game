import pytest

from pose_protocol import (
    DEFAULT_STALE_THRESHOLD_NS,
    Joint,
    PoseProtocolError,
    build_pose_frame,
    decode_datagram,
    encode_pose_frame,
    parse_and_validate_pose_frame,
    parse_message,
    sequence_is_newer,
    validate_pose_frame,
    PoseFrame,
)


def _minimal_joints() -> list[Joint]:
    return [
        Joint(id="human_root_3D", x=0.0, y=0.0, z=0.0, valid=True),
        Joint(id="human_left_wrist_3D", x=-0.4, y=0.3, z=0.0, valid=True),
    ]


def _sample_frame_dict(seq: int = 1, capture_ns: int = 1_000_000_000) -> dict:
    return build_pose_frame(
        sequence=seq,
        capture_time_ns=capture_ns,
        send_time_ns=capture_ns + 500_000,
        camera_id="test-cam",
        joints=_minimal_joints(),
    )


def test_round_trip_parse_pose_frame():
    payload = encode_pose_frame(_sample_frame_dict())
    result = parse_message(decode_datagram(payload))
    assert isinstance(result.message, PoseFrame)
    assert result.message.sequence == 1
    assert result.message.pose_mode == "vision_3d"
    assert len(result.message.joints) == 2


def test_validate_accepts_fresh_sequence():
    frame = parse_message(decode_datagram(encode_pose_frame(_sample_frame_dict()))).message
    assert isinstance(frame, PoseFrame)
    now = frame.capture_time_ns + 1_000_000
    validate_pose_frame(frame, now_monotonic_ns=now, last_sequence=None)


def test_reject_stale():
    frame = parse_message(decode_datagram(encode_pose_frame(_sample_frame_dict()))).message
    assert isinstance(frame, PoseFrame)
    now = frame.capture_time_ns + DEFAULT_STALE_THRESHOLD_NS + 1
    with pytest.raises(PoseProtocolError, match="stale"):
        validate_pose_frame(frame, now_monotonic_ns=now, last_sequence=None)


def test_reject_out_of_order_sequence():
    frame = parse_message(decode_datagram(encode_pose_frame(_sample_frame_dict(seq=5)))).message
    assert isinstance(frame, PoseFrame)
    now = frame.capture_time_ns + 1
    with pytest.raises(PoseProtocolError, match="out-of-order"):
        validate_pose_frame(frame, now_monotonic_ns=now, last_sequence=5)


def test_2d_fallback_requires_null_z():
    bad = _sample_frame_dict()
    bad["pose_mode"] = "vision_2d_fallback"
    bad["joints"] = [{"id": "left_wrist", "x": 0, "y": 0, "z": 0.1, "valid": True}]
    with pytest.raises(PoseProtocolError, match="z null"):
        parse_message(decode_datagram(encode_pose_frame(bad)))


def test_malformed_json():
    with pytest.raises(PoseProtocolError):
        decode_datagram(b"not json")


def test_wrong_protocol_version():
    data = _sample_frame_dict()
    data["protocol_version"] = 99
    with pytest.raises(PoseProtocolError, match="protocol_version"):
        parse_message(data)


def test_heartbeat_message():
    hb = {
        "protocol_version": 1,
        "message_type": "heartbeat",
        "sequence": 1,
        "send_time_ns": 100,
        "tracking_state": "lost",
    }
    result = parse_message(hb)
    assert result.message.tracking_state == "lost"


def test_parse_and_validate_integration():
    payload = encode_pose_frame(_sample_frame_dict(seq=10, capture_ns=5_000_000_000))
    frame = parse_and_validate_pose_frame(
        payload,
        now_monotonic_ns=5_000_000_000 + 1_000_000,
        last_sequence=9,
    )
    assert frame.sequence == 10


def test_sequence_wrap_forward():
    assert sequence_is_newer(10, 4_294_967_000)
    assert not sequence_is_newer(4, 100)


def test_non_finite_joint_rejected():
    data = _sample_frame_dict()
    data["joints"][0]["x"] = float("nan")
    with pytest.raises(PoseProtocolError):
        parse_message(data)


def test_unknown_3d_joint_rejected_on_validate():
    data = _sample_frame_dict()
    data["joints"].append({"id": "not_a_real_joint", "x": 0, "y": 0, "z": 0, "valid": True})
    frame = parse_message(data).message
    assert isinstance(frame, PoseFrame)
    with pytest.raises(PoseProtocolError, match="unknown 3d"):
        validate_pose_frame(
            frame,
            now_monotonic_ns=frame.capture_time_ns + 1,
            last_sequence=None,
        )