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

static var _standing_leg_vertical: float = -1.0
static var _standing_ankle_ground_y: float = INF


static func reset_standing_leg_cache() -> void:
	_standing_leg_vertical = -1.0
	_standing_ankle_ground_y = INF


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
	for mesh_name in MODEL_TO_POSE.keys():
		var pose_name: String = MODEL_TO_POSE[mesh_name]
		if pose_name.contains("leg"):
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
	_apply_mesh_legs(pose_sk, mesh_sk, blend)
	_apply_mesh_torso_crouch_pitch(pose_sk, mesh_sk, blend)
	for mid in range(mesh_sk.get_bone_count()):
		mesh_sk.force_update_bone_child_transform(mid)



## Mesh leg chains. Each bone is aimed at its CHILD joint: thigh -> knee (shin origin), shin -> ankle
## (ankle bone origin). CesiumMan bones do not point along their own parent-offset (`rest.origin`), and
## the left and right leg bind frames differ, so the aim axis is derived from the child's rest offset
## and the bone's own rest rotation instead.
const MESH_PELVIS: String = "Skeleton_torso_joint_1"
const MESH_LEG_CHAINS: Array = [
	{"pose_thigh": "left_upper_leg", "pose_shin": "left_lower_leg", "thigh": "leg_joint_L_1", "shin": "leg_joint_L_2"},
	{"pose_thigh": "right_upper_leg", "pose_shin": "right_lower_leg", "thigh": "leg_joint_R_1", "shin": "leg_joint_R_2"},
]


static func _first_child(sk: Skeleton3D, bone_id: int) -> int:
	for i in range(sk.get_bone_count()):
		if sk.get_bone_parent(i) == bone_id:
			return i
	return -1


## Rotate `bone_id` so its child joint lies along `dir_world`, keeping the bone's rest twist.
static func _aim_bone_at_child(
	mesh_sk: Skeleton3D, bone_id: int, child_id: int, dir_world: Vector3, mesh_name: String, blend: float
) -> void:
	if dir_world.length_squared() < 1e-6:
		return
	var rest_q := mesh_sk.get_bone_rest(bone_id).basis.get_rotation_quaternion()
	var rest_dir_parent: Vector3 = (rest_q * mesh_sk.get_bone_rest(child_id).origin).normalized()
	var parent_basis := _mesh_parent_global_basis(mesh_sk, bone_id)
	var target_local := RigSpaceRes.direction_in_parent_space(dir_world.normalized(), parent_basis)
	if target_local.length_squared() < 1e-8:
		return
	var q_track: Quaternion = _quat_from_to(rest_dir_parent, target_local) * rest_q
	var idle_e: Vector3 = MESH_IDLE_OFFSET.get(mesh_name, Vector3.ZERO)
	var idle_q := rest_q * Quaternion.from_euler(idle_e)
	var posed: Quaternion = idle_q.slerp(q_track, blend)
	if blend >= 0.99:
		mesh_sk.set_bone_pose_rotation(bone_id, posed)
	else:
		mesh_sk.set_bone_pose_rotation(bone_id, _clamp_twist_from_idle(idle_q, posed, DISPLAY_MAX_TWIST_DEG))
	mesh_sk.force_update_bone_child_transform(bone_id)


## Aim both legs from the logical pose, then move the pelvis so the lower foot stays on the ground.
## Standing: both legs aimed straight down end at the same height, so the pelvis does not move.
## Crouch: bent legs are shorter vertically, so the pelvis (and everything above it) drops.
## Lift: the support leg stays straight and plants the pelvis; the lifted foot rises.
static func _apply_mesh_legs(pose_sk: Skeleton3D, mesh_sk: Skeleton3D, blend: float) -> void:
	var pelvis := mesh_sk.find_bone(MESH_PELVIS)
	if pelvis < 0:
		return
	var pelvis_rest: Vector3 = mesh_sk.get_bone_rest(pelvis).origin
	mesh_sk.set_bone_pose_position(pelvis, pelvis_rest)
	var ankles: Array[int] = []
	var hip_y := 0.0
	var leg_len := 0.0
	for chain in MESH_LEG_CHAINS:
		var th := mesh_sk.find_bone(chain["thigh"])
		var sh := mesh_sk.find_bone(chain["shin"])
		if th < 0 or sh < 0:
			return
		var an := _first_child(mesh_sk, sh)
		if an < 0:
			return
		var thigh_dir := JointWorldRes.engine_segment_dir(pose_sk, chain["pose_thigh"])
		var shin_dir := JointWorldRes.engine_segment_dir(pose_sk, chain["pose_shin"])
		_aim_bone_at_child(mesh_sk, th, sh, thigh_dir, chain["thigh"], blend)
		_aim_bone_at_child(mesh_sk, sh, an, shin_dir, chain["shin"], blend)
		ankles.append(an)
		var hip_w := JointWorldRes.engine_bone_origin_world(mesh_sk, th)
		var knee_w := JointWorldRes.engine_bone_origin_world(mesh_sk, sh)
		var ankle_w := JointWorldRes.engine_bone_origin_world(mesh_sk, an)
		hip_y += hip_w.y * 0.5
		leg_len = maxf(leg_len, hip_w.distance_to(knee_w) + knee_w.distance_to(ankle_w))
		var vert_span: float = hip_w.y - ankle_w.y
		if (
			_pose_knee_flex_deg(pose_sk, chain["pose_thigh"], chain["pose_shin"]) >= 172.0
			and not _pose_crouch_stance(pose_sk)
		):
			_standing_leg_vertical = maxf(_standing_leg_vertical, vert_span)
			_standing_ankle_ground_y = minf(_standing_ankle_ground_y, ankle_w.y)
	var leg_ref: float = leg_len
	if _pose_crouch_stance(pose_sk) and _standing_leg_vertical > 0.05:
		leg_ref = _standing_leg_vertical
	var ground_y: float = hip_y - leg_ref
	var lowest_y: float = INF
	for an in ankles:
		lowest_y = minf(lowest_y, JointWorldRes.engine_bone_origin_world(mesh_sk, an).y)
	var drop: float = minf(0.0, ground_y - lowest_y) * blend
	if _pose_crouch_stance(pose_sk) and _standing_ankle_ground_y < INF:
		var plant_drop: float = minf(0.0, _standing_ankle_ground_y - lowest_y) * blend
		drop = maxf(drop, plant_drop)
	if absf(drop) >= 1e-5:
		var local_delta: Vector3 = (
			_mesh_parent_global_basis(mesh_sk, pelvis).inverse() * Vector3(0.0, drop, 0.0)
		)
		mesh_sk.set_bone_pose_position(pelvis, mesh_sk.get_bone_pose_position(pelvis) + local_delta)
		mesh_sk.force_update_bone_child_transform(pelvis)
	if _pose_crouch_stance(pose_sk):
		_tune_mesh_crouch_knee_flex_to_pose(pose_sk, mesh_sk, blend)
		_plant_crouch_pelvis_at_standing_ankles(mesh_sk, pelvis, blend)


static func _mesh_knee_flex_pivot_deg(mesh_sk: Skeleton3D, th: int, sh: int, an: int) -> float:
	var hip_w: Vector3 = JointWorldRes.engine_bone_origin_world(mesh_sk, th)
	var knee_w: Vector3 = JointWorldRes.engine_bone_origin_world(mesh_sk, sh)
	var ankle_w: Vector3 = JointWorldRes.engine_bone_origin_world(mesh_sk, an)
	var upper: Vector3 = hip_w - knee_w
	var lower: Vector3 = ankle_w - knee_w
	if upper.length_squared() < 1e-8 or lower.length_squared() < 1e-8:
		return -1.0
	return rad_to_deg(upper.angle_to(lower))


static func _pose_engine_knee_flex_deg(pose_sk: Skeleton3D, pose_thigh: String, pose_shin: String) -> float:
	var uid := pose_sk.find_bone(pose_thigh)
	var lid := pose_sk.find_bone(pose_shin)
	if uid < 0 or lid < 0:
		return -1.0
	return JointWorldRes.engine_leg_knee_flex_deg(pose_sk, uid, lid)


static func _tune_mesh_crouch_knee_flex_to_pose(
	pose_sk: Skeleton3D, mesh_sk: Skeleton3D, blend: float
) -> void:
	const FLEX_TOL: float = 3.0
	const MAX_KNEE_X_SLIP: float = 0.05
	for chain in MESH_LEG_CHAINS:
		var th := mesh_sk.find_bone(chain["thigh"])
		var sh := mesh_sk.find_bone(chain["shin"])
		if th < 0 or sh < 0:
			continue
		var an := _first_child(mesh_sk, sh)
		if an < 0:
			continue
		var target: float = _pose_engine_knee_flex_deg(
			pose_sk, chain["pose_thigh"], chain["pose_shin"]
		)
		if target < 0.0:
			continue
		for _step in 22:
			JointWorldRes.flush_skeleton(mesh_sk)
			var flex: float = _mesh_knee_flex_pivot_deg(mesh_sk, th, sh, an)
			if flex < 0.0:
				break
			if flex >= target - FLEX_TOL and flex <= target + FLEX_TOL:
				break
			if flex < target - FLEX_TOL:
				break
			var hip_w: Vector3 = JointWorldRes.engine_bone_origin_world(mesh_sk, th)
			var knee_w: Vector3 = JointWorldRes.engine_bone_origin_world(mesh_sk, sh)
			if absf(knee_w.x - hip_w.x) > MAX_KNEE_X_SLIP:
				break
			var hinge := _mesh_parent_global_basis(mesh_sk, sh).x.normalized()
			if hinge.length_squared() < 1e-8:
				break
			var err: float = target - flex
			var rot: float = clampf(deg_to_rad(err) * 0.16 * blend, -0.065, 0.065)
			if absf(rot) < 1e-5:
				break
			var cur := mesh_sk.get_bone_pose_rotation(sh)
			mesh_sk.set_bone_pose_rotation(sh, Quaternion(hinge, rot) * cur)
			mesh_sk.force_update_bone_child_transform(sh)
			mesh_sk.force_update_bone_child_transform(th)


static func _plant_crouch_pelvis_at_standing_ankles(
	mesh_sk: Skeleton3D, pelvis: int, blend: float
) -> void:
	if _standing_ankle_ground_y >= INF:
		return
	var lowest_y: float = INF
	for chain in MESH_LEG_CHAINS:
		var sh := mesh_sk.find_bone(chain["shin"])
		if sh < 0:
			continue
		var an := _first_child(mesh_sk, sh)
		if an < 0:
			continue
		JointWorldRes.flush_skeleton(mesh_sk)
		lowest_y = minf(lowest_y, JointWorldRes.engine_bone_origin_world(mesh_sk, an).y)
	if lowest_y >= INF:
		return
	var drop: float = minf(0.0, _standing_ankle_ground_y - lowest_y) * blend
	if absf(drop) < 1e-5:
		return
	var local_delta: Vector3 = _mesh_parent_global_basis(mesh_sk, pelvis).inverse() * Vector3(0.0, drop, 0.0)
	mesh_sk.set_bone_pose_position(pelvis, mesh_sk.get_bone_pose_position(pelvis) + local_delta)
	mesh_sk.force_update_bone_child_transform(pelvis)


static func _pose_crouch_stance(pose_sk: Skeleton3D) -> bool:
	var flex_l: float = _pose_knee_flex_deg(pose_sk, "left_upper_leg", "left_lower_leg")
	var flex_r: float = _pose_knee_flex_deg(pose_sk, "right_upper_leg", "right_lower_leg")
	if flex_l < 0.0 or flex_r < 0.0:
		return false
	return flex_l > 95.0 and flex_r > 95.0 and flex_l < 145.0 and flex_r < 145.0


const MESH_CROUCH_HEAD_SKIP: Array[String] = [
	"Skeleton_neck_joint_1",
	"Skeleton_neck_joint_2",
]

static func _reapply_mesh_upper_body_from_pose(pose_sk: Skeleton3D, mesh_sk: Skeleton3D, blend: float) -> void:
	for mesh_name in MODEL_TO_POSE.keys():
		var pose_name: String = MODEL_TO_POSE[mesh_name]
		if pose_name.contains("leg") or mesh_name in MESH_CROUCH_HEAD_SKIP:
			continue
		var pid := pose_sk.find_bone(pose_name)
		var mid := mesh_sk.find_bone(mesh_name)
		if pid < 0 or mid < 0:
			continue
		var rest_q := mesh_sk.get_bone_rest(mid).basis.get_rotation_quaternion()
		var idle_e: Vector3 = MESH_IDLE_OFFSET.get(mesh_name, Vector3.ZERO)
		var idle_q := rest_q * Quaternion.from_euler(idle_e)
		var q_pose := pose_sk.get_bone_pose_rotation(pid)
		var q_mapped: Quaternion = _mesh_rotation_from_pose_bone(
			pose_sk, pid, pose_name, mesh_sk, mid, q_pose
		)
		var posed: Quaternion = idle_q.slerp(q_mapped, blend)
		if blend >= 0.99:
			mesh_sk.set_bone_pose_rotation(mid, posed)
		else:
			var max_twist := (
				DISPLAY_ARM_TWIST_DEG
				if pose_name.contains("arm") or pose_name.contains("forearm")
				else DISPLAY_MAX_TWIST_DEG
			)
			mesh_sk.set_bone_pose_rotation(mid, _clamp_twist_from_idle(idle_q, posed, max_twist))
		mesh_sk.force_update_bone_child_transform(mid)


static func _mesh_head_pitch_deg(mesh_sk: Skeleton3D) -> float:
	var neck: int = mesh_sk.find_bone("Skeleton_neck_joint_1")
	var head_b: int = mesh_sk.find_bone("Skeleton_neck_joint_2")
	if neck < 0 or head_b < 0:
		return 0.0
	JointWorldRes.flush_skeleton(mesh_sk)
	var gp: Transform3D = mesh_sk.get_bone_global_pose(neck)
	var d: Vector3 = (
		JointWorldRes.engine_bone_tip_world(mesh_sk, head_b)
		- JointWorldRes.engine_bone_origin_world(mesh_sk, neck)
	)
	if d.length_squared() < 1e-8:
		return 0.0
	var local: Vector3 = gp.basis.inverse() * d
	return rad_to_deg(atan2(local.z, local.y))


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


static func _realign_mesh_crouch_head_upright(
	pose_sk: Skeleton3D, mesh_sk: Skeleton3D, blend: float
) -> void:
	var pu := pose_sk.find_bone("neck")
	var ph := pose_sk.find_bone("head")
	if pu < 0 or ph < 0:
		return
	JointWorldRes.flush_skeleton(pose_sk)
	JointWorldRes.flush_skeleton(mesh_sk)
	var head_tip: Vector3 = JointWorldRes.engine_bone_tip_world(pose_sk, ph)
	var head_goal: Vector3 = head_tip
	var mn := mesh_sk.find_bone("Skeleton_neck_joint_1")
	var mh := mesh_sk.find_bone("Skeleton_neck_joint_2")
	if mn < 0 or mh < 0:
		return
	var neck_o: Vector3 = JointWorldRes.engine_bone_origin_world(mesh_sk, mn)
	var neck_goal: Vector3 = JointWorldRes.engine_bone_tip_world(pose_sk, pu)
	_aim_mesh_bone_at(mesh_sk, "Skeleton_neck_joint_1", neck_goal, neck_o, blend)
	mesh_sk.force_update_bone_child_transform(mn)
	var head_o: Vector3 = JointWorldRes.engine_bone_tip_world(mesh_sk, mn)
	_aim_mesh_bone_at(mesh_sk, "Skeleton_neck_joint_2", head_goal, head_o, blend)
	mesh_sk.force_update_bone_child_transform(mh)
	const TARGET_HEAD_PITCH: float = -45.0
	for _i in 2:
		var pitch: float = _mesh_head_pitch_deg(mesh_sk)
		var err: float = TARGET_HEAD_PITCH - pitch
		if absf(err) < 5.0:
			break
		var axis_basis := _mesh_parent_global_basis(mesh_sk, mh)
		var axis: Vector3 = axis_basis.x.normalized()
		if axis.length_squared() < 1e-8:
			break
		var step: float = clampf(deg_to_rad(err) * 0.38 * blend, -0.12, 0.12)
		var cur := mesh_sk.get_bone_pose_rotation(mh)
		mesh_sk.set_bone_pose_rotation(mh, Quaternion(axis, step) * cur)
		mesh_sk.force_update_bone_child_transform(mh)


static func _apply_mesh_torso_crouch_pitch(pose_sk: Skeleton3D, mesh_sk: Skeleton3D, blend: float) -> void:
	if not _pose_crouch_stance(pose_sk):
		return
	_reapply_mesh_upper_body_from_pose(pose_sk, mesh_sk, blend)
	_realign_mesh_crouch_head_upright(pose_sk, mesh_sk, blend)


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