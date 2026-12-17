# Game tests

Godot test harness (GUT) is optional for the prototype.

**Milestone 2 manual check:**

1. Open `game/` in Godot 4.3+ and run `pose_debug.tscn`.
2. `python3 tools/protocol-test/send_pose_packet.py` — status should show accepted packets.
3. Run Swift `MotionTracker` with UDP streaming enabled while in frame.