# Motion-Controlled 3D Fighting Game (prototype)

**Repository:** https://github.com/Manthan0786/motion-fighting-game (default branch: `main`)

See [PROJECT_SPEC.md](PROJECT_SPEC.md) for full scope. **Current phase:** Milestone 1+ (stable tracker); see `docs/FEASIBILITY_REPORT.md` for Milestone 0.

## Prerequisites (target Mac)

- macOS **14+** (Vision 3D body pose)
- **Xcode** (recommended for GUI app, camera entitlements, and debugging) or Apple Command Line Tools + SwiftPM
- Optional: Godot 4.x (not required for Milestone 0)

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

## Docs

- [docs/FEASIBILITY_REPORT.md](docs/FEASIBILITY_REPORT.md) — Milestone 0 findings