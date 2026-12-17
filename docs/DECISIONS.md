# Technical decisions

| Date | Decision | Rationale |
|------|----------|-----------|
| 2026-12-16 | SwiftPM for Milestone 0 tracker; Xcode GUI via opening `Package.swift` | This Mac had Command Line Tools only (no full Xcode.app); SPM builds and links Vision successfully. |
| 2026-12-16 | Drop-in frame policy for pose | Avoid unbounded latency; count dropped pose frames when Vision is still processing. |
| 2026-12-16 | macOS has no `supportedDepthDataFormats` on capture formats | Documented in feasibility; do not assume depth from Mac/iPhone Continuity streams on macOS. |
| 2026-12-17 | M1 tracking loss via required-landmark set + consecutive empty frames | 3D API does not expose per-joint confidence; do not invent scores. |
| 2026-12-17 | Separate Mac vs Continuity camera pickers | Matches user story; hot-swap restarts capture on the selected device. |
| 2026-12-17 | JSON UDP v1 on `127.0.0.1:49377` (Swift tracker schema) | Single protocol doc; Godot `PosePacketParser` accepts `protocol_version` + `joints` array. |
| 2026-12-17 | Stale/out-of-order rejection in `PoseBus` | 250 ms packet age, 1 s tracker timeout, monotonic `sequence` with wrap-safe compare. |
| 2026-12-17 | Runtime capsule humanoid + direction-based bone posing | Sparse landmarks drive bone directions; calibration subtracts neutral; tracking loss blends to rest pose. |
| 2026-12-17 | CPU rule-based FSM + Area3D hit/hurt layers | Layers 8=hitbox, 16=hurtbox; keyboard completes a full round for M4 acceptance. |
| 2026-12-17 | Velocity-window pose classifier for combat | Documented in docs/ACTION_THRESHOLDS.md; `PoseCombatBridge` triggers hits while rig keeps full-body update. |
| 2026-12-17 | LatencyTracker median/p95 on capture→receive | Definition in docs/LATENCY_TESTING.md; debug overlay toggled with F3. |