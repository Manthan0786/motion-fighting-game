# Technical decisions

| Date | Decision | Rationale |
|------|----------|-----------|
| 2026-12-16 | SwiftPM for Milestone 0 tracker; Xcode GUI via opening `Package.swift` | CLT builds Vision successfully; Xcode optional. |
| 2026-12-16 | Drop-in frame policy for pose | Avoid unbounded latency; count dropped pose frames. |
| 2026-12-16 | macOS has no `supportedDepthDataFormats` on capture formats | Documented in feasibility. |
| 2026-12-17 | M1 tracking loss via required-landmark set + consecutive empty frames | 3D API does not expose per-joint confidence. |
| 2026-12-17 | Separate Mac vs Continuity camera pickers | Hot-swap restarts capture on selected device. |
| 2026-12-17 | JSON UDP v1 on `127.0.0.1:47777` | Godot `PosePacketParser` + Swift `PoseUDPSender` aligned. |
| 2026-12-17 | Vision keys → Godot landmark names on wire | `GodotJointNames.swift` maps to `pose_bone_map.gd`. |
| 2026-12-17 | Stale/out-of-order rejection in `PoseBus` | 500 ms stale threshold; 1 s tracker timeout. |
| 2026-12-17 | Runtime capsule humanoid + direction-based bone posing | Sparse landmarks; calibration + tracking-loss blend. |
| 2026-12-17 | CPU rule-based FSM + Area3D hit/hurt layers | Keyboard round for M4 acceptance. |
| 2026-12-17 | Velocity-window pose classifier for combat | docs/ACTION_THRESHOLDS.md |
| 2026-12-17 | LatencyTracker median/p95 on capture→receive | docs/LATENCY_TESTING.md; F3 overlay. |
| 2026-12-19 | UDP v1 raw meters; Godot **C** only; Swift normalization OFF default | No wire normalization flag; `PoseGeometryGuard` rejects collapsed poses. |
| 2026-12-19 | Limb solve + `PoseJointWorld` FK tests | Seated/standing movement suite; combat bridge autowires calibration. |