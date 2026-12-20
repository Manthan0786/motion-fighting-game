extends SceneTree

const Fixtures = preload("res://tests/pose_movement_fixtures.gd")
const JW = preload("res://scripts/pose/pose_joint_world.gd")


func _tick(n: int) -> void:
	for _i in n:
		Engine.get_main_loop().process(0.016)


func _capture_subtree(node: Node3D) -> Image:
	var vp := SubViewport.new()
	vp.size = Vector2i(640, 900)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var world := Node3D.new()
	var cam := Camera3D.new()
	cam.position = Vector3(0.2, 1.32, 2.4)
	cam.look_at_from_position(cam.position, Vector3(0.45, 1.18, 0), Vector3.UP)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-38, 24, 0)
	world.add_child(node.duplicate())
	world.add_child(cam)
	world.add_child(light)
	vp.add_child(world)
	root.add_child(vp)
	_tick(8)
	var tex := vp.get_texture()
	var img: Image = tex.get_image() if tex != null else Image.create(640, 900, false, Image.FORMAT_RGB8)
	root.remove_child(vp)
	vp.queue_free()
	return img


func _stream(bus: Node, driver, lm: Dictionary, frames: int, seq_start: int) -> int:
	var seq := seq_start
	for _i in frames:
		var p = Fixtures.packet_from_landmarks(lm)
		p.seq = seq
		seq += 1
		bus.accept_packet(p, Time.get_ticks_usec() * 1000, 5000.0)
		_tick(1)
	return seq


func _initialize() -> void:
	var seated := Fixtures.upright_seated_hands_down()
	var raise_lm := Fixtures.raise_left_shoulder(seated)
	var rig: Node3D = load("res://scenes/characters/rig_debug_avatar.tscn").instantiate()
	rig.get_node("HumanoidVisual").show_landmark_debug = true
	root.add_child(rig)
	_tick(25)
	var bus := root.get_node("PoseBus")
	var vis = rig.get_node("HumanoidVisual")
	var driver = vis.get_pose_rig_driver()
	bus.last_seq = -1
	var seq := _stream(bus, driver, seated, 24, 1)
	if not driver.calibrate_from_last():
		push_error("calibrate failed")
		quit(1)
	seq = _stream(bus, driver, seated, 24, seq)
	var img_neutral := _capture_subtree(rig)
	seq = _stream(bus, driver, raise_lm, 70, seq)
	JW.flush_skeleton(vis.get_display_skeleton())
	var mesh_sk: Skeleton3D = vis.get_display_skeleton()
	var mid := mesh_sk.find_bone("Skeleton_arm_joint_L__4_")
	var el := JW.engine_bone_tip_world(mesh_sk, mid)
	var sh := JW.engine_bone_origin_world(mesh_sk, mid)
	if el.y <= sh.y + 0.02:
		push_error("mesh elbow not raised (elY=%.3f shY=%.3f)" % [el.y, sh.y])
		quit(1)
	var img_raise := _capture_subtree(rig)
	var out_path := OS.get_environment("RETARGET_COMPARISON_OUT")
	if out_path.is_empty():
		out_path = "/cursor/stores/bc-a106cabc-ff0c-40d0-a75a-eadf406309f1/media/retarget-comparison.png"
	var sheet := Image.create(1280, 900, false, Image.FORMAT_RGB8)
	sheet.fill(Color(0.09, 0.1, 0.13))
	sheet.blit_rect(img_neutral, Rect2i(0, 0, 640, 900), Vector2i(0, 0))
	sheet.blit_rect(img_raise, Rect2i(0, 0, 640, 900), Vector2i(640, 0))
	DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
	if sheet.save_png(out_path) != OK:
		push_error("save_png failed")
		quit(1)
	print("retarget comparison saved: ", out_path, " mesh_raise_dY=", el.y - sh.y)
	quit(0)