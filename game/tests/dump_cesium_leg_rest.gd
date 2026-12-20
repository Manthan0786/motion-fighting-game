extends SceneTree

const JW = preload("res://scripts/pose/pose_joint_world.gd")
const Ret = preload("res://scripts/characters/humanoid_bone_retarget.gd")

func _initialize() -> void:
	var root_n := Node3D.new()
	root.add_child(root_n)
	var glb: PackedScene = load("res://assets/characters/cesium_man.glb")
	var inst := glb.instantiate()
	root_n.add_child(inst)
	await process_frame
	var sk: Skeleton3D = _find_sk(inst)
	if sk == null:
		print("no skeleton")
		quit(1)
		return
	var leg_bones: PackedStringArray = [
		"Skeleton_torso_joint_1", "torso_joint_3",
		"leg_joint_L_1", "leg_joint_L_2", "leg_joint_L_3",
		"leg_joint_R_1", "leg_joint_R_2", "leg_joint_R_3",
	]
	print("=== bone rest (origin in parent, length) ===")
	for bn in leg_bones:
		var id := sk.find_bone(bn)
		if id < 0:
			print("%s MISSING" % bn)
			continue
		var rest: Transform3D = sk.get_bone_rest(id)
		var parent := sk.get_bone_name(sk.get_bone_parent(id))
		print(
			"%s parent=%s rest_origin=%s len=%.4f"
			% [bn, parent, rest.origin, rest.origin.length()]
		)
	Ret.apply_mesh_idle(sk)
	for mid in range(sk.get_bone_count()):
		sk.force_update_bone_child_transform(mid)
	JW.flush_skeleton(sk)
	print("=== after mesh_idle: engine world pivots ===")
	for bn in ["leg_joint_L_1", "leg_joint_L_2", "leg_joint_R_1", "leg_joint_R_2"]:
		var id := sk.find_bone(bn)
		var o := JW.engine_bone_origin_world(sk, id)
		var t := JW.engine_bone_tip_world(sk, id)
		print("%s origin=%s tip=%s" % [bn, o, t])
	quit(0)


func _find_sk(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _find_sk(c)
		if r:
			return r
	return null