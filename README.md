# Motion-Controlled 3D Fighting Game (prototype)

**Repository:** https://github.com/Manthan0786/motion-fighting-game (default branch: `main`)

See [PROJECT_SPEC.md](PROJECT_SPEC.md) for full scope. **Current phase:** Milestone 1+ (stable tracker); see `docs/FEASIBILITY_REPORT.md` for Milestone 0.

## Prerequisites (target Mac)

- macOS **14+** (Vision 3D body pose)
- **Xcode** (recommended for GUI app, camera entitlements, and debugging) or Apple Command Line Tools + SwiftPM
- Optional: Godot 4.x (not required for Milestone 0)

## Motion tracker

```bash
cd motion-tracker
swift build -c release
.build/release/MotionTrackerProbe   # JSON: cameras + 3D joint list (no UI)
.build/release/MotionTracker        # SwiftUI app (Milestone 1+)
```

Grant **Camera** when prompted.

**Milestone 1 app flow:**

1. Choose **MacBook camera** or **iPhone (Continuity)** (refresh if iPhone was just connected).
2. **Start preview** — debug skeleton overlay (color = tracking quality).
3. **Calibrate neutral pose** (full body visible, arms relaxed).
4. Optional: switch cameras while running; **2D comparison** mode is labeled separately from 3D.

Coordinate details: [docs/POSE_COORDINATES.md](docs/POSE_COORDINATES.md).

**Milestone 2 — UDP to Godot**

- Protocol: [docs/TRACKER_GODOT_UDP.md](docs/TRACKER_GODOT_UDP.md) (Godot M3 branch — `127.0.0.1:47777`)
- Enable **Stream pose to Godot** in the tracker UI (or use `tools/protocol-test/send_pose_packet.py`)
- Godot: open `game/project.godot`, run main scene `pose_debug.tscn`

### Xcode

Install Xcode from the App Store, then open `motion-tracker/Package.swift` (File → Open) or generate a project after installing [XcodeGen](https://github.com/yonaskolb/XcodeGen) from `motion-tracker/project.yml` when added.

## Docs

- [docs/FEASIBILITY_REPORT.md](docs/FEASIBILITY_REPORT.md) — Milestone 0 findings