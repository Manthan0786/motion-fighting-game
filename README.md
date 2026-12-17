# Motion-Controlled 3D Fighting Game (prototype)

**Repository:** https://github.com/Manthan0786/motion-fighting-game (default branch: `main`)

See [PROJECT_SPEC.md](PROJECT_SPEC.md) for full scope. **Current phase:** Milestone 1–2 tracker + Godot gameplay M2–M6 on `main` after merge.

## Prerequisites (target Mac)

- macOS **14+** (Vision 3D body pose)
- **Xcode** (recommended for GUI app, camera entitlements, and debugging) or Apple Command Line Tools + SwiftPM
- **Godot 4.4+** (stable) for the `game/` project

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

- Protocol: [docs/UDP_PROTOCOL.md](docs/UDP_PROTOCOL.md) (`127.0.0.1:49377`)
- Enable **Stream pose to Godot** in the tracker UI (or use `tools/protocol-test/send_pose_packet.py`)

### Xcode

Install Xcode from the App Store, then open `motion-tracker/Package.swift` (File → Open).

## Game (Godot)

```bash
cd game
# Open project.godot in Godot 4.4+, or on Linux CI:
godot4 --headless --path . -s res://tests/test_pose_packet.gd
godot4 --headless --path . -s res://tests/test_pose_bus.gd
```

Main menu: keyboard fight, motion fight (UDP + classifier), rig debug. Legacy packet HUD: `scenes/menus/pose_debug.tscn`.

**Synthetic pose (no camera):**

```bash
python3 tools/protocol-test/send_pose_packet.py 120 0.033
```

**M6 — metrics:** press **F3** in fight/rig scenes for median/p95 latency, pose Hz, and FPS. See [docs/LATENCY_TESTING.md](docs/LATENCY_TESTING.md).

### Clean checkout (game)

1. Install Godot **4.4+** and open `game/project.godot`.
2. Run unit tests under `game/tests/`.
3. Play from main menu; optional `send_pose_packet.py` while in rig/motion scenes.

## Docs

- [docs/FEASIBILITY_REPORT.md](docs/FEASIBILITY_REPORT.md) — Milestone 0 findings
- [docs/UDP_PROTOCOL.md](docs/UDP_PROTOCOL.md) — localhost pose JSON schema
- [docs/ACTION_THRESHOLDS.md](docs/ACTION_THRESHOLDS.md) — motion combat classifier
- [docs/LATENCY_TESTING.md](docs/LATENCY_TESTING.md) — internal latency definition