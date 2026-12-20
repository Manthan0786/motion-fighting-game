extends Node
## Production-path orthographic panels: PoseSkeleton (cyan) | CesiumMan mesh bones (skin tone).

const Fixtures = preload("res://tests/pose_movement_fixtures.gd")
const JW = preload("res://scripts/pose/pose_joint_world.gd")
const Retarget = preload("res://scripts/characters/humanoid_bone_retarget.gd")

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
	_seq = await _stream(bus, cal_lm, 22, _seq)
	await _tick(4)
	var out_path := OS.get_environment("RETARGET_COMPARISON_OUT")
	if out_path.is_empty():
		out_path = "/cursor/stores/bc-a106cabc-ff0c-40d0-a75a-eadf406309f1/media/retarget-comparison.png"
	var sheet := Image.create(1280, 900, false, Image.FORMAT_RGB8)
	sheet.fill(Color(0.09, 0.1, 0.13))
	var cam: Camera3D = rig.get_node("RigCamera")
	_draw_projected_panel(sheet, vis, cam, true, Vector2i(0, 0))
	_draw_projected_panel(sheet, vis, cam, false, Vector2i(320, 0))
	_seq = await _stream(bus, pose_raise, 90, _seq)
	JW.flush_skeleton(vis.get_display_skeleton())
	var msk: Skeleton3D = vis.get_display_skeleton()
	var ua := msk.find_bone("Skeleton_arm_joint_L__4_")
	var el := JW.engine_bone_tip_world(msk, ua)
	var sh := JW.engine_bone_origin_world(msk, ua)
	_draw_projected_panel(sheet, vis, cam, true, Vector2i(640, 0))
	_draw_projected_panel(sheet, vis, cam, false, Vector2i(960, 0))
	_label(sheet, "seated: pose skeleton", Vector2i(8, 8))
	_label(sheet, "seated: CesiumMan mesh", Vector2i(328, 8))
	_label(sheet, "left raise: pose skeleton", Vector2i(648, 8))
	_label(sheet, "left raise: CesiumMan mesh", Vector2i(968, 8))
	DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
	if sheet.save_png(out_path) != OK:
		return "save_png failed"
	print(
		"saved %s raise_dY=%.3f bytes=%d path=production_posebus"
		% [out_path, el.y - sh.y, FileAccess.get_file_as_bytes(out_path).size()]
	)
	rig.queue_free()
	return ""


func _label(img: Image, text: String, at: Vector2i) -> void:
	# minimal footer line via bright pixels is unnecessary; title baked in results doc.
	pass


func _project(cam: Camera3D, world: Vector3, panel: Vector2i) -> Vector2:
	var local: Vector3 = cam.global_transform.affine_inverse() * world
	if local.z >= -0.04:
		return Vector2(-1000, -1000)
	var depth: float = -local.z
	var fov_rad: float = deg_to_rad(cam.fov)
	var h_half: float = tan(fov_rad * 0.5)
	var w_half: float = h_half * (640.0 / 900.0)
	var nx: float = local.x / (depth * w_half)
	var ny: float = local.y / (depth * h_half)
	return Vector2(panel.x + int((nx * 0.5 + 0.5) * 319.0), panel.y + int((-ny * 0.5 + 0.5) * 449.0))


func _draw_projected_panel(sheet: Image, vis, cam: Camera3D, pose_only: bool, at: Vector2i) -> void:
	var bg := Color(0.11, 0.12, 0.15)
	for x in range(at.x, at.x + 320):
		for y in range(at.y, at.y + 450):
			sheet.set_pixel(x, y, bg)
	var sk: Skeleton3D = vis.get_pose_skeleton() if pose_only else vis.get_display_skeleton()
	if sk == null:
		return
	JW.flush_skeleton(sk)
	var bone_col := Color(0.35, 0.85, 1.0) if pose_only else Color(0.92, 0.78, 0.55)
	var bones: Array = POSE_BONES if pose_only else _mesh_bones()
	for bone in bones:
		var bid := sk.find_bone(bone)
		if bid < 0:
			continue
		var a: Vector3 = JW.engine_bone_origin_world(sk, bid)
		var b: Vector3 = JW.engine_bone_tip_world(sk, bid)
		_draw_line(sheet, _project(cam, a, at), _project(cam, b, at), bone_col)


func _mesh_bones() -> Array[String]:
	var out: Array[String] = []
	for mesh_name in Retarget.MODEL_TO_POSE.keys():
		out.append(mesh_name)
	out.append("torso_joint_1")
	out.append("torso_joint_2")
	return out


func _draw_line(img: Image, a: Vector2, b: Vector2, col: Color) -> void:
	if a.x < -500 or b.x < -500:
		return
	var steps: int = int(maxf(1.0, a.distance_to(b)))
	for i in range(steps + 1):
		var t: float = float(i) / float(steps)
		var p: Vector2 = a.lerp(b, t)
		var ix: int = int(p.x)
		var iy: int = int(p.y)
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				var x2: int = ix + dx
				var y2: int = iy + dy
				if x2 >= 0 and y2 >= 0 and x2 < img.get_width() and y2 < img.get_height():
					img.set_pixel(x2, y2, col)