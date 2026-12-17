#!/usr/bin/env python3
"""Send synthetic pose UDP packets to Godot (docs/UDP_PROTOCOL.md)."""
from __future__ import annotations

import argparse
import json
import socket
import time

DEFAULT_PORT = 47777
HOST = "127.0.0.1"

# Minimal 3D landmark set for synthetic motion (names are illustrative).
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
    sway = 0.05 * __import__("math").sin(t * 2.0)
    for name in JOINT_NAMES:
        y = 1.0
        if "ankle" in name or "knee" in name:
            y = 0.2 if "ankle" in name else 0.6
        if "wrist" in name:
            y = 1.1
            x = -0.5 if "left" in name else 0.5
            joints[name] = {"x": x + sway, "y": y, "z": 0.0, "valid": True}
            continue
        x = -0.2 if "left" in name else (0.2 if "right" in name else 0.0)
        joints[name] = {"x": x + sway, "y": y, "z": 0.0, "valid": True}
    return joints


def build_packet(seq: int, capture_ns: int) -> dict:
    send_ns = time.time_ns()
    return {
        "version": 1,
        "seq": seq,
        "capture_timestamp_ns": capture_ns,
        "send_timestamp_ns": send_ns,
        "camera_id": "synthetic",
        "pose_mode": "vision_3d",
        "tracking_state": "ok",
        "joints": neutral_joints(seq * 0.05),
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=DEFAULT_PORT)
    parser.add_argument("--count", type=int, default=120)
    parser.add_argument("--hz", type=float, default=30.0)
    parser.add_argument("--malformed", action="store_true", help="Send one bad packet first")
    args = parser.parse_args()

    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    interval = 1.0 / args.hz if args.hz > 0 else 0.033

    if args.malformed:
        sock.sendto(b"not json", (HOST, args.port))

    for seq in range(args.count):
        capture_ns = time.time_ns()
        payload = json.dumps(build_packet(seq, capture_ns), separators=(",", ":"))
        sock.sendto(payload.encode("utf-8"), (HOST, args.port))
        time.sleep(interval)

    sock.close()
    print(f"Sent {args.count} packets to {HOST}:{args.port}")


if __name__ == "__main__":
    main()