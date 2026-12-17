#!/usr/bin/env python3
"""
Send synthetic pose UDP packets compatible with Godot PosePacketParser (port 47777).
Matches tools/protocol-test/send_pose.py on cursor/m3-rig-response-6bb6.
"""

from __future__ import annotations

import argparse
import json
import math
import socket
import time

HOST = "127.0.0.1"
DEFAULT_PORT = 47777

JOINT_NAMES = [
    "root",
    "spine",
    "left_shoulder",
    "right_shoulder",
    "left_elbow",
    "right_elbow",
    "left_wrist",
    "right_wrist",
    "left_hip",
    "right_hip",
    "left_knee",
    "right_knee",
    "left_ankle",
    "right_ankle",
    "head",
]


def neutral_joints(t: float) -> dict:
    joints = {}
    sway = 0.05 * math.sin(t * 2.0)
    for name in JOINT_NAMES:
        y = 1.0
        if "ankle" in name:
            y = 0.2
        elif "knee" in name:
            y = 0.6
        if "wrist" in name:
            y = 1.1
            x = -0.5 + sway if "left" in name else 0.5 + sway
            joints[name] = {"x": x, "y": y, "z": 0.0, "valid": True}
            continue
        x = -0.2 + sway if "left" in name else (0.2 + sway if "right" in name else 0.0)
        joints[name] = {"x": x, "y": y, "z": 0.0, "valid": True}
    return joints


def build_packet(seq: int, capture_ns: int) -> dict:
    return {
        "version": 1,
        "seq": seq,
        "capture_timestamp_ns": capture_ns,
        "send_timestamp_ns": time.time_ns(),
        "camera_id": "synthetic",
        "pose_mode": "vision_3d",
        "tracking_state": "ok",
        "joints": neutral_joints(seq * 0.05),
    }


def validate_packet(obj: dict) -> None:
    for key in [
        "version",
        "seq",
        "capture_timestamp_ns",
        "send_timestamp_ns",
        "camera_id",
        "pose_mode",
        "tracking_state",
        "joints",
    ]:
        if key not in obj:
            raise ValueError(f"missing {key}")
    if int(obj["version"]) != 1:
        raise ValueError("bad version")
    if not isinstance(obj["joints"], dict):
        raise ValueError("joints must be object")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=DEFAULT_PORT)
    parser.add_argument("--count", type=int, default=60)
    parser.add_argument("--hz", type=float, default=30.0)
    parser.add_argument("--validate-only", action="store_true")
    args = parser.parse_args()

    pkt = build_packet(1, time.time_ns())
    validate_packet(pkt)
    if args.validate_only:
        print("validate-only OK")
        return

    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    interval = 1.0 / args.hz if args.hz > 0 else 0.033
    for seq in range(args.count):
        capture_ns = time.time_ns()
        payload = json.dumps(build_packet(seq, capture_ns), separators=(",", ":"))
        validate_packet(json.loads(payload))
        sock.sendto(payload.encode("utf-8"), (HOST, args.port))
    sock.close()
    print(f"Sent {args.count} packets to {HOST}:{args.port}")


if __name__ == "__main__":
    main()