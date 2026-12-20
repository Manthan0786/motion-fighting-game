extends RefCounted
class_name HumanoidBoneRetarget
## Maps PoseBoneMap logical bone names → CesiumMan skeleton joints.

const RigSpaceRes = preload("res://scripts/pose/pose_rig_space.gd")
const JointWorldRes = preload("res://scripts/pose/pose_joint_world.gd")

const MODEL_TO_POSE: Dictionary = {
	"torso_joint_3": "spine",
	"Skeleton_neck_joint_1": "neck",
	"Skeleton_neck_joint_2": "head",
	"Skeleton_arm_joint_L__4_": "left_upper_arm",
	"Skeleton_arm_joint_L__3_": "left_forearm",
	"Skeleton_arm_joint_R": "right_upper_arm",
	"Skeleton_arm_joint_R__2_": "right_forearm",
	"leg_joint_L_1": "left_upper_leg",
	"leg_joint_L_2": "left_lower_leg",
	"leg_joint_R_1": "right_upper_leg",
	"leg_joint_R_2": "right_lower_leg",
}

## Mirror-relaxed idle (aligned with FighterHumanoidVisual._apply_relaxed_mirror_idle).
const DISPLAY_MAX_TWIST_DEG: float = 52.0
const DISPLAY_ARM_TWIST_DEG: float = 78.0

const MESH_IDLE_OFFSET: Dictionary = {
	"Skeleton_arm_joint_L__4_": Vector3(deg_to_rad(10), 0, deg_to_rad(-8)),
	"Skeleton_arm_joint_R": Vector3(deg_to_rad(10), 0, deg_to_rad(8)),
	"Skeleton_arm_joint_L__3_": Vector3(deg_to_rad(-12), 0, 0),
	"Skeleton_arm_joint_R__2_": Vector3(deg_to_rad(-12), 0, 0),
	"torso_joint_3": Vector3(deg_to_rad(2), 0, 0),
	"Skeleton_neck_joint_1": Vector3(deg_to_rad(2), 0, 0),
	"Skeleton_neck_joint_2": Vector3(deg_to_rad(4), 0, 0),
	"leg_joint_L_1": Vector3(deg_to_rad(78), 0, deg_to_rad(-4)),
	"leg_joint_R_1": Vector3(deg_to_rad(78), 0, deg_to_rad(4)),
	"leg_joint_L_2": Vector3(deg_to_rad(-8), 0, 0),
	"leg_joint_R_2": Vector3(deg_to_rad(-8), 0, 0),
}


static func apply_mesh_idle(mesh_sk: Skeleton3D) -> void:
	if mesh_sk == null:
		return
	for mesh_bone in MESH_IDLE_OFFSET.keys():
		var mid := mesh_sk.find_bone(mesh_bone)
		if mid < 0:
			continue
		var rest_q := mesh_sk.get_bone_rest(mid).basis.get_rotation_quaternion()
		var e: Vector3 = MESH_IDLE_OFFSET[mesh_bone]
		mesh_sk.set_bone_pose_rotation(mid, rest_q * Quaternion.from_euler(e))


static func display_bone_for_pose(pose_bone: String) -> String:
	for mesh_bone in MODEL_TO_POSE.keys():
		if MODEL_TO_POSE[mesh_bone] == pose_bone:
			return mesh_bone
	return ""


static func apply_pose_to_display(pose_sk: Skeleton3D, mesh_sk: Skeleton3D, display_blend: float = 1.0) -> void:
	if pose_sk == null or mesh_sk == null:
		return
	var blend := clampf(display_blend, 0.0, 1.0)
	JointWorldRes.flush_skeleton(pose_sk)
	if _mesh_should_drive_pelvis(pose_sk):
		_apply_mesh_pelvis_from_pose_hips(pose_sk, mesh_sk, blend)
	for mesh_name in MODEL_TO_POSE.keys():
		var pose_name: String = MODEL_TO_POSE[mesh_name]
		var pid := pose_sk.find_bone(pose_name)
		var mid := mesh_sk.find_bone(mesh_name)
		if pid < 0 or mid < 0:
			continue
		var rest_q := mesh_sk.get_bone_rest(mid).basis.get_rotation_quaternion()
		var idle_e: Vector3 = MESH_IDLE_OFFSET.get(mesh_name, Vector3.ZERO)
		var idle_q := rest_q * Quaternion.from_euler(idle_e)
		var q_pose := pose_sk.get_bone_pose_rotation(pid)
		var q_mapped: Quaternion
		q_mapped = _mesh_rotation_from_pose_bone(
			pose_sk, pid, pose_name, mesh_sk, mid, q_pose
		)
		var q_track := q_mapped
		var posed: Quaternion = idle_q.slerp(q_track, blend)
		if blend >= 0.99:
			mesh_sk.set_bone_pose_rotation(mid, posed)
		else:
			var max_twist := (
				DISPLAY_ARM_TWIST_DEG
				if pose_name.contains("arm") or pose_name.contains("forearm")
				else DISPLAY_MAX_TWIST_DEG
			)
			mesh_sk.set_bone_pose_rotation(mid, _clamp_twist_from_idle(idle_q, posed, max_twist))
	for mid in range(mesh_sk.get_bone_count()):
		mesh_sk.force_update_bone_child_transform(mid)
	if not _mesh_should_drive_pelvis(pose_sk) and _mesh_both_legs_bent(pose_sk):
		_apply_mesh_bent_legs_ik(pose_sk, mesh_sk, blend)
		for mid in range(mesh_sk.get_bone_count()):
			mesh_sk.force_update_bone_child_transform(mid)


static func _apply_mesh_bent_legs_ik(pose_sk: Skeleton3D, mesh_sk: Skeleton3D, blend: float) -> void:
	var chains: Array = [
		["left_upper_leg", "left_lower_leg", "leg_joint_L_1", "leg_joint_L_2"],
		["right_upper_leg", "right_lower_leg", "leg_joint_R_1", "leg_joint_R_2"],
	]
	JointWorldRes.flush_skeleton(pose_sk)
	for chain in chains:
		var pu := pose_sk.find_bone(chain[0])
		var pl := pose_sk.find_bone(chain[1])
		var mt := mesh_sk.find_bone(chain[2])
		var ms := mesh_sk.find_bone(chain[3])
		if pu < 0 or pl < 0 or mt < 0 or ms < 0:
			continue
		var knee_goal: Vector3 = JointWorldRes.engine_bone_tip_world(pose_sk, pu)
		var ankle_goal: Vector3 = JointWorldRes.engine_bone_tip_world(pose_sk, pl)
		var hip_w: Vector3 = JointWorldRes.engine_bone_origin_world(mesh_sk, mt)
		var thigh_len: float = mesh_sk.get_bone_rest(mt).origin.length()
		var shin_len: float = mesh_sk.get_bone_rest(ms).origin.length()
		var knee_w: Vector3 = _two_bone_knee(hip_w, ankle_goal, knee_goal, thigh_len, shin_len)
		_aim_mesh_bone_at(mesh_sk, chain[2], knee_w, hip_w, blend)
		JointWorldRes.flush_skeleton(mesh_sk)
		mesh_sk.force_update_bone_child_transform(mt)
		var knee_o: Vector3 = JointWorldRes.engine_bone_tip_world(mesh_sk, mt)
		_aim_mesh_bone_at(mesh_sk, chain[3], ankle_goal, knee_o, blend)
		mesh_sk.force_update_bone_child_transform(ms)


static func _aim_mesh_bone_at(
	mesh_sk: Skeleton3D, mesh_name: String, goal_w: Vector3, origin_w: Vector3, blend: float
) -> void:
	var mid := mesh_sk.find_bone(mesh_name)
	if mid < 0:
		return
	var rest_q := mesh_sk.get_bone_rest(mid).basis.get_rotation_quaternion()
	var idle_e: Vector3 = MESH_IDLE_OFFSET.get(mesh_name, Vector3.ZERO)
	var idle_q := rest_q * Quaternion.from_euler(idle_e)
	var mesh_axis := RigSpaceRes.rest_axis_parent_local(mesh_sk, mid)
	var dir_w := goal_w - origin_w
	if dir_w.length_squared() < 1e-8 or mesh_axis.length_squared() < 1e-8:
		return
	var parent_basis := _mesh_parent_global_basis(mesh_sk, mid)
	var target_local := RigSpaceRes.direction_in_parent_space(dir_w.normalized(), parent_basis)
	if target_local.length_squared() < 1e-8:
		return
	var q_track := _quat_from_to(mesh_axis, target_local)
	var posed: Quaternion = idle_q.slerp(q_track, blend) if blend < 0.99 else q_track
	if blend >= 0.99:
		mesh_sk.set_bone_pose_rotation(mid, posed)
	else:
		mesh_sk.set_bone_pose_rotation(
			mid, _clamp_twist_from_idle(idle_q, posed, DISPLAY_MAX_TWIST_DEG)
		)


static func _two_bone_knee(
	hip_w: Vector3, ankle_w: Vector3, knee_hint: Vector3, thigh_len: float, shin_len: float
) -> Vector3:
	var ht: Vector3 = ankle_w - hip_w
	var dist: float = ht.length()
	dist = clampf(dist, absf(thigh_len - shin_len) + 0.001, thigh_len + shin_len - 0.001)
	var ex: Vector3 = ht / dist
	var to_hint: Vector3 = knee_hint - hip_w
	var bend: Vector3 = to_hint - ex * to_hint.dot(ex)
	if bend.length_squared() < 1e-8:
		bend = Vector3.UP if absf(ex.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	bend = bend.normalized()
	var cos_a: float = (thigh_len * thigh_len - shin_len * shin_len + dist * dist) / (2.0 * thigh_len * dist)
	cos_a = clampf(cos_a, -1.0, 1.0)
	var sin_a: float = sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	return hip_w + ex * (thigh_len * cos_a) + bend * (thigh_len * sin_a)


static func _mesh_both_legs_bent(pose_sk: Skeleton3D) -> bool:
	for side in ["left", "right"]:
		var thigh := JointWorldRes.engine_segment_dir(pose_sk, "%s_upper_leg" % side)
		var shin := JointWorldRes.engine_segment_dir(pose_sk, "%s_lower_leg" % side)
		if thigh.length_squared() < 1e-6 or shin.length_squared() < 1e-6:
			return false
		if thigh.angle_to(shin) <= deg_to_rad(8.0):
			return false
	return true


static func _mesh_should_drive_pelvis(pose_sk: Skeleton3D) -> bool:
	var thigh := JointWorldRes.engine_segment_dir(pose_sk, "left_upper_leg")
	var shin := JointWorldRes.engine_segment_dir(pose_sk, "left_lower_leg")
	if thigh.length_squared() < 1e-6 or shin.length_squared() < 1e-6:
		return false
	if thigh.dot(Vector3.DOWN) < 0.72:
		return false
	# Bent knees (crouch): pelvis global copy fights the spine solve.
	if thigh.angle_to(shin) > deg_to_rad(8.0):
		return false
	return true


static func _apply_mesh_pelvis_from_pose_hips(
	pose_sk: Skeleton3D, mesh_sk: Skeleton3D, blend: float
) -> void:
	const PELVIS_MESH := "Skeleton_torso_joint_1"
	const PELVIS_POSE := "hips"
	var mid := mesh_sk.find_bone(PELVIS_MESH)
	var pid := pose_sk.find_bone(PELVIS_POSE)
	if mid < 0 or pid < 0:
		return
	var rest_q := mesh_sk.get_bone_rest(mid).basis.get_rotation_quaternion()
	var q_track := _mesh_oriented_rotation_from_pose_global(pose_sk, pid, mesh_sk, mid)
	var posed: Quaternion = rest_q.slerp(q_track, blend) if blend < 0.99 else q_track
	if blend >= 0.99:
		mesh_sk.set_bone_pose_rotation(mid, posed)
	else:
		mesh_sk.set_bone_pose_rotation(
			mid, _clamp_twist_from_idle(rest_q, posed, DISPLAY_MAX_TWIST_DEG)
		)
	mesh_sk.force_update_bone_child_transform(mid)


static func _mesh_rotation_from_pose_bone(
	pose_sk: Skeleton3D,
	pose_id: int,
	pose_name: String,
	mesh_sk: Skeleton3D,
	mesh_id: int,
	q_pose: Quaternion,
) -> Quaternion:
	var dir_world := JointWorldRes.engine_segment_dir(pose_sk, pose_name)
	var mesh_axis := RigSpaceRes.rest_axis_parent_local(mesh_sk, mesh_id)
	var pose_axis := RigSpaceRes.rest_axis_parent_local(pose_sk, pose_id)
	if dir_world.length_squared() < 0.0001 or mesh_axis.length_squared() < 0.0001:
		return Quaternion.IDENTITY
	var parent_basis := _mesh_parent_global_basis(mesh_sk, mesh_id)
	var target_local := RigSpaceRes.direction_in_parent_space(dir_world, parent_basis)
	if target_local.length_squared() < 0.0001:
		return Quaternion.IDENTITY
	var q_swing := _quat_from_to(mesh_axis, target_local)
	var swing_dir := q_swing * mesh_axis
	if swing_dir.dot(target_local) < 0.0:
		q_swing = _quat_from_to(mesh_axis, -target_local)
	if pose_axis.length_squared() < 0.0001:
		return q_swing
	if pose_name.contains("leg"):
		return q_swing
	var q_bind := _quat_from_to(pose_axis, mesh_axis)
	var q_twist := _extract_twist(q_pose, pose_axis)
	return q_swing * q_bind * q_twist * q_bind.inverse()


static func _mesh_oriented_rotation_from_pose_global(
	pose_sk: Skeleton3D,
	pose_id: int,
	mesh_sk: Skeleton3D,
	mesh_id: int,
) -> Quaternion:
	JointWorldRes.flush_skeleton(pose_sk)
	JointWorldRes.flush_skeleton(mesh_sk)
	var pose_gp: Transform3D = pose_sk.get_bone_global_pose(pose_id)
	var pose_world: Transform3D = pose_sk.global_transform * pose_gp if pose_sk.is_inside_tree() else pose_gp
	var parent_basis := _mesh_parent_global_basis(mesh_sk, mesh_id)
	var rest_basis: Basis = mesh_sk.get_bone_rest(mesh_id).basis
	if parent_basis.determinant() == 0.0:
		return Quaternion.IDENTITY
	var oriented: Basis = parent_basis.inverse() * pose_world.basis
	return (oriented * rest_basis.inverse()).get_rotation_quaternion().normalized()


static func _mesh_parent_global_basis(mesh_sk: Skeleton3D, bone_id: int) -> Basis:
	JointWorldRes.flush_skeleton(mesh_sk)
	var parent_id: int = mesh_sk.get_bone_parent(bone_id)
	if parent_id < 0:
		return mesh_sk.global_transform.basis if mesh_sk.is_inside_tree() else Basis.IDENTITY
	var gp: Transform3D = mesh_sk.get_bone_global_pose(parent_id)
	var xf: Transform3D = mesh_sk.global_transform * gp if mesh_sk.is_inside_tree() else gp
	return xf.basis


static func _extract_twist(q: Quaternion, axis: Vector3) -> Quaternion:
	var n := axis.normalized()
	var v := Vector3(q.x, q.y, q.z)
	var proj: float = v.dot(n)
	var twist := Quaternion(n * proj, q.w)
	if twist.length_squared() < 0.0001:
		return Quaternion.IDENTITY
	return twist.normalized()


static func _quat_from_to(from_dir: Vector3, to_dir: Vector3) -> Quaternion:
	var from_n := from_dir.normalized()
	var to_n := to_dir.normalized()
	var angle: float = from_n.angle_to(to_n)
	if angle < 0.0001:
		return Quaternion.IDENTITY
	var axis: Vector3 = from_n.cross(to_n)
	if axis.length_squared() < 0.0001:
		if from_n.dot(to_n) < 0.0:
			var pole: Vector3 = Vector3.RIGHT if absf(from_n.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
			axis = from_n.cross(pole)
			if axis.length_squared() < 0.0001:
				return Quaternion.IDENTITY
			return Quaternion(axis.normalized(), PI)
		return Quaternion.IDENTITY
	return Quaternion(axis.normalized(), angle)


static func _clamp_twist_from_idle(
	idle_q: Quaternion,
	posed_q: Quaternion,
	max_twist_deg: float = DISPLAY_MAX_TWIST_DEG,
) -> Quaternion:
	var max_rad := deg_to_rad(max_twist_deg)
	var ang: float = idle_q.angle_to(posed_q)
	if ang <= max_rad or ang < 0.0001:
		return posed_q
	return idle_q.slerp(posed_q, max_rad / ang)