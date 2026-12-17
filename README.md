# Motion-Controlled 3D Fighting Game (prototype)

**Repository:** https://github.com/Manthan0786/motion-fighting-game (default branch: `main`)

See [PROJECT_SPEC.md](PROJECT_SPEC.md) for full scope. **Current phase:** Godot gameplay milestones M2+ (motion tracker M0–M1 on macOS).

## Prerequisites (target Mac)

- macOS **14+** (Vision 3D body pose)
- **Xcode** (recommended for GUI app, camera entitlements, and debugging) or Apple Command Line Tools + SwiftPM
- **Godot 4.4+** (stable) for the `game/` project

## Motion tracker (Milestone 0)

```bash
cd motion-tracker
swift build -c release
.build/release/MotionTrackerProbe   # JSON: cameras + 3D joint list (no UI)
.build/release/MotionTracker        # SwiftUI preview + 3D/2D pose overlay + metrics
```

Grant **Camera** when prompted. Select Mac built-in or Continuity iPhone (if listed), choose **3D** or **2D comparison** mode, stand full-body in frame, and read the performance panel (FPS, Vision ms, dropped frames).

### Xcode

Install Xcode from the App Store, then open `motion-tracker/Package.swift` (File → Open) or generate a project after installing [XcodeGen](https://github.com/yonaskolb/XcodeGen) from `motion-tracker/project.yml` when added.

## Game (Godot)

```bash
cd game
# Open project.godot in Godot 4.4+, or on Linux CI:
godot4 --headless --path . -s res://tests/test_pose_packet.gd
godot4 --headless --path . -s res://tests/test_pose_bus.gd
```

**M3 — rig response:** main scene `rig_debug.tscn` shows placeholder humanoid driven by UDP.

**M2 — pose protocol:** In another terminal:

```bash
python3 tools/protocol-test/send_pose.py --hz 30 --count 120
```

See [docs/UDP_PROTOCOL.md](docs/UDP_PROTOCOL.md).

## Docs

- [docs/FEASIBILITY_REPORT.md](docs/FEASIBILITY_REPORT.md) — Milestone 0 findings
- [docs/UDP_PROTOCOL.md](docs/UDP_PROTOCOL.md) — localhost pose JSON schema