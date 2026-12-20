extends Node
## Production PoseBus orthographic sheet: seated/raise × pose sk (cyan) | mesh display sk (tan).

const Fixtures = preload("res://tests/pose_movement_fixtures.gd")
const JW = preload("res://scripts/pose/pose_joint_world.gd")

const PANEL := Vector2i(640, 900)
const POSE_BONES: PackedStringArray = [
	"spine", "neck", "head",
	"left_upper_arm", "left_forearm", "right_upper_arm", "right_forearm",
	"left_upper_leg", "left_lower_leg", "right_upper_leg", "right_lower_leg",
]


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
			pts.append(JW.engine_bone_origin_world(sk, i))
			pts.append(JW.engine_bone_tip_world(sk, i))
	if pts.is_empty():
		return AABB(Vector3(-0.5, 0.45, -0.2), Vector3(1.0, 1.2, 0.5))
	var mn: Vector3 = pts[0]
	var mx: Vector3 = pts[0]
	for p in pts:
		mn = mn.min(p)
		mx = mx.max(p)
	return AABB(mn, mx - mn)


func _project(cam: Camera3D, world: Vector3, origin: Vector2i) -> Vector2:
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
		origin.x + int((nx * 0.5 + 0.5) * float(PANEL.x - 1)),
		origin.y + int((-ny * 0.5 + 0.5) * float(PANEL.y - 1))
	)


func _mesh_bones(sk: Skeleton3D) -> Array[String]:
	var out: Array[String] = []
	for i in range(sk.get_bone_count()):
		var n: String = sk.get_bone_name(i)
		if n.begins_with("Skeleton_") or n.begins_with("leg_") or n.begins_with("torso_"):
			out.append(n)
	return out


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


func _paint(sheet: Image, vis, pose_only: bool, origin: Vector2i, cam: Camera3D) -> void:
	for x in range(origin.x, origin.x + PANEL.x):
		for y in range(origin.y, origin.y + PANEL.y):
			sheet.set_pixel(x, y, Color(0.09, 0.1, 0.13))
	var sk: Skeleton3D = vis.get_pose_skeleton() if pose_only else vis.get_display_skeleton()
	if sk == null:
		return
	JW.flush_skeleton(sk)
	var col := Color(0.18, 0.88, 1.0) if pose_only else Color(0.94, 0.78, 0.5)
	var bones: Array = POSE_BONES if pose_only else _mesh_bones(sk)
	for bone in bones:
		var bid := sk.find_bone(bone)
		if bid < 0:
			continue
		var a: Vector3 = JW.engine_bone_origin_world(sk, bid)
		var b: Vector3 = JW.engine_bone_tip_world(sk, bid)
		_line(sheet, _project(cam, a, origin), _project(cam, b, origin), col, 5)


func _run(cal_lm: Dictionary, pose_raise: Dictionary) -> String:
	print("FRAMEBUFFER_BLANK_ON_VM: using orthographic production-path rig (no shaded glTF)")
	var rig: Node3D = load("res://scenes/characters/rig_debug_avatar.tscn").instantiate()
	var vis = rig.get_node("HumanoidVisual")
	vis.show_landmark_debug = false
	get_tree().root.call_deferred("add_child", rig)
	await _tick(50)
	var cam: Camera3D = rig.get_node("RigCamera")
	cam.current = true
	var bus: Node = get_node("/root/PoseBus")
	var driver = vis.get_pose_rig_driver()
	if driver == null:
		return "pose rig driver missing"
	bus.last_seq = -1
	var seq: int = await _stream(bus, cal_lm, 22, 1)
	if not driver.calibrate_from_last():
		return "calibrate failed"
	seq = await _stream(bus, cal_lm, 70, seq)
	await _tick(12)
	var sheet := Image.create(PANEL.x * 4, PANEL.y, false, Image.FORMAT_RGB8)
	sheet.fill(Color(0.07, 0.08, 0.1))
	_paint(sheet, vis, true, Vector2i(0, 0), cam)
	_paint(sheet, vis, false, Vector2i(PANEL.x, 0), cam)
	seq = await _stream(bus, pose_raise, 90, seq)
	await _tick(8)
	_paint(sheet, vis, true, Vector2i(PANEL.x * 2, 0), cam)
	_paint(sheet, vis, false, Vector2i(PANEL.x * 3, 0), cam)
	var peak := 0.0
	for x in range(0, sheet.get_width(), 30):
		for y in range(0, sheet.get_height(), 30):
			peak = maxf(peak, sheet.get_pixel(x, y).r)
	if peak < 0.2:
		return "orthographic composite empty"
	var out_path := OS.get_environment("RETARGET_COMPARISON_OUT")
	if out_path.is_empty():
		out_path = "/cursor/stores/bc-a106cabc-ff0c-40d0-a75a-eadf406309f1/media/retarget-comparison.png"
	if sheet.save_png(out_path) != OK:
		return "save_png failed"
	print("saved %s bytes=%d orthographic_pose_vs_mesh_sk" % [out_path, FileAccess.get_file_as_bytes(out_path).size()])
	rig.queue_free()
	return ""