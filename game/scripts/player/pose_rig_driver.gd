extends Node3D
## Applies sparse pose landmarks to a Skeleton3D with safe fallbacks.

const PosePacketRes = preload("res://scripts/pose/pose_packet.gd")
const PoseBoneMapRes = preload("res://scripts/pose/pose_bone_map.gd")

@export var skeleton_path: NodePath = ^"../Skeleton3D"
@export var calibration_path: NodePath = ^"../../PoseCalibration"
@export var rotation_smooth: float = 12.0
@export var tracking_blend_speed: float = 4.0

var _skeleton: Skeleton3D
var _calibration: Node
var _bone_ids: Dictionary = {}
var _track_blend: float = 0.0
var _idle_applied: bool = false

func _ready() -> void:
	call_deferred("_bind_skeleton")


func _bind_skeleton() -> void:
	_skeleton = get_node_or_null(skeleton_path) as Skeleton3D
	_calibration = get_node_or_null(calibration_path)
	if _skeleton == null:
		push_error("PoseRigDriver: missing Skeleton3D at %s" % String(skeleton_path))
		return
	for bone_name in PoseBoneMapRes.DIRECTION_BONES.keys():
		var id := _skeleton.find_bone(bone_name)
		if id >= 0:
			_bone_ids[bone_name] = id
	if not PoseBus.pose_received.is_connected(_on_pose):
		PoseBus.pose_received.connect(_on_pose)
	_apply_idle_pose()

func _process(delta: float) -> void:
	var now_ns: int = Time.get_ticks_usec() * 1000
	var alive := PoseBus.tracker_alive(now_ns, GameConfig.tracker_timeout_ms)
	var target := 1.0 if alive else 0.0
	if PoseBus.last_packet != null:
		var ts = PoseBus.last_packet.tracking_state
		if int(ts) == int(PosePacketRes.TrackingState.LOST):
			target = 0.0
	_track_blend = move_toward(_track_blend, target, tracking_blend_speed * delta)

func _on_pose(packet) -> void:
	if _calibration != null and not _calibration.calibrated:
		_calibration.ingest_packet(packet)
	_apply_packet(packet, _track_blend)

func calibrate_from_last() -> void:
	if _calibration == null or PoseBus.last_packet == null:
		return
	_calibration.capture_now(PoseBus.last_packet)

func _apply_packet(packet, blend: float) -> void:
	if _skeleton == null:
		return
	var positions := _landmark_positions(packet)
	if positions.is_empty():
		return
	var t: float = clampf(blend, 0.0, 1.0)
	for bone_name in _bone_ids.keys():
		var pair: Array = PoseBoneMapRes.DIRECTION_BONES[bone_name]
		var from_j: String = pair[0]
		var to_j: String = pair[1]
		if not positions.has(from_j) or not positions.has(to_j):
			continue
		var dir: Vector3 = (positions[to_j] - positions[from_j]).normalized()
		if dir.length_squared() < 0.0001:
			continue
		var rest: Vector3 = PoseBoneMapRes.REST_DIRECTIONS.get(bone_name, Vector3.UP)
		var q_track := Quaternion(Basis.from_euler(_direction_to_euler(rest, dir)))
		var bone_id: int = _bone_ids[bone_name]
		var q_rest := _skeleton.get_bone_rest(bone_id).basis.get_rotation_quaternion()
		var q := q_rest.slerp(q_track, t * 0.85)
		_skeleton.set_bone_pose_rotation(bone_id, q)

func _landmark_positions(packet) -> Dictionary:
	var out: Dictionary = {}
	for jname in packet.joints.keys():
		var j = packet.joints[jname]
		if not j.get("valid", false):
			continue
		var raw := Vector3(float(j["x"]), float(j["y"]), -float(j["z"]))
		if _calibration != null:
			raw = _calibration.corrected_position(jname, raw)
		out[jname] = raw
	return out

func _direction_to_euler(_rest: Vector3, target: Vector3) -> Vector3:
	var basis := Basis.looking_at(target, Vector3.UP)
	return basis.get_euler()

func _apply_idle_pose() -> void:
	if _skeleton == null:
		return
	for bone_name in _bone_ids.keys():
		var bone_id: int = _bone_ids[bone_name]
		_skeleton.set_bone_pose_rotation(bone_id, Quaternion.IDENTITY)
	_idle_applied = true