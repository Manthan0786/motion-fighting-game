# Motion Tracker (Swift / macOS)

Milestone 0 feasibility app: camera enumeration (including Continuity iPhone when present), live preview, `VNDetectHumanBodyPose3DRequest` with skeleton overlay, optional **2D comparison** (`VNDetectHumanBodyPoseRequest`), and internal latency metrics.

## Layout

Matches spec §15 (stubs for later milestones):

- `Sources/App` — SwiftUI shell
- `Sources/Camera` — AVFoundation discovery and capture
- `Sources/PoseEstimation` — Vision 3D / 2D
- `Sources/Diagnostics` — FPS and processing stats
- `Sources/Calibration`, `PoseProcessing`, `Networking` — placeholders for Milestone 1+

## Build

```bash
swift build -c release
```

`MotionTracker.xcodeproj` — use **File → Open → Package.swift** in Xcode when Xcode.app is installed; a generated `.xcodeproj` can be added later via XcodeGen if the team standardizes on it.