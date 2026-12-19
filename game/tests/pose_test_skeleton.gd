extends RefCounted
## Procedural PoseSkeleton matching FighterHumanoidVisual (for headless limb tests).


static func build(parent: Node3D = null) -> Skeleton3D:
	var sk := Skeleton3D.new()
	sk.name = "PoseSkeleton"
	if parent != null:
		parent.add_child(sk)
	var hips_y := 0.92
	var hips := _bone(sk, "hips", -1, Vector3(0, hips_y, 0))
	var spine := _bone(sk, "spine", hips, Vector3(0, 0.34, 0))
	var neck := _bone(sk, "neck", spine, Vector3(0, 0.15, 0))
	_bone(sk, "head", neck, Vector3(0, 0.17, 0))
	var lua := _bone(sk, "left_upper_arm", spine, Vector3(-0.27, 0.02, 0))
	_bone(sk, "left_forearm", lua, Vector3(-0.27, 0, 0))
	var rua := _bone(sk, "right_upper_arm", spine, Vector3(0.27, 0.02, 0))
	_bone(sk, "right_forearm", rua, Vector3(0.27, 0, 0))
	var lul := _bone(sk, "left_upper_leg", hips, Vector3(-0.1, -0.42, 0))
	_bone(sk, "left_lower_leg", lul, Vector3(0, -0.4, 0))
	var rul := _bone(sk, "right_upper_leg", hips, Vector3(0.1, -0.42, 0))
	_bone(sk, "right_lower_leg", rul, Vector3(0, -0.4, 0))
	sk.reset_bone_poses()
	return sk


static func _bone(sk: Skeleton3D, bone_name: String, parent: int, rest_offset: Vector3) -> int:
	var id := sk.get_bone_count()
	sk.add_bone(bone_name)
	if parent >= 0:
		sk.set_bone_parent(id, parent)
	sk.set_bone_rest(id, Transform3D(Basis.IDENTITY, rest_offset))
	return id