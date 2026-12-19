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

var neutral_hold_s: float = 1.4
var neutral_max_speed: float = 0.35
var arms_clearance: float = 0.12
var step_left_min_dx: float = -0.14
var window_s: float = 0.2
var min_fresh_rate_hz: float = 8.0
## When >= 0, used instead of live PoseBus (headless tests).
var bus_rate_override_hz: float = -1.0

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
	var profile := StatureRes.quality_report(positions)
	last_quality_message = profile["message"]
	match kind:
		StepKind.TRACKER_READY:
			return _tracker_ready(positions, profile)
		StepKind.STAND_NEUTRAL:
			return _check_neutral_upper(positions, delta, profile)
		StepKind.RAISE_ARMS:
			if not profile["upper_body_ok"]:
				return false
			return _check_arms_up(positions)
		StepKind.STEP_LEFT:
			if not profile["upper_body_ok"]:
				return false
			return _check_step_left(positions, profile)
		StepKind.PUNCH:
			if not profile["upper_body_ok"]:
				return false
			return _detect_punch_training(positions, time_s, profile)
		StepKind.BLOCK:
			if not profile["upper_body_ok"]:
				return false
			return _detect_block_training(positions, time_s, profile)
		_:
			return false


func _tracker_ready(positions: Dictionary, profile: Dictionary) -> bool:
	var bus_rate: float = _effective_bus_rate()
	if bus_rate < min_fresh_rate_hz and recent_rate_hz() < min_fresh_rate_hz:
		last_quality_message = (
			"No pose rate (F3 Rate=0) — start MotionTracker UDP → 127.0.0.1:47777, then retry"
		)
		return false
	if not profile["upper_body_ok"]:
		last_quality_message = profile["message"]
		return false
	if profile["seated"]:
		last_quality_message = "Seated OK — keep torso and hands in frame"
	else:
		last_quality_message = ""
	return positions.size() >= max(_classifier.min_valid_joints, 6)


func _check_neutral_upper(positions: Dictionary, delta: float, profile: Dictionary) -> bool:
	if not profile["upper_body_ok"]:
		last_quality_message = profile["message"]
		_neutral_timer = 0.0
		return false
	if not StatureRes.is_neutral_upper_body(positions, true):
		last_quality_message = "Relax arms — neutral upper body (seated OK)"
		_neutral_timer = 0.0
		return false
	for jname in ["left_wrist", "right_wrist", "left_shoulder", "right_shoulder", "spine"]:
		if not positions.has(jname):
			continue
		if _history.velocity(jname, window_s).length() > neutral_max_speed:
			_neutral_timer = 0.0
			last_quality_message = "Hold still…"
			return false
	_neutral_timer += delta
	if _neutral_timer < neutral_hold_s:
		var hint := " (seated OK)" if profile["seated"] else ""
		last_quality_message = "Hold neutral… %.1fs%s" % [maxf(0.0, neutral_hold_s - _neutral_timer), hint]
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


func _check_step_left(positions: Dictionary, profile: Dictionary) -> bool:
	var seated: bool = profile.get("seated", false)
	var joints: Array[String] = []
	if positions.has("center_shoulder"):
		joints.append("center_shoulder")
	if positions.has("spine"):
		joints.append("spine")
	if positions.has("left_shoulder"):
		joints.append("left_shoulder")
	for joint in joints:
		var vel := _history.velocity(joint, window_s)
		var thresh := step_left_min_dx * (0.55 if seated else 1.0)
		if vel.x <= thresh:
			return true
	return false


func _detect_punch_training(positions: Dictionary, time_s: float, profile: Dictionary) -> bool:
	var prev_min: int = _classifier.min_valid_joints
	_classifier.min_valid_joints = 5 if profile.get("seated", false) else 8
	if profile.get("seated", false):
		_classifier.punch_forward_velocity = -0.75
	var hit := _classifier.detect_without_cooldown(positions, time_s) == ClassifierRes.Action.PUNCH
	_classifier.min_valid_joints = prev_min
	_classifier.punch_forward_velocity = -1.2
	return hit


func _detect_block_training(positions: Dictionary, time_s: float, profile: Dictionary) -> bool:
	var prev_min: int = _classifier.min_valid_joints
	_classifier.min_valid_joints = 5 if profile.get("seated", false) else 8
	var hit := _classifier.detect_without_cooldown(positions, time_s) == ClassifierRes.Action.BLOCK
	_classifier.min_valid_joints = prev_min
	return hit


func _ref_y(positions: Dictionary, keys: Array, fallback: float) -> float:
	for k in keys:
		if positions.has(k):
			return positions[k].y
	return fallback


func _effective_bus_rate() -> float:
	if bus_rate_override_hz >= 0.0:
		return bus_rate_override_hz
	var st: SceneTree = Engine.get_main_loop() as SceneTree
	if st == null:
		return 0.0
	var bus: Node = st.root.get_node_or_null("PoseBus")
	if bus != null and bus.has_method("receive_rate_hz"):
		return float(bus.call("receive_rate_hz"))
	return 0.0