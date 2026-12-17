extends RefCounted
class_name HumanoidBoneRetarget
## Maps PoseBoneMap logical bone names → CesiumMan skeleton joints.

const MODEL_TO_POSE: Dictionary = {
	"torso_joint_3": "spine",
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

static func display_bone_for_pose(pose_bone: String) -> String:
	for mesh_bone in MODEL_TO_POSE.keys():
		if MODEL_TO_POSE[mesh_bone] == pose_bone and not mesh_bone.contains("#"):
			return mesh_bone
	return ""


static func apply_pose_to_display(pose_sk: Skeleton3D, mesh_sk: Skeleton3D) -> void:
	if pose_sk == null or mesh_sk == null:
		return
	for pose_name in PoseBoneMap.DIRECTION_BONES.keys():
		var mesh_name := display_bone_for_pose(pose_name)
		if mesh_name.is_empty():
			continue
		var pid := pose_sk.find_bone(pose_name)
		var mid := mesh_sk.find_bone(mesh_name)
		if pid < 0 or mid < 0:
			continue
		mesh_sk.set_bone_pose_rotation(mid, pose_sk.get_bone_pose_rotation(pid))
	# Head shares neck joint on this mesh — apply head rotation again for clearer look-up.
	var head_id := pose_sk.find_bone("head")
	var neck_mesh := mesh_sk.find_bone("Skeleton_neck_joint_2")
	if head_id >= 0 and neck_mesh >= 0:
		var head_q := pose_sk.get_bone_pose_rotation(head_id)
		var neck_q := pose_sk.get_bone_pose_rotation(pose_sk.find_bone("neck"))
		mesh_sk.set_bone_pose_rotation(neck_mesh, neck_q.slerp(head_q, 0.35))