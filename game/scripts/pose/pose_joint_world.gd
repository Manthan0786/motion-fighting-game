extends RefCounted
class_name PoseJointWorld
## Bone pivots for regression tests (manual FK — reliable headless without scene tree).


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