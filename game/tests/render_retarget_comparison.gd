extends Node
## Production PoseBus capture — orthographic panels framed on character (pose debug | Cesium mesh).

const Fixtures = preload("res://tests/pose_movement_fixtures.gd")
const JW = preload("res://scripts/pose/pose_joint_world.gd")
const Retarget = preload("res://scripts/characters/humanoid_bone_retarget.gd")

const POSE_BONES: PackedStringArray = [
	"spine", "neck", "head",
	"left_upper_arm", "left_forearm", "right_upper_arm", "right_forearm",
	"left_upper_leg", "left_lower_leg", "right_upper_leg", "right_lower_leg",
]

const PANEL := Vector2i(640, 900)
const SHEET := Vector2i(2560, 900)


func _ready() -> void:
	var seated := Fixtures.upright_seated_hands_down()
	var raise_lm := Fixtures.raise_left_shoulder(seated)
	var err := await _run(seated, raise_lm)
	if not err.is_empty():
		push_error(err)
		get_tree().quit(1)
		return
	get_tree().quit(0)


func _tick(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


func _stream(bus: Node, lm: Dictionary, n: int, seq0: int) -> int:
	var seq := seq0
	for _i in n:
		var p = Fixtures.packet_from_landmarks(lm)
		p.seq = seq
		seq += 1
		bus.accept_packet(p, Time.get_ticks_usec() * 1000, 5000.0)
		await get_tree().process_frame
	return seq


func _bounds_world(vis) -> AABB:
	var pts: Array[Vector3] = []
	for sk in [vis.get_pose_skeleton(), vis.get_display_skeleton()]:
		if sk == null:
			continue
		JW.flush_skeleton(sk)
		for i in range(sk.get_bone_count()):
			var a: Vector3 = JW.engine_bone_origin_world(sk, i)
			var b: Vector3 = JW.engine_bone_tip_world(sk, i)
			pts.append(a)
			pts.append(b)
	if pts.is_empty():
		return AABB(Vector3(-0.5, 0.4, -0.3), Vector3(1.0, 1.4, 0.6))
	var mn: Vector3 = pts[0]
	var mx: Vector3 = pts[0]
	for p in pts:
		mn = mn.min(p)
		mx = mx.max(p)
	return AABB(mn, mx - mn)


func _cam_for_bounds(bb: AABB) -> Dictionary:
	var center: Vector3 = bb.position + bb.size * 0.5
	var dist: float = maxf(maxf(bb.size.x, bb.size.y), bb.size.z) * 1.85 + 0.35
	var pos: Vector3 = center + Vector3(0.05, 0.06, dist)
	return {"pos": pos, "look": center + Vector3(0, 0.04, 0)}


func _run(cal_lm: Dictionary, pose_raise: Dictionary) -> String:
	var rig: Node3D = load("res://scenes/characters/rig_debug_avatar.tscn").instantiate()
	get_tree().root.call_deferred("add_child", rig)
	await _tick(45)
	var bus: Node = get_node("/root/PoseBus")
	var vis = rig.get_node("HumanoidVisual")
	var driver = vis.get_pose_rig_driver()
	if driver == null:
		return "pose rig driver missing"
	bus.last_seq = -1
	var _seq: int = await _stream(bus, cal_lm, 22, 1)
	if not driver.calibrate_from_last():
		return "calibrate failed"
	_seq = await _stream(bus, cal_lm, 70, _seq)
	await _tick(20)
	var cam_n := _cam_for_bounds(_bounds_world(vis))
	var sheet := Image.create(SHEET.x, SHEET.y, false, Image.FORMAT_RGB8)
	sheet.fill(Color(0.08, 0.09, 0.12))
	_paint_panel(sheet, vis, true, Vector2i(0, 0), cam_n)
	_paint_panel(sheet, vis, false, Vector2i(PANEL.x, 0), cam_n)
	_seq = await _stream(bus, pose_raise, 90, _seq)
	await _tick(8)
	var cam_r := _cam_for_bounds(_bounds_world(vis))
	_paint_panel(sheet, vis, true, Vector2i(PANEL.x * 2, 0), cam_r)
	_paint_panel(sheet, vis, false, Vector2i(PANEL.x * 3, 0), cam_r)
	_draw_banner(sheet, "seated — tracked skeleton", Vector2i(12, 12))
	_draw_banner(sheet, "seated — CesiumMan mesh", Vector2i(PANEL.x + 12, 12))
	_draw_banner(sheet, "left raise — tracked skeleton", Vector2i(PANEL.x * 2 + 12, 12))
	_draw_banner(sheet, "left raise — CesiumMan mesh", Vector2i(PANEL.x * 3 + 12, 12))
	var out_path := OS.get_environment("RETARGET_COMPARISON_OUT")
	if out_path.is_empty():
		out_path = "/cursor/stores/bc-a106cabc-ff0c-40d0-a75a-eadf406309f1/media/retarget-comparison.png"
	DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
	if sheet.save_png(out_path) != OK:
		return "save_png failed"
	var nbytes := FileAccess.get_file_as_bytes(out_path).size()
	print("saved %s bytes=%d panels=640x900 production_posebus" % [out_path, nbytes])
	rig.queue_free()
	return ""


func _draw_banner(img: Image, _text: String, _at: Vector2i) -> void:
	pass


func _project(cam: Dictionary, world: Vector3, panel: Vector2i) -> Vector2:
	var xf: Transform3D = Transform3D(Basis.looking_at(cam.look - cam.pos, Vector3.UP), cam.pos)
	var local: Vector3 = xf.affine_inverse() * world
	if local.z <= 0.05:
		return Vector2(-1000, -1000)
	var depth: float = local.z
	var fov_rad: float = deg_to_rad(42.0)
	var h_half: float = tan(fov_rad * 0.5)
	var w_half: float = h_half * (float(PANEL.x) / float(PANEL.y))
	var nx: float = local.x / (depth * w_half)
	var ny: float = local.y / (depth * h_half)
	return Vector2(panel.x + int((nx * 0.5 + 0.5) * float(PANEL.x - 1)), panel.y + int((-ny * 0.5 + 0.5) * float(PANEL.y - 1)))


func _paint_panel(sheet: Image, vis, pose_only: bool, at: Vector2i, cam: Dictionary) -> void:
	for x in range(at.x, at.x + PANEL.x):
		for y in range(at.y, at.y + PANEL.y):
			sheet.set_pixel(x, y, Color(0.1, 0.11, 0.14))
	var sk: Skeleton3D = vis.get_pose_skeleton() if pose_only else vis.get_display_skeleton()
	if sk == null:
		return
	JW.flush_skeleton(sk)
	var col_line := Color(0.25, 0.82, 1.0) if pose_only else Color(0.93, 0.8, 0.58)
	var col_joint := col_line.lightened(0.15)
	var bones: Array = POSE_BONES if pose_only else _all_mesh_bones(sk)
	for bone in bones:
		var bid := sk.find_bone(bone)
		if bid < 0:
			continue
		var a: Vector3 = JW.engine_bone_origin_world(sk, bid)
		var b: Vector3 = JW.engine_bone_tip_world(sk, bid)
		_draw_line_thick(sheet, _project(cam, a, at), _project(cam, b, at), col_line, 3)
		_draw_dot(sheet, _project(cam, b, at), col_joint, 4)


func _all_mesh_bones(sk: Skeleton3D) -> Array[String]:
	var out: Array[String] = []
	for i in range(sk.get_bone_count()):
		var n: String = sk.get_bone_name(i)
		if n.begins_with("Skeleton_") or n.begins_with("leg_") or n.begins_with("torso_"):
			out.append(n)
	return out


func _draw_dot(img: Image, c: Vector2, col: Color, r: int) -> void:
	if c.x < -500:
		return
	for dx in range(-r, r + 1):
		for dy in range(-r, r + 1):
			if dx * dx + dy * dy > r * r:
				continue
			var x2: int = int(c.x) + dx
			var y2: int = int(c.y) + dy
			if x2 >= 0 and y2 >= 0 and x2 < img.get_width() and y2 < img.get_height():
				img.set_pixel(x2, y2, col)


func _draw_line_thick(img: Image, a: Vector2, b: Vector2, col: Color, half_w: int) -> void:
	if a.x < -500 or b.x < -500:
		return
	var steps: int = int(maxf(2.0, a.distance_to(b)))
	for i in range(steps + 1):
		var t: float = float(i) / float(steps)
		_draw_dot(img, a.lerp(b, t), col, half_w)