# Technical decisions

| Date | Decision | Rationale |
|------|----------|-----------|
| 2026-12-16 | SwiftPM for Milestone 0 tracker; Xcode GUI via opening `Package.swift` | This Mac had Command Line Tools only (no full Xcode.app); SPM builds and links Vision successfully. |
| 2026-12-16 | Drop-in frame policy for pose | Avoid unbounded latency; count dropped pose frames when Vision is still processing. |
| 2026-12-16 | macOS has no `supportedDepthDataFormats` on capture formats | Documented in feasibility; do not assume depth from Mac/iPhone Continuity streams on macOS. |
| 2026-12-17 | M1 tracking loss via required-landmark set + consecutive empty frames | 3D API does not expose per-joint confidence; do not invent scores. |
| 2026-12-17 | Separate Mac vs Continuity camera pickers | Matches user story; hot-swap restarts capture on the selected device. |