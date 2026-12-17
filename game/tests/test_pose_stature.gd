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
	var seated := stand.duplicate(true)
	seated["left_ankle"] = Vector3(-0.1, 0.72, 0)
	seated["right_ankle"] = Vector3(0.1, 0.72, 0)
	seated["left_knee"] = Vector3(-0.1, 0.75, 0)
	seated["right_knee"] = Vector3(0.1, 0.75, 0)
	if Stature.is_standing(seated):
		push_error("expected seated fail")
		quit(1)
	print("test_pose_stature: all passed")
	quit(0)