extends Node3D
## Applies sparse pose landmarks to a Skeleton3D (parent-local rotation from rest).

const PosePacketRes = preload("res://scripts/pose/pose_packet.gd")
const PoseBoneMapRes = preload("res://scripts/pose/pose_bone_map.gd")
const StatureRes = preload("res://scripts/pose/pose_stature.gd")
const RigSpaceRes = preload("res://scripts/pose/pose_rig_space.gd")
const MotionHistoryRes = preload("res://scripts/pose/pose_motion_history.gd")
const PoseCalibrationRes = preload("res://scripts/pose/pose_calibration.gd")
const GeometryGuard = preload("res://scripts/pose/pose_geometry_guard.gd")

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
@export var arm_twist_deg: float = 98.0
@export var head_neck_twist_deg: float = 72.0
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
var _neutral_parent_dirs: Dictionary = {}  # bone_name -> unit dir in parent basis at calibrate
var _reference_local: Dictionary = {}
var _history := MotionHistoryRes.new()
var _debug_pose_hold: bool = false
var _probe_stream_override: bool = false

const HEAD_TRACK_BLEND: float = 1.0


func set_probe_stream_override(enabled: bool) -> void:
	_probe_stream_override = enabled


func is_probe_stream_override() -> bool:
	return _probe_stream_override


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
	var bus := _pose_bus()
	if bus != null and bus.has_signal("pose_received"):
		if not bus.pose_received.is_connected(_on_pose):
			bus.pose_received.connect(_on_pose)


func _process(delta: float) -> void:
	if _skeleton == null:
		return
	if _debug_pose_hold:
		_apply_display_blend(delta)
		return
	var bus := _pose_bus()
	var now_ns: int = Time.get_ticks_usec() * 1000
	var alive: bool = (
		bus != null and bool(bus.call("tracker_alive", now_ns, _tracker_timeout_ms()))
	)
	var fresh: bool = _packet_is_fresh(now_ns, bus)
	var stream_ok: bool = _probe_stream_override or (
		bus != null
		and int(bus.get("last_receive_time_ns")) > 0
		and float(bus.call("receive_rate_hz")) >= 3.0
	)
	var target := 1.0 if alive and fresh and stream_ok and _tracking_allowed() else 0.0
	if bus != null and bus.get("last_packet") != null:
		var ts = bus.last_packet.tracking_state
		if int(ts) == int(PosePacketRes.TrackingState.LOST):
			target = 0.0
	if target <= 0.0:
		_track_blend = 0.0
		_snap_to_mirror_idle()
	else:
		_track_blend = move_toward(_track_blend, target, tracking_blend_speed * delta)
		_apply_display_blend(delta)


func _packet_is_fresh(now_ns: int, bus: Node = null) -> bool:
	if bus == null:
		bus = _pose_bus()
	if bus == null or int(bus.get("last_receive_time_ns")) <= 0:
		return false
	var gap_ms := (now_ns - int(bus.last_receive_time_ns)) / 1_000_000.0
	return gap_ms <= fresh_packet_ms


func _on_pose(packet) -> void:
	if auto_calibrate_on_stream and _calibration != null and not _calibration.calibrated:
		_calibration.ingest_packet(packet)
	if _skeleton == null:
		return
	var t_s := Time.get_ticks_msec() / 1000.0
	var bus := _pose_bus()
	var rate_hz: float = bus.call("receive_rate_hz") if bus != null else 0.0
	if not _probe_stream_override and (not _tracking_allowed() or rate_hz < 3.0):
		_clear_tracking_reference()
		_snap_to_mirror_idle()
		return
	if _probe_stream_override and not _tracking_allowed():
		return
	var positions := StatureRes.enrich_landmarks(_landmark_positions(packet))
	if positions.is_empty():
		_snap_to_mirror_idle()
		return
	_history.push(positions, t_s)
	positions = _anchor_root(positions)
	var char_basis: Basis = RigSpaceRes.character_basis(positions)
	var profile := StatureRes.tracking_profile(positions)
	var mode: String = profile.get("mode", "none")
	_upper_only = mode == "upper_body"
	var geometry_ok: bool = GeometryGuard.tracking_geometry_ok(positions, _upper_only)
	var can_track: bool = (
		(mode == "full" or mode == "upper_body") and _track_blend > 0.05 and geometry_ok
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
		_solve_tracking_pose(positions, _track_blend, _upper_only, char_basis)
	elif mode == "upper_body" and _track_blend > 0.05:
		_lock_lower_body()
	else:
		_blend_toward_idle(1.0, _upper_only)


func _solve_tracking_pose(
	positions: Dictionary,
	blend: float,
	upper_only: bool,
	char_basis: Basis,
) -> void:
	if _neutral_landmarks.is_empty() or _reference_local.is_empty():
		_snap_to_mirror_idle()
		return
	var t: float = clampf(blend, 0.0, 1.0)
	var basis_q: float = RigSpaceRes.basis_quality(char_basis)
	for bone_name in RigSpaceRes.SOLVE_ORDER:
		if not _bone_ids.has(bone_name):
			continue
		if upper_only and bone_name in LOWER_BODY_BONES:
			_current_local[bone_name] = _idle_local[bone_name]
			_skeleton.set_bone_pose_rotation(_bone_ids[bone_name], _current_local[bone_name])
			continue
		var bone_id: int = _bone_ids[bone_name]
		var parent_basis := RigSpaceRes.parent_global_basis(_skeleton, bone_id, char_basis)
		var dir_global: Vector3 = _segment_dir_global(bone_name, positions)
		if dir_global.length_squared() < 0.0001:
			continue
		var target_parent: Vector3 = RigSpaceRes.direction_in_parent_space(dir_global, parent_basis)
		if target_parent.length_squared() < 0.0001:
			continue
		var rest_axis: Vector3 = RigSpaceRes.rest_axis_parent_local(_skeleton, bone_id)
		if rest_axis.length_squared() < 0.0001:
			rest_axis = target_parent
		var q_ref: Quaternion = _reference_local.get(bone_name, _idle_local[bone_name])
		var max_angle: float = _max_twist_rad(upper_only, bone_name)
		var q_aim := _clamped_from_to(rest_axis, target_parent, max_angle)
		var bone_t: float = t
		if bone_name == "head" or bone_name == "neck":
			bone_t *= HEAD_TRACK_BLEND
		var q_track: Quaternion = _idle_local[bone_name] * q_aim
		var q_target: Quaternion = q_ref.slerp(q_track, bone_t)
		if t >= 0.98:
			_current_local[bone_name] = q_target
		else:
			_current_local[bone_name] = _current_local[bone_name].slerp(
				q_target, clampf(t * 0.65, 0.35, 1.0)
			)
		_skeleton.set_bone_pose_rotation(bone_id, _current_local[bone_name])
		_skeleton.force_update_bone_child_transform(bone_id)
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
	_debug_pose_hold = false
	_track_blend = 0.0
	_snap_to_mirror_idle()


func calibrate_from_last() -> bool:
	var bus := _pose_bus()
	if _calibration == null or bus == null or bus.get("last_packet") == null:
		return false
	var backup_tracking: bool = _calibration.tracking_enabled()
	var backup_neutral: Dictionary = _calibration.neutral.duplicate(true)
	var backup_landmarks: Dictionary = _neutral_landmarks.duplicate(true)
	var backup_dirs: Dictionary = _neutral_parent_dirs.duplicate(true)
	if not _calibration.capture_now(bus.last_packet):
		return false
	var positions := StatureRes.enrich_landmarks(_landmark_positions(bus.last_packet))
	positions = _anchor_root(positions)
	if not _rebuild_reference_pose(positions):
		if backup_tracking:
			_calibration.neutral = backup_neutral
			_calibration.calibrated = true
			_calibration.explicit_neutral_captured = true
			_neutral_landmarks = backup_landmarks
			_neutral_parent_dirs = backup_dirs
			_calibration.set_mirror_tracking_flag(true)
		else:
			_calibration.reset()
		return false
	for bone_name in _bone_ids.keys():
		_current_local[bone_name] = _idle_local[bone_name]
		_last_good_local[bone_name] = _idle_local[bone_name]
	_snap_to_mirror_idle()
	return true


## Test / debug: capture neutral reference from enriched world landmarks (meters, unanchored).
func debug_calibrate_landmarks(positions: Dictionary) -> bool:
	if _skeleton == null:
		_bind_skeleton()
	if _skeleton == null:
		return false
	if _bone_ids.is_empty():
		for bone_name in PoseBoneMapRes.DIRECTION_BONES.keys():
			var id := _skeleton.find_bone(bone_name)
			if id >= 0:
				_bone_ids[bone_name] = id
				_idle_local[bone_name] = _skeleton.get_bone_pose_rotation(id)
	positions = StatureRes.enrich_landmarks(positions.duplicate(true))
	var anchored := _anchor_root(positions)
	if not GeometryGuard.tracking_geometry_ok(
		anchored, StatureRes.tracking_profile(anchored).get("mode") == "upper_body"
	):
		return false
	if not _rebuild_reference_pose(anchored):
		return false
	_debug_pose_hold = true
	return true


func debug_apply_landmarks(
	positions: Dictionary,
	blend: float = 1.0,
	force_full_body: bool = false,
) -> void:
	if _skeleton == null or _neutral_landmarks.is_empty():
		return
	_debug_pose_hold = true
	var enriched := StatureRes.enrich_landmarks(positions.duplicate(true))
	var anchored := _anchor_root(enriched)
	var char_basis: Basis = RigSpaceRes.character_basis(anchored)
	var profile := StatureRes.tracking_profile(anchored)
	var upper_only: bool = profile.get("mode") == "upper_body"
	if force_full_body:
		upper_only = false
	_solve_tracking_pose(anchored, blend, upper_only, char_basis)
	for bone_name in _bone_ids.keys():
		var bone_id: int = _bone_ids[bone_name]
		_skeleton.set_bone_pose_rotation(bone_id, _current_local[bone_name])
		_skeleton.force_update_bone_child_transform(bone_id)


func _landmark_positions(packet) -> Dictionary:
	var out: Dictionary = {}
	for jname in packet.joints.keys():
		var j = packet.joints[jname]
		if not j.get("valid", false):
			continue
		var raw := Vector3(float(j["x"]), float(j["y"]), -float(j["z"]))
		if _calibration != null:
			raw = _calibration.resolve_landmark(jname, raw)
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


func _max_twist_rad(upper_only: bool, bone_name: String = "") -> float:
	if bone_name.contains("upper_arm") or bone_name.contains("forearm"):
		return deg_to_rad(arm_twist_deg)
	if bone_name == "head" or bone_name == "neck":
		return deg_to_rad(head_neck_twist_deg)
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


func _rebuild_reference_pose(positions: Dictionary) -> bool:
	if not GeometryGuard.tracking_geometry_ok(positions, StatureRes.tracking_profile(positions).get("mode") == "upper_body"):
		return false
	_neutral_landmarks = positions.duplicate(true)
	_neutral_parent_dirs.clear()
	var char_basis: Basis = RigSpaceRes.character_basis(positions)
	for bone_name in _bone_ids.keys():
		var bone_id: int = _bone_ids[bone_name]
		_skeleton.set_bone_pose_rotation(bone_id, _idle_local[bone_name])
		_skeleton.force_update_bone_child_transform(bone_id)
	var upper_only: bool = (
		StatureRes.tracking_profile(positions).get("mode") == "upper_body"
	)
	_align_reference_to_neutral_landmarks(positions, upper_only, char_basis)
	return true


## At calibrate: reference must match landmark neutral, not procedural rest (horizontal arms).
func _align_reference_to_neutral_landmarks(
	positions: Dictionary,
	upper_only: bool,
	char_basis: Basis,
) -> void:
	_reference_local.clear()
	for bone_name in RigSpaceRes.SOLVE_ORDER:
		if not _bone_ids.has(bone_name):
			continue
		if upper_only and bone_name in LOWER_BODY_BONES:
			_reference_local[bone_name] = _idle_local[bone_name]
			_current_local[bone_name] = _idle_local[bone_name]
			continue
		var max_angle: float = _max_twist_rad(upper_only, bone_name)
		var bone_id: int = _bone_ids[bone_name]
		var seg := _segment_dir_global(bone_name, positions)
		if seg.length_squared() < 0.0001:
			continue
		var parent_basis := RigSpaceRes.parent_global_basis(_skeleton, bone_id, char_basis)
		var target_parent: Vector3 = RigSpaceRes.direction_in_parent_space(seg, parent_basis)
		if target_parent.length_squared() < 0.0001:
			continue
		_neutral_parent_dirs[bone_name] = target_parent
		var rest_axis: Vector3 = RigSpaceRes.rest_axis_parent_local(_skeleton, bone_id)
		if rest_axis.length_squared() < 0.0001:
			rest_axis = target_parent
		var q_align := _clamped_from_to(rest_axis, target_parent, max_angle)
		var q_ref: Quaternion = _idle_local[bone_name] * q_align
		_reference_local[bone_name] = q_ref
		_current_local[bone_name] = q_ref
		_last_good_local[bone_name] = q_ref
		_skeleton.set_bone_pose_rotation(bone_id, q_ref)
		_skeleton.force_update_bone_child_transform(bone_id)


func _clear_tracking_reference() -> void:
	_neutral_landmarks.clear()
	_neutral_parent_dirs.clear()
	_reference_local.clear()


func is_debug_pose_hold() -> bool:
	return _debug_pose_hold


func _pose_bus() -> Node:
	var st := Engine.get_main_loop()
	if st == null:
		return null
	return st.root.get_node_or_null("PoseBus")


func _tracker_timeout_ms() -> int:
	var st := Engine.get_main_loop()
	if st == null:
		return 2500
	var cfg: Node = st.root.get_node_or_null("GameConfig")
	if cfg != null:
		return int(cfg.get("tracker_timeout_ms"))
	return 2500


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