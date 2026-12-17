extends Node3D
## CesiumMan mesh + internal PoseBoneMap skeleton; optional live pose rig.

const MODEL_PATH: String = "res://assets/characters/cesium_man.glb"
const RetargetRes = preload("res://scripts/characters/humanoid_bone_retarget.gd")

@export var enable_pose_rig: bool = false
@export var outfit_color: Color = Color(0.94, 0.94, 0.9)
@export var skin_color: Color = Color(0.78, 0.62, 0.5)
@export var accent_color: Color = Color(0.2, 0.2, 0.24)

var _pose_sk: Skeleton3D
var _mesh_sk: Skeleton3D
var _model_root: Node3D


func _ready() -> void:
	_build_pose_skeleton()
	_load_display_model()
	_tint_display_meshes()
	_apply_fight_idle(_pose_sk)
	RetargetRes.apply_pose_to_display(_pose_sk, _mesh_sk)
	if enable_pose_rig:
		_wire_pose_rig()


func _process(_delta: float) -> void:
	if _pose_sk != null and _mesh_sk != null:
		RetargetRes.apply_pose_to_display(_pose_sk, _mesh_sk)


func get_skeleton() -> Skeleton3D:
	return _pose_sk


func get_pose_skeleton() -> Skeleton3D:
	return _pose_sk


func _wire_pose_rig() -> void:
	var cal := preload("res://scripts/pose/pose_calibration.gd").new()
	cal.name = "PoseCalibration"
	add_child(cal)
	var driver := preload("res://scripts/player/pose_rig_driver.gd").new()
	driver.name = "PoseRigDriver"
	add_child(driver)
	driver.skeleton_path = NodePath("../PoseSkeleton")
	driver.calibration_path = NodePath("../PoseCalibration")


func _build_pose_skeleton() -> void:
	_pose_sk = Skeleton3D.new()
	_pose_sk.name = "PoseSkeleton"
	add_child(_pose_sk)
	var hips_y := 0.92
	var hips := _add_bone(_pose_sk, "hips", -1, Vector3(0, hips_y, 0))
	var spine := _add_bone(_pose_sk, "spine", hips, Vector3(0, 0.32, 0))
	var neck := _add_bone(_pose_sk, "neck", spine, Vector3(0, 0.14, 0))
	_add_bone(_pose_sk, "head", neck, Vector3(0, 0.16, 0))
	var lua := _add_bone(_pose_sk, "left_upper_arm", spine, Vector3(-0.26, 0.02, 0))
	_add_bone(_pose_sk, "left_forearm", lua, Vector3(-0.26, 0, 0))
	var rua := _add_bone(_pose_sk, "right_upper_arm", spine, Vector3(0.26, 0.02, 0))
	_add_bone(_pose_sk, "right_forearm", rua, Vector3(0.26, 0, 0))
	var lul := _add_bone(_pose_sk, "left_upper_leg", hips, Vector3(-0.11, -0.4, 0))
	_add_bone(_pose_sk, "left_lower_leg", lul, Vector3(0, -0.38, 0))
	var rul := _add_bone(_pose_sk, "right_upper_leg", hips, Vector3(0.11, -0.4, 0))
	_add_bone(_pose_sk, "right_lower_leg", rul, Vector3(0, -0.38, 0))


func _load_display_model() -> void:
	var packed: PackedScene = load(MODEL_PATH)
	if packed == null:
		push_error("FighterHumanoidVisual: missing %s" % MODEL_PATH)
		return
	_model_root = packed.instantiate() as Node3D
	_model_root.name = "DisplayModel"
	_model_root.scale = Vector3.ONE
	_model_root.position = Vector3(0, -0.02, 0)
	add_child(_model_root)
	_mesh_sk = _find_skeleton(_model_root)
	if _mesh_sk == null:
		push_error("FighterHumanoidVisual: no Skeleton3D in model")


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
	var body := _mat(outfit_color, 0.12)
	var skin_mat := _mat(skin_color, 0.08)
	var accent_mat := _mat(accent_color, 0.2)
	for mesh_inst in _model_root.find_children("*", "MeshInstance3D", true, false):
		var mi := mesh_inst as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			mi.set_surface_override_material(s, skin_mat if s == 0 else body)
		if mi.mesh.get_surface_count() > 1:
			mi.set_surface_override_material(1, accent_mat)


func _mat(color: Color, metallic: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = 0.62
	return m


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
	var offset := Quaternion.from_euler(euler)
	sk.set_bone_pose_rotation(id, base * offset)


func _add_bone(sk: Skeleton3D, bone_name: String, parent: int, rest_offset: Vector3) -> int:
	var id := sk.get_bone_count()
	sk.add_bone(bone_name)
	if parent >= 0:
		sk.set_bone_parent(id, parent)
	sk.set_bone_rest(id, Transform3D(Basis.IDENTITY, rest_offset))
	return id