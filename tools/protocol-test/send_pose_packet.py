#!/usr/bin/env python3
"""Send synthetic pose UDP packets to the Godot receiver (Milestone 2 test tool)."""

import json
import socket
import sys
import time

HOST = "127.0.0.1"
PORT = 49377


def make_packet(seq: int, tracking_state: str = "tracking") -> dict:
    t = time.monotonic()
    return {
        "protocol_version": 1,
        "sequence": seq,
        "timestamp_monotonic_s": t,
        "send_timestamp_monotonic_s": t,
        "camera_unique_id": "synthetic-test-camera",
        "pose_mode": "vision_3d",
        "tracking_state": tracking_state,
        "calibration_applied": False,
        "joints": [
            {"name": "human_root_3D", "x": 0.0, "y": 0.9, "z": 0.0, "valid": True},
            {"name": "human_left_wrist_3D", "x": -0.35, "y": 1.2, "z": 0.1, "valid": True},
            {"name": "human_right_wrist_3D", "x": 0.35, "y": 1.2, "z": 0.1, "valid": True},
        ],
    }


def main() -> None:
    count = int(sys.argv[1]) if len(sys.argv) > 1 else 30
    interval = float(sys.argv[2]) if len(sys.argv) > 2 else 1.0 / 30.0
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    for seq in range(1, count + 1):
        payload = json.dumps(make_packet(seq)).encode("utf-8")
        sock.sendto(payload, (HOST, PORT))
        print(f"sent seq={seq} bytes={len(payload)}")
        time.sleep(interval)
    sock.close()


if __name__ == "__main__":
    main()