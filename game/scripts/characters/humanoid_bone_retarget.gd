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

static var _planted_ankle_y: Dictionary = {}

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

## Correct asymmetric Cesium shin rest (parent-local, after segment swing).
const MESH_R_LEG_BIND_LEVEL: Dictionary = {
	"leg_joint_R_1": Vector3(0, 0, deg_to_rad(-24)),
	"leg_joint_R_2": Vector3(deg_to_rad(6), 0, deg_to_rad(8)),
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
	var ik_sides := _mesh_leg_ik_sides(pose_sk)
	for mesh_name in MODEL_TO_POSE.keys():
		var pose_name: String = MODEL_TO_POSE[mesh_name]
		if pose_name.contains("leg") and _leg_side_uses_ik(pose_name, ik_sides):
			continue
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
		if (
			MESH_R_LEG_BIND_LEVEL.has(mesh_name)
			and _mesh_straight_legs_pose(pose_sk)
			and not _leg_side_uses_ik(pose_name, ik_sides)
		):
			q_track = q_track * Quaternion.from_euler(MESH_R_LEG_BIND_LEVEL[mesh_name])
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
	_update_planted_ankle_cache(pose_sk, mesh_sk)
	_apply_mesh_legs_ik(pose_sk, mesh_sk, blend, ik_sides)
	_snap_mesh_ankles_planted(pose_sk, mesh_sk, blend)
	_apply_mesh_torso_crouch_pitch(pose_sk, mesh_sk, blend)
	for mid in range(mesh_sk.get_bone_count()):
		mesh_sk.force_update_bone_child_transform(mid)


static func _mesh_leg_ik_sides(pose_sk: Skeleton3D) -> Dictionary:
	var out := {"left": false, "right": false}
	if _leg_lifted(pose_sk, "left_upper_leg", "left_lower_leg"):
		out["left"] = true
	if _leg_lifted(pose_sk, "right_upper_leg", "right_lower_leg"):
		out["right"] = true
	return out


static func _leg_lifted(pose_sk: Skeleton3D, upper: String, lower: String) -> bool:
	var uid := pose_sk.find_bone(upper)
	var lid := pose_sk.find_bone(lower)
	if uid < 0 or lid < 0:
		return false
	var thigh := JointWorldRes.engine_segment_dir(pose_sk, upper)
	if thigh.length_squared() < 1e-6 or thigh.dot(Vector3.DOWN) > 0.88:
		return false
	var knee_y: float = JointWorldRes.engine_bone_tip_world(pose_sk, uid).y
	var ankle_y: float = JointWorldRes.engine_bone_tip_world(pose_sk, lid).y
	return ankle_y > knee_y - 0.04


static func _leg_side_uses_ik(pose_leg: String, ik_sides: Dictionary) -> bool:
	if pose_leg.begins_with("left_"):
		return ik_sides.get("left", false)
	if pose_leg.begins_with("right_"):
		return ik_sides.get("right", false)
	return false


static func _apply_mesh_torso_crouch_pitch(pose_sk: Skeleton3D, mesh_sk: Skeleton3D, blend: float) -> void:
	if not _mesh_both_legs_bent(pose_sk):
		return
	var flex_l: float = _pose_knee_flex_deg(pose_sk, "left_upper_leg", "left_lower_leg")
	var flex_r: float = _pose_knee_flex_deg(pose_sk, "right_upper_leg", "right_lower_leg")
	var torso: String = "torso_joint_3"
	var mid := mesh_sk.find_bone(torso)
	if mid < 0:
		return
	var pitch: float = clampf(deg_to_rad(168.0 - minf(flex_l, flex_r)) * 1.55, 0.0, deg_to_rad(62.0))
	if pitch < 0.01:
		return
	var basis := _mesh_parent_global_basis(mesh_sk, mid)
	var axis: Vector3 = basis.z.normalized()
	if axis.length_squared() < 1e-6:
		axis = basis.x.normalized()
	var cur := mesh_sk.get_bone_pose_rotation(mid)
	mesh_sk.set_bone_pose_rotation(mid, Quaternion(axis, pitch * blend) * cur)
	mesh_sk.force_update_bone_child_transform(mid)
	const SPINE2 := "Skeleton_torso_joint_2"
	var s2 := mesh_sk.find_bone(SPINE2)
	if s2 >= 0:
		var s_basis := _mesh_parent_global_basis(mesh_sk, s2)
		var s_axis: Vector3 = s_basis.z.normalized()
		if s_axis.length_squared() < 1e-6:
			s_axis = s_basis.x.normalized()
		var s_cur := mesh_sk.get_bone_pose_rotation(s2)
		mesh_sk.set_bone_pose_rotation(s2, Quaternion(s_axis, pitch * 0.45 * blend) * s_cur)
		mesh_sk.force_update_bone_child_transform(s2)


static func _mesh_straight_legs_pose(pose_sk: Skeleton3D) -> bool:
	if _mesh_both_legs_bent(pose_sk):
		return false
	if _leg_lifted(pose_sk, "left_upper_leg", "left_lower_leg") or _leg_lifted(
		pose_sk, "right_upper_leg", "right_lower_leg"
	):
		return false
	return true


static func _update_planted_ankle_cache(pose_sk: Skeleton3D, mesh_sk: Skeleton3D) -> void:
	if _pose_knee_flex_deg(pose_sk, "left_upper_leg", "left_lower_leg") < 172.0:
		return
	if _pose_knee_flex_deg(pose_sk, "right_upper_leg", "right_lower_leg") < 172.0:
		return
	for side_mesh in ["leg_joint_L_2", "leg_joint_R_2"]:
		var mid := mesh_sk.find_bone(side_mesh)
		if mid >= 0:
			JointWorldRes.flush_skeleton(mesh_sk)
			_planted_ankle_y[side_mesh] = JointWorldRes.engine_bone_tip_world(mesh_sk, mid).y


static func _snap_mesh_ankles_planted(pose_sk: Skeleton3D, mesh_sk: Skeleton3D, blend: float) -> void:
	var pairs: Array = [
		["left_lower_leg", "leg_joint_L_2"],
		["right_lower_leg", "leg_joint_R_2"],
	]
	var use_planted: bool = _mesh_both_legs_bent(pose_sk)
	if not use_planted:
		return
	for pair in pairs:
		var pid := pose_sk.find_bone(pair[0])
		var mid := mesh_sk.find_bone(pair[1])
		if pid < 0 or mid < 0:
			continue
		if not _planted_ankle_y.has(pair[1]):
			continue
		var target_y: float = float(_planted_ankle_y[pair[1]])
		for _pass in 22:
			JointWorldRes.flush_skeleton(mesh_sk)
			var tip_y: float = JointWorldRes.engine_bone_tip_world(mesh_sk, mid).y
			var dy: float = target_y - tip_y
			if absf(dy) < 0.006:
				break
			var hinge := _mesh_parent_global_basis(mesh_sk, mid).x.normalized()
			var step: float = clampf(dy * 0.92 * blend, -0.08, 0.08)
			var cur := mesh_sk.get_bone_pose_rotation(mid)
			mesh_sk.set_bone_pose_rotation(mid, Quaternion(hinge, step) * cur)
			mesh_sk.force_update_bone_child_transform(mid)


static func _pose_knee_flex_deg(pose_sk: Skeleton3D, upper: String, lower: String) -> float:
	var uid := pose_sk.find_bone(upper)
	var lid := pose_sk.find_bone(lower)
	if uid < 0 or lid < 0:
		return -1.0
	var thigh_dir := (
		JointWorldRes.engine_bone_tip_world(pose_sk, uid)
		- JointWorldRes.engine_bone_origin_world(pose_sk, uid)
	)
	var shin_dir := (
		JointWorldRes.engine_bone_tip_world(pose_sk, lid)
		- JointWorldRes.engine_bone_origin_world(pose_sk, lid)
	)
	if thigh_dir.length_squared() < 1e-8 or shin_dir.length_squared() < 1e-8:
		return -1.0
	return rad_to_deg(thigh_dir.angle_to(-shin_dir.normalized()))


static func _mesh_knee_flex_deg(mesh_sk: Skeleton3D, thigh: String, shin: String) -> float:
	var th := mesh_sk.find_bone(thigh)
	var sh := mesh_sk.find_bone(shin)
	if th < 0 or sh < 0:
		return -1.0
	var thigh_dir := JointWorldRes.engine_bone_tip_world(mesh_sk, th) - JointWorldRes.engine_bone_origin_world(mesh_sk, th)
	var shin_dir := JointWorldRes.engine_bone_tip_world(mesh_sk, sh) - JointWorldRes.engine_bone_origin_world(mesh_sk, sh)
	if thigh_dir.length_squared() < 1e-8 or shin_dir.length_squared() < 1e-8:
		return -1.0
	return rad_to_deg(thigh_dir.angle_to(-shin_dir.normalized()))


static func _apply_mesh_legs_ik(
	pose_sk: Skeleton3D, mesh_sk: Skeleton3D, blend: float, ik_sides: Dictionary
) -> void:
	var chains: Array = [
		["left", "left_upper_leg", "left_lower_leg", "leg_joint_L_1", "leg_joint_L_2"],
		["right", "right_upper_leg", "right_lower_leg", "leg_joint_R_1", "leg_joint_R_2"],
	]
	JointWorldRes.flush_skeleton(pose_sk)
	for chain in chains:
		if not ik_sides.get(chain[0], false):
			continue
		var pu := pose_sk.find_bone(chain[1])
		var pl := pose_sk.find_bone(chain[2])
		var mt := mesh_sk.find_bone(chain[3])
		var ms := mesh_sk.find_bone(chain[4])
		if pu < 0 or pl < 0 or mt < 0 or ms < 0:
			continue
		var knee_goal: Vector3 = JointWorldRes.engine_bone_tip_world(pose_sk, pu)
		var ankle_goal: Vector3 = JointWorldRes.engine_bone_tip_world(pose_sk, pl)
		var hip_w: Vector3 = JointWorldRes.engine_bone_origin_world(mesh_sk, mt)
		var thigh_len: float = mesh_sk.get_bone_rest(mt).origin.length()
		var shin_len: float = mesh_sk.get_bone_rest(ms).origin.length()
		var knee_w: Vector3 = _two_bone_knee(hip_w, ankle_goal, knee_goal, thigh_len, shin_len)
		_aim_mesh_bone_at(mesh_sk, chain[3], knee_w, hip_w, blend)
		JointWorldRes.flush_skeleton(mesh_sk)
		mesh_sk.force_update_bone_child_transform(mt)
		var knee_o: Vector3 = JointWorldRes.engine_bone_tip_world(mesh_sk, mt)
		_aim_mesh_bone_at(mesh_sk, chain[4], ankle_goal, knee_o, blend)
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
	for upper_lower in [["left_upper_leg", "left_lower_leg"], ["right_upper_leg", "right_lower_leg"]]:
		var flex: float = _pose_knee_flex_deg(pose_sk, upper_lower[0], upper_lower[1])
		if flex < 0.0 or flex > 162.0:
			return false
	return true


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