extends RefCounted
class_name PoseActionClassifier

const PoseMotionHistoryRes = preload("res://scripts/pose/pose_motion_history.gd")

enum Action { NONE, PUNCH, KICK, BLOCK, CROUCH }

var window_s: float = 0.2
var punch_forward_velocity: float = -1.2
var punch_extension_min: float = 0.35
var kick_lift_min: float = 0.25
var block_shoulder_dist_max: float = 0.35
var crouch_drop_min: float = -0.12
var min_valid_joints: int = 8
var action_cooldown_s: float = 0.45

var last_action: Action = Action.NONE
var last_label: String = ""
var _cooldown_until: float = 0.0
var _history = PoseMotionHistoryRes.new()

func ingest(positions: Dictionary, time_s: float) -> Action:
	var action := detect_without_cooldown(positions, time_s)
	last_action = Action.NONE
	last_label = ""
	if action == Action.NONE:
		return Action.NONE
	if time_s < _cooldown_until:
		return Action.NONE
	last_action = action
	last_label = _label_for(action)
	_cooldown_until = time_s + action_cooldown_s
	return last_action


func detect_without_cooldown(positions: Dictionary, time_s: float) -> Action:
	_history.push(positions, time_s)
	if _count_valid(positions) < min_valid_joints:
		return Action.NONE
	if _detect_block(positions):
		return Action.BLOCK
	if _detect_crouch(positions):
		return Action.CROUCH
	if _detect_kick(positions):
		return Action.KICK
	if _detect_punch(positions):
		return Action.PUNCH
	return Action.NONE


func _label_for(action: Action) -> String:
	match action:
		Action.PUNCH:
			return "punch"
		Action.KICK:
			return "kick"
		Action.BLOCK:
			return "block"
		Action.CROUCH:
			return "crouch"
		_:
			return ""

func _count_valid(positions: Dictionary) -> int:
	return positions.size()

func _detect_punch(positions: Dictionary) -> bool:
	for side in ["left", "right"]:
		var wrist := "%s_wrist" % side
		var shoulder := "%s_shoulder" % side
		if not positions.has(wrist) or not positions.has(shoulder):
			continue
		var vel := _history.velocity(wrist, window_s)
		if vel.z <= punch_forward_velocity:
			if positions[wrist].distance_to(positions[shoulder]) >= punch_extension_min:
				return true
	return false

func _detect_kick(positions: Dictionary) -> bool:
	for side in ["left", "right"]:
		var ankle := "%s_ankle" % side
		var hip := "%s_hip" % side
		if not positions.has(ankle) or not positions.has(hip):
			continue
		var dy := _history.height_delta(ankle, window_s)
		if dy >= kick_lift_min and positions[ankle].y > positions[hip].y:
			return true
	return false

func _detect_block(positions: Dictionary) -> bool:
	if not positions.has("left_wrist") or not positions.has("right_wrist"):
		return false
	if not positions.has("left_shoulder") or not positions.has("right_shoulder"):
		return false
	var lw: Vector3 = positions["left_wrist"]
	var rw: Vector3 = positions["right_wrist"]
	var ls: Vector3 = positions["left_shoulder"]
	var rs: Vector3 = positions["right_shoulder"]
	var le: Vector3 = positions.get("left_elbow", lw)
	var re: Vector3 = positions.get("right_elbow", rw)
	if lw.distance_to(ls) > block_shoulder_dist_max or rw.distance_to(rs) > block_shoulder_dist_max:
		return false
	if positions.has("left_elbow") and lw.y < le.y:
		return false
	if positions.has("right_elbow") and rw.y < re.y:
		return false
	return true

func _detect_crouch(positions: Dictionary) -> bool:
	var joint := "root" if positions.has("root") else "spine"
	if not positions.has(joint):
		return false
	var dy: float = _history.height_delta(joint, window_s)
	return dy <= crouch_drop_min