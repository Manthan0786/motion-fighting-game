extends SceneTree

const Visual = preload("res://scripts/characters/fighter_humanoid_visual.gd")
const Stature = preload("res://scripts/pose/pose_stature.gd")
const JointWorld = preload("res://scripts/pose/pose_joint_world.gd")
const Retarget = preload("res://scripts/characters/humanoid_bone_retarget.gd")


func _standing() -> Dictionary:
	return Stature.enrich_landmarks({
		"root": Vector3(0, 0.92, 0),
		"spine": Vector3(0, 1.26, 0),
		"center_shoulder": Vector3(0, 1.36, 0),
		"head": Vector3(0, 1.58, 0),
		"left_shoulder": Vector3(-0.22, 1.34, 0),
		"right_shoulder": Vector3(0.22, 1.34, 0),
		"left_elbow": Vector3(-0.26, 1.12, 0),
		"right_elbow": Vector3(0.26, 1.12, 0),
		"left_wrist": Vector3(-0.24, 0.98, 0),
		"right_wrist": Vector3(0.24, 0.98, 0),
		"left_hip": Vector3(-0.1, 0.92, 0),
		"right_hip": Vector3(0.1, 0.92, 0),
		"left_knee": Vector3(-0.1, 0.52, 0),
		"right_knee": Vector3(0.1, 0.52, 0),
		"left_ankle": Vector3(-0.1, 0.08, 0),
		"right_ankle": Vector3(0.1, 0.08, 0),
	})


func _raise(base: Dictionary) -> Dictionary:
	var p := base.duplicate(true)
	p["left_elbow"] = (p["left_elbow"] as Vector3) + Vector3(0, 0.38, 0)
	p["left_wrist"] = (p["left_wrist"] as Vector3) + Vector3(0, 0.34, 0)
	return p


func _tick(n: int) -> void:
	var loop := Engine.get_main_loop()
	for _i in n:
		if loop != null:
			loop.process(0.016)


func _capture_viewport(visual: Node3D) -> Image:
	var vp := SubViewport.new()
	vp.size = Vector2i(640, 900)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var world := Node3D.new()
	var cam := Camera3D.new()
	cam.position = Vector3(0.15, 1.35, 2.35)
	cam.look_at_from_position(cam.position, Vector3(0.4, 1.15, 0), Vector3.UP)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-42, 30, 0)
	var dup: Node3D = visual.duplicate() as Node3D
	world.add_child(dup)
	world.add_child(cam)
	world.add_child(light)
	vp.add_child(world)
	root.add_child(vp)
	_tick(6)
	var tex := vp.get_texture()
	var img: Image = tex.get_image() if tex != null else Image.create(640, 900, false, Image.FORMAT_RGB8)
	root.remove_child(vp)
	vp.queue_free()
	return img


func _prep_visual(cal: Dictionary, posed: Dictionary) -> Visual:
	var vis := Visual.new()
	vis.enable_pose_rig = true
	vis.show_landmark_debug = false
	root.add_child(vis)
	vis._ready()
	var driver = vis.get_pose_rig_driver()
	driver.debug_calibrate_landmarks(cal)
	driver.debug_apply_landmarks(posed, 1.0)
	Retarget.apply_pose_to_display(vis.get_pose_skeleton(), vis.get_display_skeleton(), 1.0)
	return vis


func _initialize() -> void:
	var neutral := _standing()
	var raise_p := _raise(neutral)
	var neutral_vis := _prep_visual(neutral, neutral)
	var raise_vis := _prep_visual(neutral, raise_p)
	var sk2 := raise_vis.get_pose_skeleton()
	var sh := JointWorld.bone_origin(sk2, "left_upper_arm")
	var el := JointWorld.bone_tip(sk2, "left_upper_arm")
	if el.y <= sh.y + 0.01:
		push_error("comparison pose failed elbow-above-shoulder check")
		quit(1)
	var out_path := OS.get_environment("RETARGET_COMPARISON_OUT")
	if out_path.is_empty():
		out_path = "/cursor/stores/bc-a106cabc-ff0c-40d0-a75a-eadf406309f1/media/retarget-comparison.png"
	var img_l := _capture_viewport(neutral_vis)
	var img_r := _capture_viewport(raise_vis)
	var sheet := Image.create(1280, 900, false, Image.FORMAT_RGB8)
	sheet.fill(Color(0.12, 0.13, 0.16))
	sheet.blit_rect(img_l, Rect2i(0, 0, 640, 900), Vector2i(0, 0))
	sheet.blit_rect(img_r, Rect2i(0, 0, 640, 900), Vector2i(640, 0))
	DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
	var err := sheet.save_png(out_path)
	if err != OK:
		push_error("save_png failed %s" % err)
		quit(1)
	print("retarget comparison saved: ", out_path)
	quit(0)