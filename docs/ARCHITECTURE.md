# Architecture (summary)

See [PROJECT_SPEC.md](../PROJECT_SPEC.md) §6.

| Milestone | Tracker | Game | Transport |
|-----------|---------|------|-------------|
| 0 | Camera → Vision → UI | — | — |
| 2+ | + UDP pose sender | UDP pose receiver | [UDP_PROTOCOL.md](UDP_PROTOCOL.md) v1, `127.0.0.1:17351` |

Synthetic testing without a camera: `tools/protocol-test/send_synthetic_pose.py`.