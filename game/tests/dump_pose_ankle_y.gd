extends SceneTree

const Fixtures = preload("res://tests/pose_movement_fixtures.gd")
const JW = preload("res://scripts/pose/pose_joint_world.gd")

func _initialize() -> void:
	await process_frame
	var vis = load("res://scenes/characters/rig_debug_avatar.tscn").instantiate()
	root.add_child(vis)
	for _i in 50:
		await process_frame
	var bus = root.get_node("PoseBus")
	var driver = vis.get_node("HumanoidVisual").get_pose_rig_driver()
	var cal = Fixtures.standing_neutral()
	var pkt = Fixtures.packet_from_landmarks(cal)
	for _i in 25:
		bus.accept_packet(pkt, Time.get_ticks_usec() * 1000, 5000.0)
		await process_frame
	driver.calibrate_from_last()
	for _i in 70:
		bus.accept_packet(pkt, Time.get_ticks_usec() * 1000, 5000.0)
		await process_frame
	var psk: Skeleton3D = vis.get_node("HumanoidVisual").get_pose_skeleton()
	JW.flush_skeleton(psk)
	var ll := psk.find_bone("left_lower_leg")
	var rl := psk.find_bone("right_lower_leg")
	print(
		"pose_ankle_y L=%.4f R=%.4f"
		% [
			JW.engine_bone_tip_world(psk, ll).y,
			JW.engine_bone_tip_world(psk, rl).y,
		]
	)
	quit(0)