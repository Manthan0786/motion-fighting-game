extends SceneTree

const Fixtures = preload("res://tests/pose_movement_fixtures.gd")
const JW = preload("res://scripts/pose/pose_joint_world.gd")
const Ret = preload("res://scripts/characters/humanoid_bone_retarget.gd")

func _initialize() -> void:
	await process_frame
	var vis = load("res://scenes/characters/rig_debug_avatar.tscn").instantiate()
	root.add_child(vis)
	for _i in 50:
		await process_frame
	var bus = root.get_node("PoseBus")
	var cal = Fixtures.standing_neutral()
	var pkt = Fixtures.packet_from_landmarks(cal)
	for _i in 25:
		bus.accept_packet(pkt, Time.get_ticks_usec() * 1000, 5000.0)
		await process_frame
	vis.get_node("HumanoidVisual").get_pose_rig_driver().calibrate_from_last()
	for _i in 70:
		bus.accept_packet(pkt, Time.get_ticks_usec() * 1000, 5000.0)
		await process_frame
	var hv = vis.get_node("HumanoidVisual")
	var msk: Skeleton3D = hv.get_display_skeleton()
	var psk: Skeleton3D = hv.get_pose_skeleton()
	Ret.apply_pose_to_display(psk, msk, 1.0)
	var tid := msk.find_bone("leg_joint_R_1")
	var sid := msk.find_bone("leg_joint_R_2")
	var lid := msk.find_bone("leg_joint_L_2")
	var base_t := msk.get_bone_pose_rotation(tid)
	var base_s := msk.get_bone_pose_rotation(sid)
	var best: float = 999.0
	var best_te: Vector3 = Vector3.ZERO
	var best_se: Vector3 = Vector3.ZERO
	for tz in range(-8, 9, 2):
		for sx in range(-12, 13, 2):
			for sz in range(-12, 13, 2):
				var te := Vector3(0, 0, deg_to_rad(tz))
				var se := Vector3(deg_to_rad(sx), 0, deg_to_rad(sz))
				msk.set_bone_pose_rotation(tid, base_t * Quaternion.from_euler(te))
				msk.set_bone_pose_rotation(sid, base_s * Quaternion.from_euler(se))
				for b in [tid, sid]:
					msk.force_update_bone_child_transform(b)
				JW.flush_skeleton(msk)
				var d: float = absf(
					JW.engine_bone_tip_world(msk, lid).y - JW.engine_bone_tip_world(msk, sid).y
				)
				if d < best:
					best = d
					best_te = te
					best_se = se
	# seated cal duplicate path (upper_body)
	print(
		"standing_best_delta_y=%.4f extra_thigh_z=%.1f extra_shin=(%.1f,0,%.1f)"
		% [best, rad_to_deg(best_te.z), rad_to_deg(best_se.x), rad_to_deg(best_se.z)]
	)
	quit(0)