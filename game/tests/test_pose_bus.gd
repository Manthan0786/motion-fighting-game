extends SceneTree

const PosePacketRes = preload("res://scripts/pose/pose_packet.gd")
const PoseBusRes = preload("res://scripts/pose/pose_bus.gd")

func _initialize() -> void:
	var failures := 0
	failures += _test_seq_newer()
	failures += _test_stale_reject()
	if failures > 0:
		quit(1)
	else:
		print("test_pose_bus: all passed")
		quit(0)


func _test_seq_newer() -> int:
	var bus: Node = PoseBusRes.new()
	if not bus.is_seq_newer(5, 4):
		push_error("seq 5 after 4")
		return 1
	if bus.is_seq_newer(3, 4):
		push_error("seq 3 after 4 should be false")
		return 1
	return 0


func _test_stale_reject() -> int:
	var bus: Node = PoseBusRes.new()
	var p = PosePacketRes.new()
	p.seq = 1
	p.capture_timestamp_s = 0.0
	var now_s: float = 2.0
	if bus.accept_packet(p, now_s, 500.0):
		push_error("stale packet should reject")
		return 1
	return 0