extends SceneTree

const Stature = preload("res://scripts/pose/pose_stature.gd")

func _initialize() -> void:
	var stand := {
		"left_hip": Vector3(-0.1, 1.0, 0),
		"right_hip": Vector3(0.1, 1.0, 0),
		"left_knee": Vector3(-0.1, 0.6, 0),
		"right_knee": Vector3(0.1, 0.6, 0),
		"left_ankle": Vector3(-0.1, 0.15, 0),
		"right_ankle": Vector3(0.1, 0.15, 0),
		"head": Vector3(0, 1.6, 0),
		"root": Vector3(0, 1.0, 0),
	}
	if not Stature.is_standing(stand):
		push_error("expected standing")
		quit(1)
	var seated_upper := {
		"left_shoulder": Vector3(-0.2, 1.35, 0),
		"right_shoulder": Vector3(0.2, 1.35, 0),
		"left_wrist": Vector3(-0.22, 1.05, 0),
		"right_wrist": Vector3(0.22, 1.05, 0),
		"left_elbow": Vector3(-0.22, 1.2, 0),
		"right_elbow": Vector3(0.22, 1.2, 0),
		"spine": Vector3(0, 1.25, 0),
		"head": Vector3(0, 1.55, 0),
		"left_hip": Vector3(-0.1, 1.0, 0),
		"left_knee": Vector3(-0.1, 0.95, 0),
		"left_ankle": Vector3(-0.1, 0.88, 0),
	}
	if not Stature.upper_body_ok(seated_upper):
		push_error("seated upper should be ok")
		quit(1)
	var profile := Stature.quality_report(seated_upper)
	if profile["mode"] != "upper_body":
		push_error("expected upper_body mode got %s" % profile["mode"])
		quit(1)
	if not Stature.is_neutral_upper_body(seated_upper, true):
		push_error("seated neutral upper failed")
		quit(1)
	print("test_pose_stature: all passed")
	quit(0)