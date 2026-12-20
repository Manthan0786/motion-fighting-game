extends Node
## One orthographic mesh front-view frame per process (FRAME_ONLY + probe-equivalent stream).

const Fixtures = preload("res://tests/pose_movement_fixtures.gd")
const JW = preload("res://scripts/pose/pose_joint_world.gd")
const Stature = preload("res://scripts/pose/pose_stature.gd")
const Retarget = preload("res://scripts/characters/humanoid_bone_retarget.gd")

const PANEL := Vector2i(640, 900)

const FRAMES: Array[Dictionary] = [
	{"name": "seated_hands_down", "cal": "seated", "pose_fn": "", "file": "seated_hands_down.png"},
	{"name": "standing", "cal": "stand", "pose_fn": "", "file": "standing.png"},
	{"name": "crouch", "cal": "stand", "pose_fn": "crouch", "file": "crouch.png"},
	{"name": "lift_left", "cal": "stand", "pose_fn": "lift_left", "file": "lift_left.png"},
	{"name": "lift_right", "cal": "stand", "pose_fn": "lift_right", "file": "lift_right.png"},
]

var _seq: int = 1


func _ready() -> void:
	print("FRAMEBUFFER_BLANK_ON_VM: orthographic mesh rig lines (production path)")
	var only := OS.get_environment("FRAME_ONLY")
	var out_dir := OS.get_environment("RETARGET_FRAMES_DIR")
	if out_dir.is_empty():
		out_dir = (
			"/cursor/stores/bc-a106cabc-ff0c-40d0-a75a-eadf406309f1/internal/retarget-frames"
		)
	DirAccess.make_dir_recursive_absolute(out_dir)
	Retarget.reset_standing_leg_cache()
	for spec in FRAMES:
		if not only.is_empty() and spec["name"] != only:
			continue
		var err := await _render_one(spec, out_dir)
		if not err.is_empty():
			push_error("%s: %s" % [spec["name"], err])
			get_tree().quit(1)
			return
	get_tree().quit(0)


func _cal_lm(key: String) -> Dictionary:
	return Fixtures.standing_neutral() if key == "stand" else Fixtures.upright_seated_hands_down()


func _pose_lm(key: String, cal_lm: Dictionary) -> Dictionary:
	match key:
		"": return cal_lm.duplicate(true)
		"crouch": return Fixtures.crouch_standing(cal_lm)
		"lift_left": return Fixtures.lift_left_leg(cal_lm)
		"lift_right": return Fixtures.lift_right_leg(cal_lm)
		_: return cal_lm.duplicate(true)


func _mesh_bones(sk: Skeleton3D) -> Array[String]:
	var out: Array[String] = []
	for i in range(sk.get_bone_count()):
		var n: String = sk.get_bone_name(i)
		if n.begins_with("Skeleton_") or n.begins_with("leg_") or n.begins_with("torso_"):
			out.append(n)
	return out


func _project(cam: Camera3D, world: Vector3) -> Vector2:
	var local: Vector3 = cam.global_transform.affine_inverse() * world
	if local.z >= -0.04:
		return Vector2(-1000, -1000)
	var depth: float = -local.z
	var fov_rad: float = deg_to_rad(cam.fov)
	var h_half: float = tan(fov_rad * 0.5)
	var w_half: float = h_half * (float(PANEL.x) / float(PANEL.y))
	var nx: float = local.x / (depth * w_half)
	var ny: float = local.y / (depth * h_half)
	return Vector2(
		int((nx * 0.5 + 0.5) * float(PANEL.x - 1)),
		int((-ny * 0.5 + 0.5) * float(PANEL.y - 1))
	)


func _line(img: Image, a: Vector2, b: Vector2, col: Color, w: int) -> void:
	if a.x < -500:
		return
	var steps: int = int(maxf(2.0, a.distance_to(b)))
	for i in range(steps + 1):
		var p: Vector2 = a.lerp(b, float(i) / float(steps))
		for dx in range(-w, w + 1):
			for dy in range(-w, w + 1):
				var x2: int = int(p.x) + dx
				var y2: int = int(p.y) + dy
				if x2 >= 0 and y2 >= 0 and x2 < img.get_width() and y2 < img.get_height():
					img.set_pixel(x2, y2, col)


func _paint_mesh(img: Image, vis, cam: Camera3D) -> void:
	img.fill(Color(0.09, 0.1, 0.13))
	var sk: Skeleton3D = vis.get_display_skeleton()
	if sk == null:
		return
	JW.flush_skeleton(sk)
	var col := Color(0.94, 0.78, 0.5)
	for bone in _mesh_bones(sk):
		var bid := sk.find_bone(bone)
		if bid < 0:
			continue
		var a: Vector3 = JW.engine_bone_origin_world(sk, bid)
		var b: Vector3 = JW.engine_bone_tip_world(sk, bid)
		_line(img, _project(cam, a), _project(cam, b), col, 5)


func _pkt(lm: Dictionary):
	var p = Fixtures.packet_from_landmarks(lm)
	p.seq = _seq
	_seq += 1
	return p


func _force_full(lm: Dictionary) -> bool:
	return Stature.tracking_profile(Stature.enrich_landmarks(lm)).get("mode", "") == "full"


func _sync_display(vis) -> void:
	var psk: Skeleton3D = vis.get_pose_skeleton()
	var msk: Skeleton3D = vis.get_display_skeleton()
	if psk == null or msk == null:
		return
	Retarget.apply_pose_to_display(psk, msk, 1.0)
	vis._display_blend = 1.0


func _tick(bus: Node, lm: Dictionary, vis, force_full: bool) -> void:
	bus.accept_packet(_pkt(lm), Time.get_ticks_usec() * 1000, 5000.0)
	var driver = vis.get_pose_rig_driver()
	if driver != null:
		driver._track_blend = 1.0
		if driver.is_probe_stream_override():
			driver.debug_apply_landmarks(
				Stature.enrich_landmarks(lm.duplicate(true)), 1.0, force_full
			)
	await get_tree().process_frame
	if vis != null:
		_sync_display(vis)


func _render_one(spec: Dictionary, out_dir: String) -> String:
	var bus: Node = get_node("/root/PoseBus")
	bus.last_seq = -1
	bus.last_packet = null
	bus.packets_accepted = 0
	bus.last_receive_time_ns = 0
	_seq += 11
	var rig: Node3D = load("res://scenes/characters/rig_debug_avatar.tscn").instantiate()
	get_tree().root.call_deferred("add_child", rig)
	for _i in 42:
		await get_tree().process_frame
	var vis = rig.get_node("HumanoidVisual")
	vis.show_landmark_debug = false
	var driver = vis.get_pose_rig_driver()
	if driver == null:
		rig.queue_free()
		return "pose rig driver missing"
	var cam: Camera3D = rig.get_node("RigCamera")
	cam.current = true
	if bus.has_method("set_mirror_tracking"):
		bus.set_mirror_tracking(true)
	driver.set_probe_stream_override(true)
	driver._track_blend = 1.0
	vis._display_blend = 1.0
	var cal_lm := _cal_lm(spec["cal"])
	for _i in 22:
		await _tick(bus, cal_lm, vis, _force_full(cal_lm))
	if not driver.calibrate_from_last():
		rig.queue_free()
		return "calibrate failed"
	for _i in 70:
		await _tick(bus, cal_lm, vis, _force_full(cal_lm))
	for _i in 30:
		await get_tree().process_frame
	var pose_lm := _pose_lm(spec["pose_fn"], cal_lm)
	for _i in 82:
		await _tick(bus, pose_lm, vis, _force_full(pose_lm))
	for _i in 8:
		await get_tree().process_frame
	_sync_display(vis)
	var img := Image.create(PANEL.x, PANEL.y, false, Image.FORMAT_RGB8)
	_paint_mesh(img, vis, cam)
	var peak := 0.0
	for x in range(0, img.get_width(), 24):
		for y in range(0, img.get_height(), 24):
			peak = maxf(peak, img.get_pixel(x, y).r)
	if peak < 0.2:
		rig.queue_free()
		return "orthographic frame empty (peak=%.3f)" % peak
	var path := out_dir.path_join(spec["file"])
	if img.save_png(path) != OK:
		rig.queue_free()
		return "save_png failed"
	print("saved %s bytes=%d" % [path, FileAccess.get_file_as_bytes(path).size()])
	driver.set_probe_stream_override(false)
	rig.queue_free()
	return ""