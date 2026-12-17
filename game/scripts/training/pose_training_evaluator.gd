extends RefCounted
class_name PoseTrainingEvaluator

const ClassifierRes = preload("res://scripts/pose/pose_action_classifier.gd")
const MotionHistoryRes = preload("res://scripts/pose/pose_motion_history.gd")

enum StepKind {
	TRACKER_READY,
	STAND_NEUTRAL,
	RAISE_ARMS,
	STEP_LEFT,
	PUNCH,
	BLOCK,
}

var neutral_hold_s: float = 1.4
var neutral_max_speed: float = 0.35
var arms_clearance: float = 0.12
var step_left_min_dx: float = -0.14
var window_s: float = 0.2

var _classifier := ClassifierRes.new()
var _history := MotionHistoryRes.new()
var _neutral_timer: float = 0.0


func reset_step() -> void:
	_neutral_timer = 0.0
	_history = MotionHistoryRes.new()
	_classifier = ClassifierRes.new()


func step_satisfied(
	kind: StepKind,
	positions: Dictionary,
	time_s: float,
	delta: float,
) -> bool:
	_history.push(positions, time_s)
	match kind:
		StepKind.TRACKER_READY:
			return positions.size() >= _classifier.min_valid_joints
		StepKind.STAND_NEUTRAL:
			return _check_neutral(positions, delta)
		StepKind.RAISE_ARMS:
			return _check_arms_up(positions)
		StepKind.STEP_LEFT:
			return _check_step_left(positions)
		StepKind.PUNCH:
			return _classifier.detect_without_cooldown(positions, time_s) == ClassifierRes.Action.PUNCH
		StepKind.BLOCK:
			return _classifier.detect_without_cooldown(positions, time_s) == ClassifierRes.Action.BLOCK
		_:
			return false


func _check_neutral(positions: Dictionary, delta: float) -> bool:
	if positions.size() < _classifier.min_valid_joints:
		_neutral_timer = 0.0
		return false
	for jname in ["left_wrist", "right_wrist", "left_ankle", "right_ankle", "spine", "root"]:
		if not positions.has(jname):
			continue
		var vel := _history.velocity(jname, window_s)
		if vel.length() > neutral_max_speed:
			_neutral_timer = 0.0
			return false
	_neutral_timer += delta
	return _neutral_timer >= neutral_hold_s


func _check_arms_up(positions: Dictionary) -> bool:
	var head_y: float = _ref_y(positions, ["head", "spine", "root"], 1.55)
	if not positions.has("left_wrist") or not positions.has("right_wrist"):
		return false
	return (
		positions["left_wrist"].y >= head_y + arms_clearance
		and positions["right_wrist"].y >= head_y + arms_clearance
	)


func _check_step_left(positions: Dictionary) -> bool:
	var joint := "root" if positions.has("root") else "spine"
	if not positions.has(joint):
		return false
	var vel := _history.velocity(joint, window_s)
	return vel.x <= step_left_min_dx


func _ref_y(positions: Dictionary, keys: Array, fallback: float) -> float:
	for k in keys:
		if positions.has(k):
			return positions[k].y
	return fallback