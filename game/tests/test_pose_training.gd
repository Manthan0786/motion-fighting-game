extends SceneTree

const Evaluator = preload("res://scripts/training/pose_training_evaluator.gd")
const Stature = preload("res://scripts/pose/pose_stature.gd")

func _standing_base() -> Dictionary:
	return {
		"left_wrist": Vector3(-0.25, 1.0, 0),
		"right_wrist": Vector3(0.25, 1.0, 0),
		"left_shoulder": Vector3(-0.22, 1.38, 0),
		"right_shoulder": Vector3(0.22, 1.38, 0),
		"left_elbow": Vector3(-0.28, 1.18, 0),
		"right_elbow": Vector3(0.28, 1.18, 0),
		"left_hip": Vector3(-0.12, 1.05, 0),
		"right_hip": Vector3(0.12, 1.05, 0),
		"left_knee": Vector3(-0.12, 0.65, 0),
		"right_knee": Vector3(0.12, 0.65, 0),
		"left_ankle": Vector3(-0.12, 0.2, 0),
		"right_ankle": Vector3(0.12, 0.2, 0),
		"spine": Vector3(0, 1.28, 0),
		"root": Vector3(0, 1.02, 0),
		"head": Vector3(0, 1.62, 0),
	}


func _seated_base() -> Dictionary:
	return {
		"left_wrist": Vector3(-0.22, 1.02, 0),
		"right_wrist": Vector3(0.22, 1.02, 0),
		"left_shoulder": Vector3(-0.2, 1.35, 0),
		"right_shoulder": Vector3(0.2, 1.35, 0),
		"left_elbow": Vector3(-0.24, 1.18, 0),
		"right_elbow": Vector3(0.24, 1.18, 0),
		"spine": Vector3(0, 1.22, 0),
		"head": Vector3(0, 1.55, 0),
		"left_hip": Vector3(-0.1, 1.0, 0),
		"left_knee": Vector3(-0.1, 0.95, 0),
		"left_ankle": Vector3(-0.1, 0.88, 0),
	}


func _run_drill(e: Evaluator, base: Dictionary) -> bool:
	var t := 0.0
	for i in 12:
		e.register_packet(t)
		t += 0.05
	if not e.step_satisfied(Evaluator.StepKind.TRACKER_READY, base, t, 0.05):
		push_error("tracker ready: %s" % e.last_quality_message)
		return false
	e.reset_step()
	t = 0.0
	var ok := false
	for i in 10:
		ok = e.step_satisfied(Evaluator.StepKind.STAND_NEUTRAL, base, t, 0.05)
		t += 0.05
	if not ok:
		push_error("neutral: %s" % e.last_quality_message)
		return false
	var arms := base.duplicate(true)
	arms["left_wrist"] = Vector3(-0.2, 1.85, 0)
	arms["right_wrist"] = Vector3(0.2, 1.85, 0)
	if not e.step_satisfied(Evaluator.StepKind.RAISE_ARMS, arms, t, 0.05):
		push_error("arms up failed")
		return false
	return true


func _initialize() -> void:
	var e := Evaluator.new()
	e.neutral_hold_s = 0.25
	e.min_fresh_rate_hz = 4.0
	e.bus_rate_override_hz = 12.0
	if not _run_drill(e, _standing_base()):
		quit(1)
	e = Evaluator.new()
	e.neutral_hold_s = 0.25
	e.min_fresh_rate_hz = 4.0
	e.bus_rate_override_hz = 12.0
	if not _run_drill(e, _seated_base()):
		push_error("seated drill failed")
		quit(1)
	print("test_pose_training: all passed")
	quit(0)