extends Node
## Maps classified pose actions to player combat (while rig updates separately).

@export var player_path: NodePath
@export var calibration_path: NodePath

var _player: Node
const ClassifierRes = preload("res://scripts/pose/pose_action_classifier.gd")
var _classifier = ClassifierRes.new()
var _calibration: Node

func _ready() -> void:
	_player = get_node_or_null(player_path)
	if calibration_path != NodePath(""):
		_calibration = get_node_or_null(calibration_path)
	if _calibration == null:
		_autowire_calibration_from_player()
	var bus := _pose_bus()
	if bus != null and bus.has_signal("pose_received"):
		bus.pose_received.connect(_on_pose)


func _autowire_calibration_from_player() -> void:
	if _player == null:
		return
	var visual := _player.get_node_or_null("HumanoidVisual")
	if visual != null and visual.has_method("get_calibration"):
		var cal = visual.call("get_calibration")
		if cal != null:
			_calibration = cal
			return
	_calibration = _player.get_node_or_null("HumanoidVisual/PoseCalibration")

func set_calibration(node: Node) -> void:
	_calibration = node

func _on_pose(packet) -> void:
	var positions := _positions_from_packet(packet)
	var t := Time.get_ticks_msec() / 1000.0
	var action := _classifier.ingest(positions, t)
	if _player == null or not _player_has_method("is_active") or not _player.call("is_active"):
		return
	match action:
		ClassifierRes.Action.PUNCH:
			if _player_has_method("trigger_attack"):
				_player.call("trigger_attack", _player.get_node("AttackPivot/PunchHitbox"), 0.45)
		ClassifierRes.Action.KICK:
			if _player_has_method("trigger_attack"):
				_player.call("trigger_attack", _player.get_node("AttackPivot/KickHitbox"), 0.55)
		ClassifierRes.Action.BLOCK:
			if "blocking" in _player:
				_player.blocking = true
		ClassifierRes.Action.CROUCH:
			pass
		_:
			if not Input.is_action_pressed("kb_block") and "blocking" in _player:
				_player.blocking = false


func _player_has_method(method_name: String) -> bool:
	return _player != null and _player.has_method(method_name)

func current_label() -> String:
	return _classifier.last_label


func _pose_bus() -> Node:
	var st := Engine.get_main_loop()
	if st == null:
		return null
	return st.root.get_node_or_null("PoseBus")

func _positions_from_packet(packet) -> Dictionary:
	var out: Dictionary = {}
	for jname in packet.joints.keys():
		var j = packet.joints[jname]
		if not j.get("valid", false):
			continue
		var raw := Vector3(float(j["x"]), float(j["y"]), -float(j["z"]))
		if _calibration != null and _calibration.has_method("resolve_landmark"):
			raw = _calibration.resolve_landmark(jname, raw)
		out[jname] = raw
	return out