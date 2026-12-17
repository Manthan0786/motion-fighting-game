extends Node3D
## Readable procedural humanoid (skeleton + body meshes). Optional pose rig for motion fight.

@export var enable_pose_rig: bool = false
@export var outfit_color: Color = Color(0.92, 0.92, 0.88)
@export var skin_color: Color = Color(0.85, 0.72, 0.58)
@export var accent_color: Color = Color(0.15, 0.15, 0.2)

var _sk: Skeleton3D


func _ready() -> void:
	_sk = Skeleton3D.new()
	_sk.name = "Skeleton3D"
	add_child(_sk)
	_build_bones(_sk)
	_attach_body_meshes(_sk)
	if enable_pose_rig:
		_wire_pose_rig()


func get_skeleton() -> Skeleton3D:
	return _sk


func _wire_pose_rig() -> void:
	var cal := preload("res://scripts/pose/pose_calibration.gd").new()
	cal.name = "PoseCalibration"
	add_child(cal)
	var driver := preload("res://scripts/player/pose_rig_driver.gd").new()
	driver.name = "PoseRigDriver"
	add_child(driver)
	driver.skeleton_path = NodePath("../Skeleton3D")
	driver.calibration_path = NodePath("../PoseCalibration")


func _build_bones(sk: Skeleton3D) -> void:
	var hips_y := 0.92
	var hips := _add_bone(sk, "hips", -1, Vector3(0, hips_y, 0))
	var spine := _add_bone(sk, "spine", hips, Vector3(0, 0.32, 0))
	var neck := _add_bone(sk, "neck", spine, Vector3(0, 0.14, 0))
	_add_bone(sk, "head", neck, Vector3(0, 0.16, 0))
	var lua := _add_bone(sk, "left_upper_arm", spine, Vector3(-0.26, 0.02, 0))
	_add_bone(sk, "left_forearm", lua, Vector3(-0.26, 0, 0))
	var rua := _add_bone(sk, "right_upper_arm", spine, Vector3(0.26, 0.02, 0))
	_add_bone(sk, "right_forearm", rua, Vector3(0.26, 0, 0))
	var lul := _add_bone(sk, "left_upper_leg", hips, Vector3(-0.11, -0.4, 0))
	_add_bone(sk, "left_lower_leg", lul, Vector3(0, -0.38, 0))
	var rul := _add_bone(sk, "right_upper_leg", hips, Vector3(0.11, -0.4, 0))
	_add_bone(sk, "right_lower_leg", rul, Vector3(0, -0.38, 0))


func _add_bone(sk: Skeleton3D, bone_name: String, parent: int, rest_offset: Vector3) -> int:
	var id := sk.get_bone_count()
	sk.add_bone(bone_name)
	if parent >= 0:
		sk.set_bone_parent(id, parent)
	sk.set_bone_rest(id, Transform3D(Basis.IDENTITY, rest_offset))
	return id


func _attach_body_meshes(sk: Skeleton3D) -> void:
	_attach_on_bone(sk, "hips", _box_mesh(Vector3(0.42, 0.22, 0.26), outfit_color), Vector3(0, -0.02, 0))
	_attach_on_bone(sk, "spine", _box_mesh(Vector3(0.44, 0.38, 0.24), outfit_color), Vector3(0, 0.14, 0))
	_attach_on_bone(sk, "neck", _capsule_mesh(0.065, 0.12, skin_color), Vector3(0, 0.05, 0))
	_attach_on_bone(sk, "head", _sphere_mesh(0.13, skin_color), Vector3(0, 0.12, 0))
	_attach_on_bone(sk, "left_upper_arm", _capsule_mesh(0.07, 0.24, outfit_color), Vector3(-0.12, 0, 0), Vector3(0, 0, deg_to_rad(90)))
	_attach_on_bone(sk, "left_forearm", _capsule_mesh(0.06, 0.22, outfit_color), Vector3(-0.12, 0, 0), Vector3(0, 0, deg_to_rad(90)))
	_attach_on_bone(sk, "left_forearm", _box_mesh(Vector3(0.1, 0.06, 0.12), skin_color), Vector3(-0.26, 0, 0))
	_attach_on_bone(sk, "right_upper_arm", _capsule_mesh(0.07, 0.24, outfit_color), Vector3(0.12, 0, 0), Vector3(0, 0, deg_to_rad(90)))
	_attach_on_bone(sk, "right_forearm", _capsule_mesh(0.06, 0.22, outfit_color), Vector3(0.12, 0, 0), Vector3(0, 0, deg_to_rad(90)))
	_attach_on_bone(sk, "right_forearm", _box_mesh(Vector3(0.1, 0.06, 0.12), skin_color), Vector3(0.26, 0, 0))
	_attach_on_bone(sk, "left_upper_leg", _capsule_mesh(0.09, 0.36, accent_color), Vector3(0, -0.18, 0), Vector3(deg_to_rad(90), 0, 0))
	_attach_on_bone(sk, "left_lower_leg", _capsule_mesh(0.08, 0.34, accent_color), Vector3(0, -0.17, 0), Vector3(deg_to_rad(90), 0, 0))
	_attach_on_bone(sk, "left_lower_leg", _box_mesh(Vector3(0.14, 0.06, 0.22), skin_color), Vector3(0, -0.38, 0.04))
	_attach_on_bone(sk, "right_upper_leg", _capsule_mesh(0.09, 0.36, accent_color), Vector3(0, -0.18, 0), Vector3(deg_to_rad(90), 0, 0))
	_attach_on_bone(sk, "right_lower_leg", _capsule_mesh(0.08, 0.34, accent_color), Vector3(0, -0.17, 0), Vector3(deg_to_rad(90), 0, 0))
	_attach_on_bone(sk, "right_lower_leg", _box_mesh(Vector3(0.14, 0.06, 0.22), skin_color), Vector3(0, -0.38, 0.04))


func _attach_on_bone(
	sk: Skeleton3D,
	bone_name: String,
	mesh_inst: MeshInstance3D,
	local_pos: Vector3 = Vector3.ZERO,
	local_rot: Vector3 = Vector3.ZERO,
) -> void:
	var bone_idx := sk.find_bone(bone_name)
	if bone_idx < 0:
		return
	var att := BoneAttachment3D.new()
	att.name = "Vis_%s_%d" % [bone_name, sk.get_child_count()]
	att.bone_idx = bone_idx
	mesh_inst.position = local_pos
	mesh_inst.rotation = local_rot
	att.add_child(mesh_inst)
	sk.add_child(att)


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.72
	return m


func _box_mesh(size: Vector3, color: Color) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	inst.mesh = box
	inst.material_override = _mat(color)
	return inst


func _capsule_mesh(radius: float, height: float, color: Color) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = radius
	cap.height = height
	inst.mesh = cap
	inst.material_override = _mat(color)
	return inst


func _sphere_mesh(radius: float, color: Color) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = radius
	sph.height = radius * 2.0
	inst.mesh = sph
	inst.material_override = _mat(color)
	return inst