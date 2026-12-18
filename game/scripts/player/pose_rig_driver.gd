extends Node3D
## Applies sparse pose landmarks to a Skeleton3D (parent-local rotation from rest).

const PosePacketRes = preload("res://scripts/pose/pose_packet.gd")
const PoseBoneMapRes = preload("res://scripts/pose/pose_bone_map.gd")
const StatureRes = preload("res://scripts/pose/pose_stature.gd")
const RigSpaceRes = preload("res://scripts/pose/pose_rig_space.gd")
const MotionHistoryRes = preload("res://scripts/pose/pose_motion_history.gd")
const PoseCalibrationRes = preload("res://scripts/pose/pose_calibration.gd")

const LOWER_BODY_BONES: PackedStringArray = [
	"left_upper_leg", "left_lower_leg", "right_upper_leg", "right_lower_leg",
]

@export var skeleton_path: NodePath = ^"../Skeleton3D"
@export var calibration_path: NodePath = ^"../PoseCalibration"
@export var auto_calibrate_on_stream: bool = false
@export var rotation_smooth: float = 14.0
@export var tracking_blend_speed: float = 5.0
@export var fresh_packet_ms: float = 220.0
@export var stable_speed_max: float = 0.28
@export var max_bone_twist_deg: float = 58.0
@export var seated_max_twist_deg: float = 42.0
@export var stable_freeze_enabled: bool = false
@export var stable_freeze_after_s: float = 1.2

var _skeleton: Skeleton3D
var _calibration: PoseCalibrationRes
var _bone_ids: Dictionary = {}
var _idle_local: Dictionary = {}
var _last_good_local: Dictionary = {}
var _current_local: Dictionary = {}
var _track_blend: float = 0.0
var _stable_timer: float = 0.0
var _upper_only: bool = false
var _neutral_landmarks: Dictionary = {}
var _reference_local: Dictionary = {}
var _history := MotionHistoryRes.new()


func _ready() -> void:
	call_deferred("_bind_skeleton")


func _bind_skeleton() -> void:
	_skeleton = get_node_or_null(skeleton_path) as Skeleton3D
	_calibration = get_node_or_null(calibration_path) as PoseCalibrationRes
	if _skeleton == null:
		push_error("PoseRigDriver: missing Skeleton3D at %s" % String(skeleton_path))
		return
	for bone_name in PoseBoneMapRes.DIRECTION_BONES.keys():
		var id := _skeleton.find_bone(bone_name)
		if id >= 0:
			_bone_ids[bone_name] = id
			_idle_local[bone_name] = _skeleton.get_bone_pose_rotation(id)
			_current_local[bone_name] = _idle_local[bone_name]
			_last_good_local[bone_name] = _idle_local[bone_name]
	if not PoseBus.pose_received.is_connected(_on_pose):
		PoseBus.pose_received.connect(_on_pose)


func _process(delta: float) -> void:
	if _skeleton == null:
		return
	var now_ns: int = Time.get_ticks_usec() * 1000
	var alive := PoseBus.tracker_alive(now_ns, GameConfig.tracker_timeout_ms)
	var fresh := _packet_is_fresh(now_ns)
	var stream_ok := PoseBus.receive_rate_hz() >= 3.0
	var target := 1.0 if alive and fresh and stream_ok and _tracking_allowed() else 0.0
	if PoseBus.last_packet != null:
		var ts = PoseBus.last_packet.tracking_state
		if int(ts) == int(PosePacketRes.TrackingState.LOST):
			target = 0.0
	if target <= 0.0:
		_track_blend = 0.0
		_snap_to_mirror_idle()
	else:
		_track_blend = move_toward(_track_blend, target, tracking_blend_speed * delta)
		_apply_display_blend(delta)


func _packet_is_fresh(now_ns: int) -> bool:
	if PoseBus.last_receive_time_ns <= 0:
		return false
	var gap_ms := (now_ns - PoseBus.last_receive_time_ns) / 1_000_000.0
	return gap_ms <= fresh_packet_ms


func _on_pose(packet) -> void:
	if auto_calibrate_on_stream and _calibration != null and not _calibration.calibrated:
		_calibration.ingest_packet(packet)
	if _skeleton == null:
		return
	var t_s := Time.get_ticks_msec() / 1000.0
	if not _tracking_allowed() or PoseBus.receive_rate_hz() < 3.0:
		_clear_tracking_reference()
		_snap_to_mirror_idle()
		return
	var positions := StatureRes.enrich_landmarks(_landmark_positions(packet))
	if positions.is_empty():
		_snap_to_mirror_idle()
		return
	_history.push(positions, t_s)
	positions = _anchor_root(positions)
	var profile := StatureRes.tracking_profile(positions)
	var mode: String = profile.get("mode", "none")
	_upper_only = mode == "upper_body"
	var can_track: bool = (
		(mode == "full" or mode == "upper_body") and _track_blend > 0.05
	)
	if can_track and stable_freeze_enabled and mode == "full":
		var stable := _is_stable_full_body(positions)
		if stable:
			_stable_timer += 0.033
		else:
			_stable_timer = 0.0
		if _stable_timer > stable_freeze_after_s:
			can_track = false
	else:
		_stable_timer = 0.0
	if can_track:
		_solve_tracking_pose(positions, _track_blend, _upper_only)
	elif mode == "upper_body" and _track_blend > 0.05:
		_lock_lower_body()
	else:
		_blend_toward_idle(1.0, _upper_only)


func _solve_tracking_pose(positions: Dictionary, blend: float, upper_only: bool) -> void:
	if _neutral_landmarks.is_empty() or _reference_local.is_empty():
		_snap_to_mirror_idle()
		return
	var t: float = clampf(blend, 0.0, 1.0)
	var max_angle: float = _max_twist_rad(upper_only)
	var char_basis: Basis = RigSpaceRes.character_basis(positions)
	for bone_name in RigSpaceRes.SOLVE_ORDER:
		if not _bone_ids.has(bone_name):
			continue
		if upper_only and bone_name in LOWER_BODY_BONES:
			_current_local[bone_name] = _idle_local[bone_name]
			_skeleton.set_bone_pose_rotation(_bone_ids[bone_name], _current_local[bone_name])
			continue
		var dir_global: Vector3 = _segment_dir_global(bone_name, positions)
		if dir_global.length_squared() < 0.0001:
			continue
		var bone_id: int = _bone_ids[bone_name]
		var parent_basis := RigSpaceRes.parent_global_basis(_skeleton, bone_id, char_basis)
		var dir_parent := RigSpaceRes.direction_in_parent_space(dir_global, parent_basis)
		if dir_parent.length_squared() < 0.0001:
			continue
		var neutral_global: Vector3 = _segment_dir_global(bone_name, _neutral_landmarks)
		var neutral_parent: Vector3 = (
			RigSpaceRes.direction_in_parent_space(neutral_global, parent_basis)
			if neutral_global.length_squared() > 0.0001
			else _bone_axis_rest_direction(bone_name)
		)
		if neutral_parent.length_squared() < 0.0001:
			continue
		var q_ref: Quaternion = _reference_local.get(bone_name, _idle_local[bone_name])
		var q_delta := _clamped_from_to(neutral_parent, dir_parent, max_angle)
		var q_track: Quaternion = q_ref * q_delta
		var q_target: Quaternion = q_ref.slerp(q_track, t * 0.72)
		_current_local[bone_name] = _current_local[bone_name].slerp(q_target, 0.42)
		_skeleton.set_bone_pose_rotation(bone_id, _current_local[bone_name])
		if not (upper_only and bone_name in LOWER_BODY_BONES):
			_last_good_local[bone_name] = _current_local[bone_name]
	if upper_only:
		_lock_lower_body()


func _bone_pair_for(bone_name: String, positions: Dictionary) -> Array:
	var pair: Array = PoseBoneMapRes.DIRECTION_BONES[bone_name]
	if bone_name == "neck" and not positions.has("center_shoulder"):
		return ["spine", "head"] if positions.has("head") else []
	if bone_name == "head" and not positions.has("center_shoulder"):
		return []
	return pair


func _bone_axis_rest_direction(bone_name: String) -> Vector3:
	var bone_id: int = _bone_ids.get(bone_name, -1)
	if bone_id >= 0:
		var axis := _skeleton.get_bone_rest(bone_id).origin
		if axis.length_squared() > 0.0001:
			return axis.normalized()
	return PoseBoneMapRes.REST_DIRECTIONS.get(bone_name, Vector3.UP).normalized()


func _lock_lower_body() -> void:
	for bone_name in LOWER_BODY_BONES:
		if _idle_local.has(bone_name):
			_current_local[bone_name] = _idle_local[bone_name]
			if _bone_ids.has(bone_name):
				_skeleton.set_bone_pose_rotation(_bone_ids[bone_name], _current_local[bone_name])


func _tracking_allowed() -> bool:
	return _calibration != null and _calibration.tracking_enabled()


func _snap_to_mirror_idle() -> void:
	for bone_name in _bone_ids.keys():
		var idle_q: Quaternion = _idle_local.get(bone_name, Quaternion.IDENTITY)
		_current_local[bone_name] = idle_q
		_skeleton.set_bone_pose_rotation(_bone_ids[bone_name], idle_q)


func _anchor_root(positions: Dictionary) -> Dictionary:
	if not positions.has("root"):
		return positions
	var origin: Vector3 = positions["root"] as Vector3
	var out: Dictionary = {}
	for key in positions.keys():
		out[key] = (positions[key] as Vector3) - origin
	return out


func _blend_toward_idle(weight: float, keep_upper: bool) -> void:
	var w := clampf(weight, 0.0, 1.0)
	for bone_name in _bone_ids.keys():
		if keep_upper and not bone_name in LOWER_BODY_BONES:
			continue
		var idle_q: Quaternion = _idle_local.get(bone_name, Quaternion.IDENTITY)
		_current_local[bone_name] = _current_local[bone_name].slerp(idle_q, w * 0.35)


func _apply_display_blend(delta: float) -> void:
	var step := clampf(rotation_smooth * delta, 0.0, 1.0)
	for bone_name in _bone_ids.keys():
		var bone_id: int = _bone_ids[bone_name]
		var target: Quaternion = _current_local.get(bone_name, _idle_local.get(bone_name, Quaternion.IDENTITY))
		var current := _skeleton.get_bone_pose_rotation(bone_id)
		_skeleton.set_bone_pose_rotation(bone_id, current.slerp(target, step))


func snap_mirror_idle() -> void:
	_track_blend = 0.0
	_snap_to_mirror_idle()


func calibrate_from_last() -> void:
	if _calibration == null or PoseBus.last_packet == null:
		return
	_calibration.capture_now(PoseBus.last_packet)
	var positions := StatureRes.enrich_landmarks(_landmark_positions(PoseBus.last_packet))
	positions = _anchor_root(positions)
	_rebuild_reference_pose(positions)
	for bone_name in _bone_ids.keys():
		_current_local[bone_name] = _idle_local[bone_name]
		_last_good_local[bone_name] = _idle_local[bone_name]
	_snap_to_mirror_idle()


func _landmark_positions(packet) -> Dictionary:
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


func _is_stable_full_body(positions: Dictionary) -> bool:
	if not StatureRes.is_neutral_upper_body(positions, true):
		return false
	for jname in ["left_wrist", "right_wrist", "left_ankle", "right_ankle", "spine", "root"]:
		if not positions.has(jname):
			continue
		if _history.velocity(jname, 0.2).length() > stable_speed_max:
			return false
	return true


func _max_twist_rad(upper_only: bool) -> float:
	if upper_only:
		return deg_to_rad(minf(max_bone_twist_deg, seated_max_twist_deg))
	return deg_to_rad(max_bone_twist_deg)


func _segment_dir_global(bone_name: String, positions: Dictionary) -> Vector3:
	var pair: Array = _bone_pair_for(bone_name, positions)
	if pair.is_empty():
		return Vector3.ZERO
	var from_j: String = pair[0]
	var to_j: String = pair[1]
	if not positions.has(from_j) or not positions.has(to_j):
		return Vector3.ZERO
	var delta: Vector3 = (positions[to_j] as Vector3) - (positions[from_j] as Vector3)
	if delta.length_squared() < 0.0001:
		return Vector3.ZERO
	return delta.normalized()


func _rebuild_reference_pose(positions: Dictionary) -> void:
	_neutral_landmarks = positions.duplicate(true)
	_reference_local.clear()
	for bone_name in _bone_ids.keys():
		_reference_local[bone_name] = _idle_local[bone_name]


func _clear_tracking_reference() -> void:
	_neutral_landmarks.clear()
	_reference_local.clear()


func _clamped_from_to(rest: Vector3, target: Vector3, max_angle: float) -> Quaternion:
	var from_n := rest.normalized()
	var to_n := target.normalized()
	var angle: float = from_n.angle_to(to_n)
	if angle < 0.0001:
		return Quaternion.IDENTITY
	if angle > max_angle:
		to_n = from_n.slerp(to_n, max_angle / angle).normalized()
		angle = max_angle
	var axis: Vector3 = from_n.cross(to_n)
	if axis.length_squared() < 0.0001:
		return Quaternion.IDENTITY
	return Quaternion(axis.normalized(), angle)