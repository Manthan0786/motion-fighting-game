extends SceneTree

const Evaluator = preload("res://scripts/training/pose_training_evaluator.gd")

func _initialize() -> void:
	var e := Evaluator.new()
	e.neutral_hold_s = 0.2
	var t := 0.0
	var base := {
		"left_wrist": Vector3(-0.2, 1.0, 0),
		"right_wrist": Vector3(0.2, 1.0, 0),
		"left_ankle": Vector3(-0.1, 0.2, 0),
		"right_ankle": Vector3(0.1, 0.2, 0),
		"spine": Vector3(0, 1.2, 0),
		"root": Vector3(0, 1.0, 0),
		"head": Vector3(0, 1.55, 0),
		"left_shoulder": Vector3(-0.2, 1.4, 0),
		"right_shoulder": Vector3(0.2, 1.4, 0),
	}
	var ok := false
	for i in 8:
		ok = e.step_satisfied(Evaluator.StepKind.STAND_NEUTRAL, base, t, 0.05)
		t += 0.05
	if not ok:
		push_error("neutral hold failed")
		quit(1)
	var arms := base.duplicate(true)
	arms["left_wrist"] = Vector3(-0.2, 1.8, 0)
	arms["right_wrist"] = Vector3(0.2, 1.8, 0)
	if not e.step_satisfied(Evaluator.StepKind.RAISE_ARMS, arms, t, 0.05):
		push_error("arms up failed")
		quit(1)
	print("test_pose_training: all passed")
	quit(0)