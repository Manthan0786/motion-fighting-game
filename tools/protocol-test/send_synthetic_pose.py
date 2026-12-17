#!/usr/bin/env python3
"""Send synthetic pose_frame UDP packets for Godot / parser testing (Milestone 2)."""
from __future__ import annotations

import argparse
import math
import socket
import sys
import time
from pathlib import Path

# Allow running without installing a package
sys.path.insert(0, str(Path(__file__).resolve().parent))

from pose_protocol import (  # noqa: E402
    DEFAULT_STALE_THRESHOLD_NS,
    Joint,
    VISION_3D_JOINT_IDS,
    build_pose_frame,
    encode_pose_frame,
)

DEFAULT_HOST = "127.0.0.1"
DEFAULT_PORT = 17351
DEFAULT_HZ = 30.0
SYNTHETIC_CAMERA_ID = "synthetic-camera-00000000"


def neutral_joints() -> dict[str, Joint]:
    """Rough T-pose-ish neutral in normalized_calibration_v1."""
    positions: dict[str, tuple[float, float, float]] = {
        "human_root_3D": (0.0, 0.0, 0.0),
        "human_spine_3D": (0.0, 0.25, 0.0),
        "human_center_shoulder_3D": (0.0, 0.45, 0.0),
        "human_center_head_3D": (0.0, 0.55, 0.02),
        "human_top_head_3D": (0.0, 0.62, 0.02),
        "human_left_shoulder_3D": (-0.18, 0.45, 0.0),
        "human_right_shoulder_3D": (0.18, 0.45, 0.0),
        "human_left_elbow_3D": (-0.35, 0.42, 0.0),
        "human_right_elbow_3D": (0.35, 0.42, 0.0),
        "human_left_wrist_3D": (-0.45, 0.38, 0.0),
        "human_right_wrist_3D": (0.45, 0.38, 0.0),
        "human_left_hip_3D": (-0.1, 0.0, 0.0),
        "human_right_hip_3D": (0.1, 0.0, 0.0),
        "human_left_knee_3D": (-0.1, -0.35, 0.05),
        "human_right_knee_3D": (0.1, -0.35, 0.05),
        "human_left_ankle_3D": (-0.1, -0.7, 0.08),
        "human_right_ankle_3D": (0.1, -0.7, 0.08),
    }
    joints: dict[str, Joint] = {}
    for jid in VISION_3D_JOINT_IDS:
        x, y, z = positions.get(jid, (0.0, 0.0, 0.0))
        joints[jid] = Joint(id=jid, x=x, y=y, z=z, valid=True)
    return joints


def animate_joints(base: dict[str, Joint], t: float) -> list[Joint]:
    """Slight right-arm wave for visible motion in rig tests."""
    out: list[Joint] = []
    wave = 0.12 * math.sin(t * 2.0)
    for jid in sorted(VISION_3D_JOINT_IDS):
        j = base[jid]
        x, y, z = j.x, j.y, j.z
        if jid == "human_right_wrist_3D":
            y += wave
            z += 0.05 * math.cos(t * 2.0)
        if jid == "human_right_elbow_3D":
            y += wave * 0.5
        out.append(Joint(id=jid, x=x, y=y, z=z, valid=j.valid))
    return out


def monotonic_ns() -> int:
    return time.monotonic_ns()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--host", default=DEFAULT_HOST)
    parser.add_argument("--port", type=int, default=DEFAULT_PORT)
    parser.add_argument("--hz", type=float, default=DEFAULT_HZ, help="Send rate")
    parser.add_argument("--count", type=int, default=0, help="Stop after N frames (0 = forever)")
    parser.add_argument("--dry-run", action="store_true", help="Print one JSON frame and exit")
    parser.add_argument(
        "--tracking-state",
        default="tracking",
        choices=["tracking", "degraded", "lost", "no_observation", "calibrating"],
    )
    args = parser.parse_args()

    base = neutral_joints()
    seq = 1
    capture = monotonic_ns()
    send = monotonic_ns()
    joints = animate_joints(base, 0.0)
    frame = build_pose_frame(
        sequence=seq,
        capture_time_ns=capture,
        send_time_ns=send,
        camera_id=SYNTHETIC_CAMERA_ID,
        tracking_state=args.tracking_state,
        joints=joints,
        camera_label="Synthetic protocol-test sender",
    )

    if args.dry_run:
        print(encode_pose_frame(frame).decode("utf-8"))
        return 0

    period = 1.0 / args.hz if args.hz > 0 else 0.033
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        sent = 0
        t0 = time.monotonic()
        while True:
            t = time.monotonic() - t0
            capture = monotonic_ns()
            joints = animate_joints(base, t)
            send = monotonic_ns()
            # Keep capture within stale threshold for receivers using wall-aligned start
            if send - capture > DEFAULT_STALE_THRESHOLD_NS // 2:
                capture = send - 1_000_000
            frame = build_pose_frame(
                sequence=seq,
                capture_time_ns=capture,
                send_time_ns=send,
                camera_id=SYNTHETIC_CAMERA_ID,
                tracking_state=args.tracking_state,
                joints=joints,
            )
            payload = encode_pose_frame(frame)
            sock.sendto(payload, (args.host, args.port))
            seq += 1
            sent += 1
            if args.count and sent >= args.count:
                break
            time.sleep(max(0.0, period - (time.monotonic() - t0 - t)))
    finally:
        sock.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())