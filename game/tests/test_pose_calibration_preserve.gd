extends Node

const Cal = preload("res://scripts/pose/pose_calibration.gd")


func _standing_packet():
	var PosePacket = preload("res://scripts/pose/pose_packet.gd")
	var p = PosePacket.new()
	p.tracking_state = PosePacket.TrackingState.OK
	var joints := {
		"root": Vector3(0, 1.02, 0),
		"spine": Vector3(0, 1.28, 0),
		"left_shoulder": Vector3(-0.22, 1.38, 0),
		"right_shoulder": Vector3(0.22, 1.38, 0),
		"left_elbow": Vector3(-0.28, 1.18, 0),
		"right_elbow": Vector3(0.28, 1.18, 0),
		"left_wrist": Vector3(-0.25, 1.0, 0),
		"right_wrist": Vector3(0.25, 1.0, 0),
		"left_hip": Vector3(-0.12, 1.05, 0),
		"right_hip": Vector3(0.12, 1.05, 0),
		"left_knee": Vector3(-0.12, 0.65, 0),
		"right_knee": Vector3(0.12, 0.65, 0),
		"left_ankle": Vector3(-0.12, 0.2, 0),
		"right_ankle": Vector3(0.12, 0.2, 0),
		"head": Vector3(0, 1.62, 0),
	}
	for jname in joints.keys():
		var v: Vector3 = joints[jname]
		p.joints[jname] = {"x": v.x, "y": v.y, "z": -v.z, "valid": true}
	return p


func _collapsed_packet():
	var p = _standing_packet()
	p.joints["left_shoulder"] = {"x": -0.01, "y": 1.38, "z": 0.0, "valid": true}
	p.joints["right_shoulder"] = {"x": 0.01, "y": 1.38, "z": 0.0, "valid": true}
	return p


func _ready() -> void:
	var cal := Cal.new()
	add_child(cal)
	if not cal.capture_now(_standing_packet()):
		push_error("first capture")
		get_tree().quit(1)
		return
	var backup: Dictionary = cal.neutral.duplicate(true)
	if cal.capture_now(_collapsed_packet()):
		push_error("bad capture")
		get_tree().quit(1)
		return
	if cal.neutral.size() != backup.size():
		push_error("neutral corrupted")
		get_tree().quit(1)
		return
	if not cal.tracking_enabled():
		push_error("tracking lost")
		get_tree().quit(1)
		return
	print("test_pose_calibration_preserve: all passed")
	get_tree().quit(0)