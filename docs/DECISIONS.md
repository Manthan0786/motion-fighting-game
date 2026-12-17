# Technical decisions

| Date | Decision | Rationale |
|------|----------|-----------|
| 2026-12-16 | SwiftPM for Milestone 0 tracker; Xcode GUI via opening `Package.swift` | This Mac had Command Line Tools only (no full Xcode.app); SPM builds and links Vision successfully. |
| 2026-12-16 | Drop-in frame policy for pose | Avoid unbounded latency; count dropped pose frames when Vision is still processing. |
| 2026-12-16 | macOS has no `supportedDepthDataFormats` on capture formats | Documented in feasibility; do not assume depth from Mac/iPhone Continuity streams on macOS. |
| 2026-12-17 | UDP pose **protocol_version 1** as UTF-8 JSON on `127.0.0.1:17351` | Spec allows JSON for first spike; one datagram per message; reference parser in `tools/protocol-test/`. |
| 2026-12-17 | Wire `vision_2d_fallback` maps from Swift `vision_2d_comparison` | PROJECT_SPEC names `vision_2d_fallback`; M0 Swift enum keeps comparison label until Networking sends. |