extends Node3D

const EvaluatorRes = preload("res://scripts/training/pose_training_evaluator.gd")
const StatureRes = preload("res://scripts/pose/pose_stature.gd")
const PoseCalibrationRes = preload("res://scripts/pose/pose_calibration.gd")

var _evaluator := EvaluatorRes.new()
var _calibration: PoseCalibrationRes
var _rig_driver: Node
var _steps: Array[Dictionary] = []
var _step_index: int = 0
var _passed: Array[bool] = []
var _finished: bool = false
var _feedback: String = ""
var _last_delta: float = 0.0
var _neutral_calibrated: bool = false

@onready var _prompt: Label = %Prompt
@onready var _progress: Label = %ProgressLabel
@onready var _feedback_label: Label = %FeedbackLabel
@onready var _summary: Control = %SummaryPanel
@onready var _summary_text: Label = %SummaryText
@onready var _skip_btn: Button = %SkipButton
@onready var _retry_btn: Button = %RetryButton
@onready var _menu_btn: Button = %MenuButton


func _ready() -> void:
	_skip_btn.pressed.connect(_on_skip_pressed)
	_retry_btn.pressed.connect(_on_retry_pressed)
	_menu_btn.pressed.connect(_on_menu_pressed)
	_steps = [
		{
			"kind": EvaluatorRes.StepKind.TRACKER_READY,
			"prompt": (
				"Step 1 — Connect MotionTracker UDP → 127.0.0.1:47777\n"
				+ "F3 must show Rate > 0 Hz (tracker “Apply calibration to UDP” OFF). Seated OK."
			),
		},
		{
			"kind": EvaluatorRes.StepKind.STAND_NEUTRAL,
			"prompt": (
				"Step 2 — Neutral upper body (calibrate)\n"
				+ "Hold still — auto-calibrate — or press C when Rate > 0"
			),
		},
		{
			"kind": EvaluatorRes.StepKind.RAISE_ARMS,
			"prompt": "Raise both arms\nLift hands above your head",
		},
		{
			"kind": EvaluatorRes.StepKind.STEP_LEFT,
			"prompt": "Lean / step left\nShift shoulders left (small lean OK when seated)",
		},
		{
			"kind": EvaluatorRes.StepKind.PUNCH,
			"prompt": "Punch\nSnap one hand forward toward the camera",
		},
		{
			"kind": EvaluatorRes.StepKind.BLOCK,
			"prompt": "Block\nBring both forearms up in front of your chest",
		},
	]
	_passed.resize(_steps.size())
	_passed.fill(false)
	_begin_step(0)
	var vis := $PlayerFighter/HumanoidVisual
	if vis != null and vis.has_method("enforce_mirror_idle"):
		vis.show_landmark_debug = false
		vis.enforce_mirror_idle(true)
	_calibration = vis.get_node_or_null("PoseCalibration") as PoseCalibrationRes
	_rig_driver = vis.get_node_or_null("PoseRigDriver")
	if _rig_driver != null:
		_rig_driver.stable_freeze_enabled = false
	PoseBus.pose_received.connect(_on_pose)


func _process(delta: float) -> void:
	_last_delta = delta
	if _finished:
		return
	var rate_hz: float = PoseBus.receive_rate_hz()
	var msg := _evaluator.last_quality_message
	if rate_hz < _evaluator.min_fresh_rate_hz and _step_index <= 1:
		if _step_index == 0:
			msg = "Waiting for F3 Rate > 0 Hz — MotionTracker UDP → 127.0.0.1:47777"
		elif msg.is_empty():
			msg = "Rate>0 required — hold neutral or press C to calibrate when packets flow."
	if not msg.is_empty():
		_feedback_label.text = msg
	_ensure_avatar_safe_pose()


func _on_pose(packet) -> void:
	if _finished:
		return
	var t := Time.get_ticks_msec() / 1000.0
	_evaluator.register_packet(t)
	var positions := StatureRes.enrich_landmarks(_positions_from_packet(packet))
	var kind: int = _steps[_step_index]["kind"]
	if kind == EvaluatorRes.StepKind.STAND_NEUTRAL:
		_try_calibrate_while_neutral(positions)
	if _evaluator.step_satisfied(kind, positions, t, _last_delta):
		_mark_pass()


func _try_calibrate_while_neutral(positions: Dictionary) -> void:
	if _neutral_calibrated or _calibration == null:
		return
	const StatureRes = preload("res://scripts/pose/pose_stature.gd")
	var q := StatureRes.quality_report(positions)
	if not q["upper_body_ok"] or not StatureRes.is_neutral_upper_body(positions, true):
		return
	if PoseBus.last_packet != null:
		_calibration.capture_now(PoseBus.last_packet)
		_neutral_calibrated = true
		if _rig_driver != null:
			_rig_driver.calibrate_from_last()
		_feedback_label.text = "Calibrated — hold neutral…"


func _mark_pass() -> void:
	_passed[_step_index] = true
	_feedback = "Nice — step complete!"
	_feedback_label.text = _feedback
	await get_tree().create_timer(0.85).timeout
	if _step_index + 1 >= _steps.size():
		_show_summary()
		return
	_begin_step(_step_index + 1)


func _begin_step(index: int) -> void:
	_step_index = index
	_evaluator.reset_step()
	_neutral_calibrated = false
	_prompt.text = _steps[index]["prompt"]
	_progress.text = "Step %d of %d" % [index + 1, _steps.size()]
	_feedback = "Follow the prompt…"
	_feedback_label.text = _feedback


func _show_summary() -> void:
	_finished = true
	var count := 0
	for ok in _passed:
		if ok:
			count += 1
	_summary_text.text = "Training complete\n%d / %d steps passed" % [count, _steps.size()]
	_summary.visible = true
	_prompt.text = "Done!"


func _positions_from_packet(packet) -> Dictionary:
	var out: Dictionary = {}
	for jname in packet.joints.keys():
		var j = packet.joints[jname]
		if not j.get("valid", false):
			continue
		var raw := Vector3(float(j["x"]), float(j["y"]), -float(j["z"]))
		if _calibration != null and _calibration.tracking_enabled():
			raw = _calibration.corrected_position(jname, raw)
		out[jname] = raw
	return out


func _on_skip_pressed() -> void:
	if _finished:
		return
	_passed[_step_index] = false
	if _step_index + 1 >= _steps.size():
		_show_summary()
	else:
		_begin_step(_step_index + 1)


func _on_retry_pressed() -> void:
	if _finished:
		get_tree().change_scene_to_file("res://scenes/menus/main_menu.tscn")
		return
	_begin_step(_step_index)


func _on_menu_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/menus/main_menu.tscn")


func _ensure_avatar_safe_pose() -> void:
	var vis := $PlayerFighter/HumanoidVisual
	if vis == null or not vis.has_method("enforce_mirror_idle"):
		return
	var tracking := _calibration != null and _calibration.tracking_enabled()
	var rate_ok := PoseBus.receive_rate_hz() >= _evaluator.min_fresh_rate_hz
	if not tracking or not rate_ok:
		if vis.has_method("hold_safe_mirror_pose"):
			vis.hold_safe_mirror_pose()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_C:
		if _rig_driver != null:
			_rig_driver.calibrate_from_last()
			_neutral_calibrated = true
			_feedback_label.text = "Calibrated (C) — continue drill"