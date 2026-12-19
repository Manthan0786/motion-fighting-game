extends Node3D
## CesiumMan mesh + internal PoseBoneMap skeleton; optional live pose rig.

const MODEL_PATH: String = "res://assets/characters/cesium_man.glb"
const SKIN_TEX_PATH: String = "res://assets/characters/cesium_man_0.jpg"
const RetargetRes = preload("res://scripts/characters/humanoid_bone_retarget.gd")
const PoseCalibrationRes = preload("res://scripts/pose/pose_calibration.gd")
const PoseSkelBuild = preload("res://tests/pose_test_skeleton.gd")

@export var enable_pose_rig: bool = false
@export var show_landmark_debug: bool = true
@export var outfit_color: Color = Color(0.95, 0.95, 0.92)
@export var skin_color: Color = Color(0.92, 0.78, 0.62)
@export var accent_color: Color = Color(0.12, 0.22, 0.55)
@export var model_scale: float = 1.04

var _pose_sk: Skeleton3D
var _mesh_sk: Skeleton3D
var _model_root: Node3D
var _calibration: PoseCalibrationRes
var _display_blend: float = 0.0

const STREAM_MIN_HZ: float = 3.0
const STREAM_FRESH_MS: float = 220.0


func _ready() -> void:
	_build_pose_skeleton()
	_load_display_model()
	_tint_display_meshes()
	if enable_pose_rig:
		_pose_sk.reset_bone_poses()
		_wire_pose_rig()
		if show_landmark_debug:
			_wire_landmark_debug()
	else:
		_apply_fight_idle(_pose_sk)
	RetargetRes.apply_mesh_idle(_mesh_sk)
	if enable_pose_rig:
		RetargetRes.apply_pose_to_display(_pose_sk, _mesh_sk, 0.0)
	else:
		RetargetRes.apply_pose_to_display(_pose_sk, _mesh_sk, 0.0)


func _process(delta: float) -> void:
	if _pose_sk == null or _mesh_sk == null:
		return
	var driver = get_pose_rig_driver()
	if driver != null and driver.has_method("is_debug_pose_hold") and driver.is_debug_pose_hold():
		_display_blend = 1.0
		RetargetRes.apply_pose_to_display(_pose_sk, _mesh_sk, 1.0)
		return
	var target := 1.0
	if enable_pose_rig:
		var now_ns: int = Time.get_ticks_usec() * 1000
		var bus := _pose_bus()
		var timeout_ms: int = _tracker_timeout_ms()
		var alive: bool = bus != null and bool(bus.call("tracker_alive", now_ns, timeout_ms))
		var gap_ms := 9999.0
		if bus != null and int(bus.get("last_receive_time_ns")) > 0:
			gap_ms = (now_ns - int(bus.last_receive_time_ns)) / 1_000_000.0
		var rate_hz: float = float(bus.call("receive_rate_hz")) if bus != null else 0.0
		var stream_ok: bool = rate_hz >= STREAM_MIN_HZ and gap_ms <= STREAM_FRESH_MS
		var tracking_live: bool = _calibration != null and _calibration.tracking_enabled()
		target = 1.0 if alive and stream_ok and tracking_live else 0.0
		if target <= 0.0:
			_hold_mirror_idle_pose()
			_display_blend = 0.0
	_display_blend = move_toward(_display_blend, target, 6.0 * delta)
	RetargetRes.apply_pose_to_display(_pose_sk, _mesh_sk, _display_blend)


func get_pose_skeleton() -> Skeleton3D:
	return _pose_sk


func enforce_mirror_idle(reset_calibration: bool = true) -> void:
	if not enable_pose_rig or _pose_sk == null or _mesh_sk == null:
		return
	if reset_calibration and _calibration != null:
		_calibration.reset()
	_hold_mirror_idle_pose()
	_display_blend = 0.0
	RetargetRes.apply_pose_to_display(_pose_sk, _mesh_sk, 0.0)


func hold_safe_mirror_pose() -> void:
	_hold_mirror_idle_pose()
	_display_blend = 0.0
	RetargetRes.apply_pose_to_display(_pose_sk, _mesh_sk, 0.0)


func _hold_mirror_idle_pose() -> void:
	if _pose_sk == null or _mesh_sk == null:
		return
	var driver := get_node_or_null("PoseRigDriver")
	if driver != null and driver.has_method("snap_mirror_idle"):
		driver.snap_mirror_idle()
	if enable_pose_rig:
		_pose_sk.reset_bone_poses()
	else:
		_apply_relaxed_mirror_idle(_pose_sk)
	RetargetRes.apply_mesh_idle(_mesh_sk)


func _wire_pose_rig() -> void:
	var cal := PoseCalibrationRes.new()
	cal.name = "PoseCalibration"
	add_child(cal)
	_calibration = cal
	_display_blend = 0.0
	var driver := preload("res://scripts/player/pose_rig_driver.gd").new()
	driver.name = "PoseRigDriver"
	add_child(driver)
	driver.skeleton_path = NodePath("../PoseSkeleton")
	driver.calibration_path = NodePath("../PoseCalibration")
	driver.stable_freeze_enabled = false


func _wire_landmark_debug() -> void:
	var dbg := preload("res://scripts/diagnostics/pose_landmark_debug_draw.gd").new()
	dbg.name = "LandmarkDebug"
	dbg.side_offset = Vector3(-0.55, 0, 0)
	add_child(dbg)


func _build_pose_skeleton() -> void:
	_pose_sk = PoseSkelBuild.build(self)
	if enable_pose_rig:
		_pose_sk.position = Vector3(0.55, 0, 0)


func get_calibration() -> PoseCalibrationRes:
	return _calibration


func get_display_skeleton() -> Skeleton3D:
	return _mesh_sk


func get_pose_rig_driver():
	return get_node_or_null("PoseRigDriver")


func set_debug_visibility(pose_only: bool, mesh_only: bool) -> void:
	if _pose_sk != null:
		_pose_sk.visible = not mesh_only
	if _model_root != null:
		_model_root.visible = not pose_only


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


func _load_display_model() -> void:
	var packed: PackedScene = load(MODEL_PATH)
	if packed == null:
		push_error("FighterHumanoidVisual: missing %s" % MODEL_PATH)
		return
	_model_root = packed.instantiate() as Node3D
	_model_root.name = "DisplayModel"
	_model_root.scale = Vector3(model_scale, model_scale, model_scale)
	_model_root.position = Vector3(0.55, -0.04, 0) if enable_pose_rig else Vector3(0, -0.04, 0)
	add_child(_model_root)
	_mesh_sk = _find_skeleton(_model_root)


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var sk := _find_skeleton(child)
		if sk != null:
			return sk
	return null


func _tint_display_meshes() -> void:
	if _model_root == null:
		return
	var tex: Texture2D = load(SKIN_TEX_PATH)
	var skin := _skin_mat(tex)
	var gi := _gi_mat(tex)
	var shorts := _shorts_mat()
	for mesh_inst in _model_root.find_children("*", "MeshInstance3D", true, false):
		var mi := mesh_inst as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			mi.set_surface_override_material(s, skin if s == 0 else gi)
		if mi.mesh.get_surface_count() > 1:
			mi.set_surface_override_material(1, shorts)


func _skin_mat(tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = skin_color
	if tex != null:
		m.albedo_texture = tex
	m.metallic = 0.02
	m.roughness = 0.52
	m.rim_enabled = true
	m.rim = 0.25
	m.rim_tint = 0.35
	return m


func _gi_mat(tex: Texture2D) -> StandardMaterial3D:
	var m := _skin_mat(tex)
	m.albedo_color = outfit_color
	m.roughness = 0.72
	return m


func _shorts_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = accent_color
	m.metallic = 0.05
	m.roughness = 0.65
	return m


func _apply_relaxed_mirror_idle(sk: Skeleton3D) -> void:
	_set_bone_euler(sk, "left_upper_arm", Vector3(deg_to_rad(10), 0, deg_to_rad(-8)))
	_set_bone_euler(sk, "right_upper_arm", Vector3(deg_to_rad(10), 0, deg_to_rad(8)))
	_set_bone_euler(sk, "left_forearm", Vector3(deg_to_rad(-12), 0, 0))
	_set_bone_euler(sk, "right_forearm", Vector3(deg_to_rad(-12), 0, 0))
	_set_bone_euler(sk, "spine", Vector3(deg_to_rad(2), 0, 0))
	_set_bone_euler(sk, "neck", Vector3(deg_to_rad(4), 0, 0))
	_set_bone_euler(sk, "head", Vector3.ZERO)
	_set_bone_euler(sk, "left_upper_leg", Vector3(deg_to_rad(78), 0, deg_to_rad(-4)))
	_set_bone_euler(sk, "right_upper_leg", Vector3(deg_to_rad(78), 0, deg_to_rad(4)))
	_set_bone_euler(sk, "left_lower_leg", Vector3(deg_to_rad(-8), 0, 0))
	_set_bone_euler(sk, "right_lower_leg", Vector3(deg_to_rad(-8), 0, 0))


func _apply_fight_idle(sk: Skeleton3D) -> void:
	_set_bone_euler(sk, "left_upper_arm", Vector3(deg_to_rad(-12), 0, deg_to_rad(-38)))
	_set_bone_euler(sk, "right_upper_arm", Vector3(deg_to_rad(-12), 0, deg_to_rad(38)))
	_set_bone_euler(sk, "left_forearm", Vector3(deg_to_rad(-42), 0, 0))
	_set_bone_euler(sk, "right_forearm", Vector3(deg_to_rad(-42), 0, 0))
	_set_bone_euler(sk, "spine", Vector3(deg_to_rad(4), 0, 0))
	_set_bone_euler(sk, "left_upper_leg", Vector3(0, 0, deg_to_rad(-6)))
	_set_bone_euler(sk, "right_upper_leg", Vector3(0, 0, deg_to_rad(6)))
	_set_bone_euler(sk, "neck", Vector3(deg_to_rad(-6), 0, 0))


func _set_bone_euler(sk: Skeleton3D, bone_name: String, euler: Vector3) -> void:
	var id := sk.find_bone(bone_name)
	if id < 0:
		return
	var base := sk.get_bone_rest(id).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(id, base * Quaternion.from_euler(euler))


func _add_bone(sk: Skeleton3D, bone_name: String, parent: int, rest_offset: Vector3) -> int:
	var id := sk.get_bone_count()
	sk.add_bone(bone_name)
	if parent >= 0:
		sk.set_bone_parent(id, parent)
	sk.set_bone_rest(id, Transform3D(Basis.IDENTITY, rest_offset))
	return id