#!/bin/sh
# Smoke-test: build motion-tracker and ensure UDP sender compiles (Godot v1 schema).
set -e
cd "$(dirname "$0")/../../motion-tracker"
swift build -c release
echo "swift_build_ok"
python3 ../tools/protocol-test/send_pose_packet.py --validate-only