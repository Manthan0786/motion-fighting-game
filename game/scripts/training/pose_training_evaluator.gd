extends RefCounted
class_name PoseTrainingEvaluator

const ClassifierRes = preload("res://scripts/pose/pose_action_classifier.gd")
const MotionHistoryRes = preload("res://scripts/pose/pose_motion_history.gd")
const StatureRes = preload("res://scripts/pose/pose_stature.gd")

enum StepKind {
	TRACKER_READY,
	STAND_NEUTRAL,
	RAISE_ARMS,
	STEP_LEFT,
	PUNCH,
	BLOCK,
}

var neutral_hold_s: float = 1.6
var neutral_max_speed: float = 0.28
var arms_clearance: float = 0.12
var step_left_min_dx: float = -0.14
var window_s: float = 0.2
var min_fresh_rate_hz: float = 8.0

var _classifier := ClassifierRes.new()
var _history := MotionHistoryRes.new()
var _neutral_timer: float = 0.0
var _packet_times: Array[float] = []
var last_quality_message: String = ""


func reset_step() -> void:
	_neutral_timer = 0.0
	_history = MotionHistoryRes.new()
	_classifier = ClassifierRes.new()
	_packet_times.clear()
	last_quality_message = ""


func register_packet(time_s: float) -> void:
	_packet_times.append(time_s)
	while _packet_times.size() > 0 and time_s - _packet_times[0] > 1.0:
		_packet_times.pop_front()


func recent_rate_hz() -> float:
	return float(_packet_times.size())


func step_satisfied(
	kind: StepKind,
	positions: Dictionary,
	time_s: float,
	delta: float,
) -> bool:
	_history.push(positions, time_s)
	var quality := StatureRes.quality_report(positions)
	last_quality_message = quality["message"]
	match kind:
		StepKind.TRACKER_READY:
			return _tracker_ready(positions)
		StepKind.STAND_NEUTRAL:
			return _check_neutral_stand(positions, delta)
		StepKind.RAISE_ARMS:
			if not quality["ok"]:
				return false
			return _check_arms_up(positions)
		StepKind.STEP_LEFT:
			if not quality["ok"]:
				return false
			return _check_step_left(positions)
		StepKind.PUNCH:
			if not quality["ok"]:
				return false
			return _classifier.detect_without_cooldown(positions, time_s) == ClassifierRes.Action.PUNCH
		StepKind.BLOCK:
			if not quality["ok"]:
				return false
			return _classifier.detect_without_cooldown(positions, time_s) == ClassifierRes.Action.BLOCK
		_:
			return false


func _tracker_ready(positions: Dictionary) -> bool:
	if recent_rate_hz() < min_fresh_rate_hz:
		last_quality_message = "Waiting for pose stream (check MotionTracker UDP)"
		return false
	var quality := StatureRes.quality_report(positions)
	last_quality_message = quality["message"]
	return quality["ok"] and positions.size() >= _classifier.min_valid_joints


func _check_neutral_stand(positions: Dictionary, delta: float) -> bool:
	var quality := StatureRes.quality_report(positions)
	if not quality["ok"]:
		last_quality_message = quality["message"]
		_neutral_timer = 0.0
		return false
	if not StatureRes.is_neutral_relaxed(positions):
		last_quality_message = "Arms relaxed at your sides — stand neutral"
		_neutral_timer = 0.0
		return false
	for jname in ["left_wrist", "right_wrist", "left_ankle", "right_ankle", "spine", "root"]:
		if not positions.has(jname):
			continue
		if _history.velocity(jname, window_s).length() > neutral_max_speed:
			_neutral_timer = 0.0
			last_quality_message = "Hold still…"
			return false
	_neutral_timer += delta
	if _neutral_timer < neutral_hold_s:
		last_quality_message = "Hold neutral… %.1fs" % maxf(0.0, neutral_hold_s - _neutral_timer)
		return false
	last_quality_message = ""
	return true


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