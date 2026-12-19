extends RefCounted
class_name HumanoidBoneRetarget
## Maps PoseBoneMap logical bone names → CesiumMan skeleton joints.

const MODEL_TO_POSE: Dictionary = {
	"torso_joint_3": "spine",
	"Skeleton_neck_joint_1": "neck",
	"Skeleton_neck_joint_2": "neck",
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
	for pose_name in PoseBoneMap.DIRECTION_BONES.keys():
		var mesh_name := display_bone_for_pose(pose_name)
		if mesh_name.is_empty():
			continue
		var pid := pose_sk.find_bone(pose_name)
		var mid := mesh_sk.find_bone(mesh_name)
		if pid < 0 or mid < 0:
			continue
		var rest_q := mesh_sk.get_bone_rest(mid).basis.get_rotation_quaternion()
		var tracked_q := pose_sk.get_bone_pose_rotation(pid)
		var idle_e: Vector3 = MESH_IDLE_OFFSET.get(mesh_name, Vector3.ZERO)
		var idle_q := rest_q * Quaternion.from_euler(idle_e)
		var posed: Quaternion = idle_q.slerp(tracked_q, blend)
		if blend >= 0.99:
			mesh_sk.set_bone_pose_rotation(mid, posed)
		else:
			var max_twist := (
				DISPLAY_ARM_TWIST_DEG if pose_name.contains("arm") or pose_name.contains("forearm")
				else DISPLAY_MAX_TWIST_DEG
			)
			mesh_sk.set_bone_pose_rotation(mid, _clamp_twist_from_idle(idle_q, posed, max_twist))
	var head_id := pose_sk.find_bone("head")
	var neck_mesh := mesh_sk.find_bone("Skeleton_neck_joint_2")
	if head_id >= 0 and neck_mesh >= 0:
		var head_q := pose_sk.get_bone_pose_rotation(head_id)
		var neck_q := pose_sk.get_bone_pose_rotation(pose_sk.find_bone("neck"))
		var merged := neck_q.slerp(head_q, 0.35)
		var rest_n := mesh_sk.get_bone_rest(neck_mesh).basis.get_rotation_quaternion()
		var idle_n := rest_n * Quaternion.from_euler(MESH_IDLE_OFFSET.get("Skeleton_neck_joint_2", Vector3.ZERO))
		var posed_n: Quaternion = idle_n.slerp(merged, blend)
		mesh_sk.set_bone_pose_rotation(neck_mesh, _clamp_twist_from_idle(idle_n, posed_n, DISPLAY_MAX_TWIST_DEG))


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