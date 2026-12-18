# Motion-Controlled 3D Fighting Game (prototype)

**Repository:** https://github.com/Manthan0786/motion-fighting-game (default branch: `main`)

See [PROJECT_SPEC.md](PROJECT_SPEC.md) for full scope. Tracker M0–M1 + Godot gameplay M2–M6 on `main`.

## Prerequisites (target Mac)

- macOS **14+** (Vision 3D body pose)
- **Xcode** (recommended) or Apple Command Line Tools + SwiftPM
- **Godot 4.4+** for `game/`

## Motion tracker

```bash
cd motion-tracker
swift build -c release
.build/release/MotionTrackerProbe
.build/release/MotionTracker
```

1. Choose **MacBook** or **iPhone (Continuity)** camera → **Start preview**.
2. **Calibrate neutral pose** (full body in frame).
3. Enable **Stream pose to Godot (127.0.0.1:47777)** for live UDP.

Coordinates: [docs/POSE_COORDINATES.md](docs/POSE_COORDINATES.md). Protocol: [docs/UDP_PROTOCOL.md](docs/UDP_PROTOCOL.md).

```bash
tools/protocol-test/validate_swift_packet.sh
```

**Stopping the app:** use **Cmd+Q** or end the VS Code task with the trash icon (SIGTERM). Do **not** use **Ctrl+Z** in the terminal (suspends the shell and can wedge the camera). See [motion-tracker/SHUTDOWN.md](motion-tracker/SHUTDOWN.md).

## Game (Godot)

```bash
cd game
godot4 --path .
```

Main menu: rig debug, keyboard fight, motion fight. **F3** — latency overlay (Rate = accepted UDP packets/s; needs MotionTracker streaming).

**Pose / rig debug checklist:** (1) MotionTracker → **Stream pose to Godot** `127.0.0.1:47777`. (2) **F3**: `Rate > 0`, `Tracker=alive`. (3) Seated in frame → press **C** → **F3 `Calibrated=live`**. (4) Move upper body; legs stay mirror-seated until standing full-body. Leave **Apply calibration to UDP** off in the tracker unless using Swift neutral.

Synthetic UDP (no camera):

```bash
python3 tools/protocol-test/send_pose.py --hz 30 --count 120
```

## Docs

- [docs/FEASIBILITY_REPORT.md](docs/FEASIBILITY_REPORT.md)
- [docs/UDP_PROTOCOL.md](docs/UDP_PROTOCOL.md)
- [docs/LATENCY_TESTING.md](docs/LATENCY_TESTING.md)
- [docs/TRACKER_GODOT_UDP.md](docs/TRACKER_GODOT_UDP.md)