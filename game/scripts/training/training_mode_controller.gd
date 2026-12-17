extends Node3D

const EvaluatorRes = preload("res://scripts/training/pose_training_evaluator.gd")

@export var step_duration_s: float = 18.0

var _evaluator := EvaluatorRes.new()
var _calibration: Node
var _rig_driver: Node
var _steps: Array[Dictionary] = []
var _step_index: int = 0
var _time_left: float = 0.0
var _passed: Array[bool] = []
var _finished: bool = false
var _feedback: String = ""
var _last_delta: float = 0.0
var _neutral_calibrated: bool = false

@onready var _prompt: Label = %Prompt
@onready var _timer: Label = %TimerLabel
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
			"prompt": "Connect MotionTracker → 127.0.0.1:47777\nSeated OK — torso and hands in frame",
		},
		{
			"kind": EvaluatorRes.StepKind.STAND_NEUTRAL,
			"prompt": "Neutral upper body\nArms relaxed — hold still to calibrate (seated OK)",
		},
		{
			"kind": EvaluatorRes.StepKind.RAISE_ARMS,
			"prompt": "Raise both arms\nLift hands above your head",
		},
		{
			"kind": EvaluatorRes.StepKind.STEP_LEFT,
			"prompt": "Step left\nShift your body to the left",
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
	_calibration = vis.get_node_or_null("PoseCalibration")
	_rig_driver = vis.get_node_or_null("PoseRigDriver")
	if _rig_driver != null:
		_rig_driver.stable_freeze_enabled = false
	PoseBus.pose_received.connect(_on_pose)


func _process(delta: float) -> void:
	_last_delta = delta
	if _finished:
		return
	_time_left -= delta
	_timer.text = "Time: %.1fs" % maxf(0.0, _time_left)
	if _time_left <= 0.0:
		_feedback = "Time's up — tap Retry or Skip"
		_feedback_label.text = _feedback
	var msg := _evaluator.last_quality_message
	if not msg.is_empty() and not _finished:
		_feedback_label.text = msg


func _on_pose(packet) -> void:
	if _finished:
		return
	var t := Time.get_ticks_msec() / 1000.0
	_evaluator.register_packet(t)
	var positions := _positions_from_packet(packet)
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
	_time_left = step_duration_s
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
	_timer.text = ""


func _positions_from_packet(packet) -> Dictionary:
	var out: Dictionary = {}
	for jname in packet.joints.keys():
		var j = packet.joints[jname]
		if not j.get("valid", false):
			continue
		var raw := Vector3(float(j["x"]), float(j["y"]), -float(j["z"]))
		if _calibration != null and _calibration.calibrated:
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