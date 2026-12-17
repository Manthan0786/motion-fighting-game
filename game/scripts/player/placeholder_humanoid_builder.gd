extends CharacterBody3D
## Runtime-built low-poly humanoid skeleton (prototype placeholder).

const BONE_LENGTHS: Dictionary = {
	"hips": 0.0,
	"spine": 0.35,
	"neck": 0.12,
	"head": 0.18,
	"left_upper_arm": 0.28,
	"left_forearm": 0.26,
	"right_upper_arm": 0.28,
	"right_forearm": 0.26,
	"left_upper_leg": 0.42,
	"left_lower_leg": 0.4,
	"right_upper_leg": 0.42,
	"right_lower_leg": 0.4,
}

func _ready() -> void:
	var sk := Skeleton3D.new()
	sk.name = "Skeleton3D"
	add_child(sk)
	_build_bones(sk)
	_add_debug_meshes(sk)
	var driver := preload("res://scripts/player/pose_rig_driver.gd").new()
	driver.name = "PoseRigDriver"
	add_child(driver)
	var cal := preload("res://scripts/pose/pose_calibration.gd").new()
	cal.name = "PoseCalibration"
	add_child(cal)
	driver.skeleton_path = NodePath("../Skeleton3D")
	driver.calibration_path = NodePath("../PoseCalibration")

func _build_bones(sk: Skeleton3D) -> void:
	var hips := _add(sk, "hips", -1, Vector3(0, 1.0, 0))
	var spine := _add(sk, "spine", hips, Vector3(0, 0.35, 0))
	var neck := _add(sk, "neck", spine, Vector3(0, 0.12, 0))
	_add(sk, "head", neck, Vector3(0, 0.18, 0))
	var lua := _add(sk, "left_upper_arm", spine, Vector3(-0.28, 0, 0))
	_add(sk, "left_forearm", lua, Vector3(-0.26, 0, 0))
	var rua := _add(sk, "right_upper_arm", spine, Vector3(0.28, 0, 0))
	_add(sk, "right_forearm", rua, Vector3(0.26, 0, 0))
	var lul := _add(sk, "left_upper_leg", hips, Vector3(-0.12, -0.42, 0))
	_add(sk, "left_lower_leg", lul, Vector3(0, -0.4, 0))
	var rul := _add(sk, "right_upper_leg", hips, Vector3(0.12, -0.42, 0))
	_add(sk, "right_lower_leg", rul, Vector3(0, -0.4, 0))

func _add(sk: Skeleton3D, name: String, parent: int, rest_offset: Vector3) -> int:
	var id := sk.get_bone_count()
	sk.add_bone(name)
	if parent >= 0:
		sk.set_bone_parent(id, parent)
	var rest := Transform3D(Basis.IDENTITY, rest_offset)
	sk.set_bone_rest(id, rest)
	return id

func _add_debug_meshes(sk: Skeleton3D) -> void:
	for i in sk.get_bone_count():
		var mesh_inst := MeshInstance3D.new()
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.05
		capsule.height = 0.2
		mesh_inst.mesh = capsule
		var att := BoneAttachment3D.new()
		att.bone_idx = i
		att.name = "Mesh_%d" % i
		att.add_child(mesh_inst)
		sk.add_child(att)