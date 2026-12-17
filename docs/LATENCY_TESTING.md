# Latency testing (game side)

## Pipeline slice measured in Godot

**Start:** `capture_timestamp_ns` from the UDP packet (tracker monotonic clock).  
**End:** first game-frame processing after `PoseUdpReceiver` accepts the packet (`Time.get_ticks_usec() * 1000`).

This is **not** glass-to-glass display latency. It excludes Vision processing and render present.

## Reporting

With debug overlay enabled (F3 in arena/rig scenes), the HUD shows:

- Pose update rate (accepted packets / s)
- Median and 95th percentile of the slice above (ms)
- Game FPS

Use `tools/protocol-test/send_pose.py` for repeatable load without a camera.