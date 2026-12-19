extends RefCounted
class_name PoseJointWorld
## Bone pivot queries: manual FK (off-tree) and engine `get_bone_global_pose` (in-tree).


static func flush_skeleton(sk: Skeleton3D) -> void:
	if sk == null:
		return
	for i in range(sk.get_bone_count()):
		sk.force_update_bone_child_transform(i)


static func bone_global_transform(sk: Skeleton3D, bone_id: int) -> Transform3D:
	if sk == null or bone_id < 0:
		return Transform3D.IDENTITY
	var chain: PackedInt32Array = []
	var cur := bone_id
	while cur >= 0:
		chain.insert(0, cur)
		cur = sk.get_bone_parent(cur)
	var xf := Transform3D.IDENTITY
	for bid in chain:
		var local: Transform3D = sk.get_bone_rest(bid)
		local.basis = Basis(sk.get_bone_pose_rotation(bid)) * local.basis
		xf = xf * local
	return xf


static func bone_origin_world(sk: Skeleton3D, bone_id: int) -> Vector3:
	var p := bone_global_transform(sk, bone_id).origin
	if sk.is_inside_tree():
		return sk.global_transform * p
	return p


static func bone_tip_world(sk: Skeleton3D, bone_id: int) -> Vector3:
	if sk == null or bone_id < 0:
		return Vector3.ZERO
	for i in range(sk.get_bone_count()):
		if sk.get_bone_parent(i) == bone_id:
			return bone_origin_world(sk, i)
	var gt := bone_global_transform(sk, bone_id)
	var tip: Vector3 = gt.origin + gt.basis * sk.get_bone_rest(bone_id).origin
	if sk.is_inside_tree():
		return sk.global_transform * tip
	return tip


static func bone_origin(sk: Skeleton3D, bone_name: String) -> Vector3:
	return bone_origin_world(sk, sk.find_bone(bone_name))


static func bone_tip(sk: Skeleton3D, bone_name: String) -> Vector3:
	return bone_tip_world(sk, sk.find_bone(bone_name))


static func segment_dir(sk: Skeleton3D, bone_name: String) -> Vector3:
	var id := sk.find_bone(bone_name)
	if id < 0:
		return Vector3.ZERO
	var delta: Vector3 = bone_tip_world(sk, id) - bone_origin_world(sk, id)
	if delta.length_squared() < 1e-8:
		return Vector3.ZERO
	return delta.normalized()


static func engine_bone_origin_world(sk: Skeleton3D, bone_id: int) -> Vector3:
	if sk == null or bone_id < 0:
		return Vector3.ZERO
	flush_skeleton(sk)
	var gp: Transform3D = sk.get_bone_global_pose(bone_id)
	return sk.global_transform * gp.origin


static func engine_bone_tip_world(sk: Skeleton3D, bone_id: int) -> Vector3:
	if sk == null or bone_id < 0:
		return Vector3.ZERO
	flush_skeleton(sk)
	var gp: Transform3D = sk.get_bone_global_pose(bone_id)
	var tip_local: Vector3 = gp.origin + gp.basis * sk.get_bone_rest(bone_id).origin
	return sk.global_transform * tip_local


static func engine_bone_origin(sk: Skeleton3D, bone_name: String) -> Vector3:
	return engine_bone_origin_world(sk, sk.find_bone(bone_name))


static func engine_bone_tip(sk: Skeleton3D, bone_name: String) -> Vector3:
	return engine_bone_tip_world(sk, sk.find_bone(bone_name))


static func engine_segment_dir(sk: Skeleton3D, bone_name: String) -> Vector3:
	var id := sk.find_bone(bone_name)
	if id < 0:
		return Vector3.ZERO
	var d: Vector3 = engine_bone_tip_world(sk, id) - engine_bone_origin_world(sk, id)
	if d.length_squared() < 1e-8:
		return Vector3.ZERO
	return d.normalized()