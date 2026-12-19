extends SceneTree

const Guard = preload("res://scripts/pose/pose_geometry_guard.gd")
const Stature = preload("res://scripts/pose/pose_stature.gd")


func _standing() -> Dictionary:
	return Stature.enrich_landmarks({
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
	})


func _seated_upper() -> Dictionary:
	return Stature.enrich_landmarks({
		"left_wrist": Vector3(-0.22, 1.02, 0),
		"right_wrist": Vector3(0.22, 1.02, 0),
		"left_shoulder": Vector3(-0.2, 1.35, 0),
		"right_shoulder": Vector3(0.2, 1.35, 0),
		"left_elbow": Vector3(-0.24, 1.18, 0),
		"right_elbow": Vector3(0.24, 1.18, 0),
		"spine": Vector3(0, 1.22, 0),
		"head": Vector3(0, 1.55, 0),
		"root": Vector3(0, 1.0, 0),
	})


func _collapsed_shoulders() -> Dictionary:
	var p := _standing()
	p["left_shoulder"] = Vector3(-0.01, 1.38, 0)
	p["right_shoulder"] = Vector3(0.01, 1.38, 0)
	return p


func _initialize() -> void:
	if not Guard.calibration_acceptable(_standing()):
		push_error("standing should calibrate")
		quit(1)
		return
	var seated_rep: Dictionary = Guard.calibration_report(_seated_upper())
	if not seated_rep.get("ok", false):
		push_error("seated upper should calibrate: %s" % seated_rep.get("message"))
		quit(1)
		return
	if Guard.calibration_acceptable(_collapsed_shoulders()):
		push_error("collapsed shoulders must reject")
		quit(1)
		return
	if Guard.tracking_geometry_ok(_collapsed_shoulders(), false):
		push_error("tracking guard collapsed")
		quit(1)
		return
	if not Guard.tracking_geometry_ok(_seated_upper(), true):
		push_error("seated upper should track")
		quit(1)
		return
	print("test_pose_geometry_guard: all passed")
	quit(0)