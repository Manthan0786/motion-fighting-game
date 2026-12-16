# Milestone 0 — Technical feasibility report

**Date:** 2026-12-16  
**Repo:** `motion-fighting-game` / `motion-tracker`  
**Machine:** Apple Silicon MacBook (self-hosted worker), macOS **27.0.1** (build **26A434**)

## 1. Environment inspection (read-only)

| Component | Result |
|-----------|--------|
| macOS | **27.0.1** (`sw_vers`) |
| Swift | **6.4** (swiftlang-6.4.0.34.1), target `arm64-apple-macosx27.0.0` |
| Xcode.app | **Not installed** (`/Applications/Xcode.app` absent). Active developer dir: **Command Line Tools** only (`xcode-select` → `/Library/Developer/CommandLineTools`). `xcodebuild` unavailable. |
| macOS SDK (CLT) | **27.0** (`MacOSX27.0.sdk`) |
| Godot | **Not found** (`godot` not on `PATH`; no Godot.app under `/Applications` or `~/Applications`) |

**Implication:** Milestone 0 tracker was built with **Swift Package Manager** + CLT. A full **Xcode.app** install is still recommended for GUI debugging, Instruments, and conventional `MotionTracker.xcodeproj` workflows. Godot verification waits until Milestone 3+.

## 2. Vision 3D API (compile + SDK)

- `VNDetectHumanBodyPose3DRequest` **compiles and links** against the installed macOS 27 SDK.
- `MotionTrackerProbe` reports **`supported3DJointCount`: 17** with SDK joint keys:

  `human_top_head_3D`, `human_center_head_3D`, `human_center_shoulder_3D`, `human_left_shoulder_3D`, `human_right_shoulder_3D`, `human_spine_3D`, `human_left_elbow_3D`, `human_right_elbow_3D`, `human_left_wrist_3D`, `human_right_wrist_3D`, `human_root_3D`, `human_left_hip_3D`, `human_right_hip_3D`, `human_left_knee_3D`, `human_right_knee_3D`, `human_left_ankle_3D`, `human_right_ankle_3D`

- **Coordinate reference (3D):** `VNHumanBodyPose3DObservation` exposes root-relative 3D points (`VNHumanBodyRecognizedPoint3D`), `pointInImage(_:)` for 2D projection on the preview, and `cameraRelativePosition(_:)` for camera-relative transforms. Height uses `bodyHeight` with `heightEstimation` (reference vs measured when depth/LiDAR-backed paths exist on supported platforms).

- **2D comparison:** `VNDetectHumanBodyPoseRequest` is wired separately in the UI and labeled **“2D comparison only — not 3D”**.

## 3. Cameras (AVFoundation)

Probe on this machine:

| Device | `deviceType` | Continuity iPhone? | Notes |
|--------|--------------|-------------------|--------|
| MacBook Pro Camera | `builtInWideAngleCamera` | No | `uniqueID` `6C707041-05AC-0010-0008-000000000001` |

**Continuity iPhone:** **Not present** during this run (no iPhone paired/connected as external camera). The app discovers `builtInWideAngleCamera` and `.external` per Apple’s Continuity guidance; when an iPhone is available it should appear as an external device (name/model often contains “iPhone”). **Re-test on the target M4 Mac with USB and wireless Continuity** before Milestone 1 sign-off.

**Depth:** On **macOS**, `AVCaptureDevice.Format.supportedDepthDataFormats` and `AVCaptureDepthDataOutput` are **API-unavailable**. Do **not** assume MacBook or Continuity streams expose depth to the Mac capture stack; rely on Vision’s RGB 3D estimate and document limits.

## 4. Milestone 0 app deliverable

Minimal SwiftUI app (`motion-tracker`, `swift build -c release`):

- Enumerates cameras and shows device metadata.
- Live preview + skeleton overlay (3D primary; 2D comparison mode).
- Metrics panel: camera FPS, pose updates/s, Vision processing (last/median/p95 ms), capture-callback→pose-result latency (median/p95), dropped pose frames.

**Automated probe (no UI):** `.build/release/MotionTrackerProbe` → JSON camera list + 3D joint enumeration.

### Interactive pose / latency tests (developer checklist)

This agent environment did **not** run a human-in-frame exercise (no guaranteed camera permission + full-body subject for sustained capture). On your Mac:

1. Run `.build/release/MotionTracker`.
2. For **each** available camera (Mac, then iPhone when connected), record 60s metrics at **neutral stand**, **arms raised**, **squat**, **leg lift**, **slow punch**, **slow kick** (full body in frame).
3. Export numbers from the on-screen panel; optionally save `MotionTrackerProbe` output when switching devices.

**Measurement definition:** *Capture callback → pose result* uses `CACurrentMediaTime()` at `AVCaptureVideoDataOutput` delivery vs completion of `VNDetectHumanBodyPose3DRequest` on a background queue. This is **internal pipeline** timing, not glass-to-glass display latency.

**Engineering targets (spec §12, not guarantees):** pose update ≥30 Hz where possible; median pipeline &lt;100 ms aspirational; always report **p95** and dropped frames.

## 5. Findings and limits

| Area | Status | Limit |
|------|--------|--------|
| Vision 3D on macOS 27 SDK | **Viable** | 17 sparse landmarks; single person; not mocap-grade |
| Mac built-in camera | **Detected** | Framing/lighting/occlusion affect quality |
| Continuity iPhone | **Not verified here** | Must re-test on user hardware |
| Depth on macOS capture | **Not available via AVFoundation depth APIs** | 3D pose is monocular estimate |
| Xcode / Godot on this host | **Missing** | Install for IDE game milestones |
| End-to-end latency to Godot | **Out of scope M0** | Milestone 2 |

## 6. Architecture viability

**Proceed** with the spec’s two-process design (Swift tracker → UDP → Godot) **if**:

1. Continuity iPhone is discoverable on the **primary dev Mac** (or Mac-only fallback is acceptable short-term).
2. Interactive 3D pose quality and measured pose-update rate meet team thresholds on that Mac.

A **2D-only fallback** would support a **reduced** prototype but would **not** satisfy full-body 3D locomotion / depth-dependent goals; it must stay explicitly labeled `vision_2d_fallback`.

## 7. Recommended next step (Milestone 1)

1. Install **Xcode.app** on the target Mac; open `motion-tracker/Package.swift`.
2. Complete interactive camera + pose scenarios for Mac and iPhone; paste metrics into this doc or `docs/LATENCY_TESTING.md`.
3. Implement camera switching, tracking-loss detection, calibration stub, and stabilize module layout under `MotionTracker.xcodeproj` (XcodeGen or native project) if required by the team.
4. Install **Godot 4.x** when starting Milestone 3; no game work before tracker sign-off.

## 8. Repository / remote note

Origin clone URL `https://origin.cursor.com/git/manthanbhardwaj4337/tmp-4d964e0bc5b3a9ba.git` failed on this host (**Origin token expired**). Work was committed locally under `~/Github/motion-fighting-game`; push after `origin auth login`.