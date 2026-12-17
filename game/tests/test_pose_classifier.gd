extends SceneTree

const Classifier = preload("res://scripts/pose/pose_action_classifier.gd")

func _initialize() -> void:
	var c = Classifier.new()
	c.min_valid_joints = 4
	var t := 0.0
	var base := {
		"left_shoulder": Vector3(-0.2, 1.4, 0),
		"right_shoulder": Vector3(0.2, 1.4, 0),
		"left_wrist": Vector3(-0.2, 1.2, 0),
		"right_wrist": Vector3(0.2, 1.2, 0),
		"left_elbow": Vector3(-0.2, 1.3, 0),
		"right_elbow": Vector3(0.2, 1.3, 0),
		"root": Vector3(0, 1.0, 0),
		"spine": Vector3(0, 1.2, 0),
	}
	for i in 6:
		c.ingest(base, t)
		t += 0.05
	var punch_pos := base.duplicate(true)
	punch_pos["right_wrist"] = Vector3(0.4, 1.2, -0.5)
	var action = c.ingest(punch_pos, t)
	if action != Classifier.Action.PUNCH:
		push_error("expected punch got %s" % str(action))
		quit(1)
	print("test_pose_classifier: all passed")
	quit(0)