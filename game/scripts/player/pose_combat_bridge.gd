extends Node
## Maps classified pose actions to player combat (while rig updates separately).

@export var player_path: NodePath

var _player: FighterBase
const ClassifierRes = preload("res://scripts/pose/pose_action_classifier.gd")
const JointNameNormalize = preload("res://scripts/pose/joint_name_normalize.gd")
var _classifier = ClassifierRes.new()
var _calibration: Node

func _ready() -> void:
	_player = get_node(player_path) as FighterBase
	PoseBus.pose_received.connect(_on_pose)

func set_calibration(node: Node) -> void:
	_calibration = node

func _on_pose(packet) -> void:
	var positions := _positions_from_packet(packet)
	var t := Time.get_ticks_msec() / 1000.0
	var action := _classifier.ingest(positions, t)
	if _player == null or not _player.is_active():
		return
	match action:
		ClassifierRes.Action.PUNCH:
			_player.trigger_attack(_player.get_node("AttackPivot/PunchHitbox"), 0.45)
		ClassifierRes.Action.KICK:
			_player.trigger_attack(_player.get_node("AttackPivot/KickHitbox"), 0.55)
		ClassifierRes.Action.BLOCK:
			_player.blocking = true
		ClassifierRes.Action.CROUCH:
			pass
		_:
			if not Input.is_action_pressed("kb_block"):
				_player.blocking = false

func current_label() -> String:
	return _classifier.last_label

func _positions_from_packet(packet) -> Dictionary:
	var out: Dictionary = {}
	for jname in packet.joints.keys():
		var j = packet.joints[jname]
		if not j.get("valid", false):
			continue
		var raw := Vector3(float(j["x"]), float(j["y"]), -float(j["z"]))
		if _calibration != null and _calibration.has_method("corrected_position"):
			raw = _calibration.corrected_position(jname, raw)
		out[jname] = raw
	return JointNameNormalize.expand_positions(out)