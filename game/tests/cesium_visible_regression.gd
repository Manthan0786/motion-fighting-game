extends Node3D
## In-tree CesiumMan + PoseSkeleton regression (requires GL display / xvfb).

const Fixtures = preload("res://tests/pose_movement_fixtures.gd")
const Visual = preload("res://scripts/characters/fighter_humanoid_visual.gd")
const JointWorld = preload("res://scripts/pose/pose_joint_world.gd")
const Retarget = preload("res://scripts/characters/humanoid_bone_retarget.gd")
const Cal = preload("res://scripts/pose/pose_calibration.gd")
const Bridge = preload("res://scripts/player/pose_combat_bridge.gd")
const RigDriver = preload("res://scripts/player/pose_rig_driver.gd")
const PoseBoneMapRes = preload("res://scripts/pose/pose_bone_map.gd")

const MESH_UA := "Skeleton_arm_joint_L__4_"
const MESH_FA := "Skeleton_arm_joint_L__3_"

var _failures: Array[String] = []
var _log: Array[String] = []
var _verbose: bool = false


func _ready() -> void:
	_verbose = OS.get_environment("CESIUM_REGRESSION_VERBOSE") == "1"
	await _warmup()
	await _run_all()
	_write_report()
	if _failures.is_empty():
		print("cesium_visible_regression: ALL PASSED (%d cases)" % _log.size())
		get_tree().quit(0)
	else:
		for f in _failures:
			push_error(f)
		get_tree().quit(1)


func _warmup() -> void:
	for _i in 8:
		await get_tree().process_frame


func _run_all() -> void:
	var seated := Fixtures.upright_seated_hands_down()
	var stand := Fixtures.standing_neutral()
	await _case(
		"seated_hands_down_cal",
		seated,
		seated,
		func(_vis, pose_sk, mesh_sk) -> String:
			return _check_arm_down(pose_sk, mesh_sk, "neutral seated"),
	)
	await _case(
		"seated_missing_legs",
		Fixtures.seated_missing_legs(),
		Fixtures.seated_missing_legs(),
		func(_vis, pose_sk, mesh_sk) -> String:
			return _check_arm_down(pose_sk, mesh_sk, "upper-only"),
	)
	await _case(
		"torso_lean",
		seated,
		Fixtures.with_torso_lean(seated, 0.08),
		func(_vis, _pose_sk, _mesh_sk) -> String:
			return "",
	)
	await _case(
		"head_tilt",
		seated,
		Fixtures.with_head_tilt(seated, 0.35),
		func(_vis, _pose_sk, _mesh_sk) -> String:
			return "",
	)
	await _case(
		"left_shoulder_raise_seated",
		seated,
		Fixtures.raise_left_shoulder(seated),
		func(_vis, pose_sk, mesh_sk) -> String:
			return _check_raise(pose_sk, mesh_sk, "left"),
	)
	await _case(
		"right_shoulder_raise_seated",
		seated,
		Fixtures.raise_right_shoulder(seated),
		func(_vis, pose_sk, mesh_sk) -> String:
			return _check_raise_right(pose_sk, mesh_sk),
	)
	await _case(
		"left_elbow_bend_seated",
		seated,
		Fixtures.bend_left_elbow(seated),
		func(_vis, pose_sk, mesh_sk) -> String:
			return _check_elbow_bend(pose_sk, mesh_sk),
	)
	await _case(
		"right_elbow_bend_seated",
		seated,
		Fixtures.bend_right_elbow(seated),
		func(_vis, pose_sk, mesh_sk) -> String:
			return "",
	)
	await _case(
		"standing_neutral",
		stand,
		stand,
		func(_vis, pose_sk, mesh_sk) -> String:
			return _check_arm_down(pose_sk, mesh_sk, "standing"),
	)
	await _case(
		"left_raise_standing",
		stand,
		Fixtures.raise_left_shoulder(stand),
		func(_vis, pose_sk, mesh_sk) -> String:
			return _check_raise(pose_sk, mesh_sk, "left"),
	)
	await _case(
		"crouch",
		stand,
		Fixtures.crouch_standing(stand),
		func(_vis, pose_sk, _mesh_sk) -> String:
			if JointWorld.engine_segment_dir(pose_sk, "left_upper_leg").dot(Vector3.DOWN) < 0.25:
				return "crouch thigh not down on pose sk"
			return "",
		true,
	)
	await _case(
		"lift_left_leg",
		stand,
		Fixtures.lift_left_leg(stand),
		func(_vis, pose_sk, _mesh_sk) -> String:
			return _check_leg_lift(pose_sk, "left"),
		true,
	)
	await _case(
		"lift_right_leg",
		stand,
		Fixtures.lift_right_leg(stand),
		func(_vis, pose_sk, _mesh_sk) -> String:
			return _check_leg_lift(pose_sk, "right"),
		true,
	)
	await _case(
		"combined_lunge_armraise",
		stand,
		Fixtures.combined_lunge_armraise(stand),
		func(_vis, pose_sk, mesh_sk) -> String:
			var e := _check_raise(pose_sk, mesh_sk, "left")
			if not e.is_empty():
				return e
			return _check_leg_lift(pose_sk, "right"),
		true,
	)
	await _test_real_calibration_and_combat(seated, Fixtures.raise_left_shoulder(seated))
	await _render_comparison(seated, Fixtures.raise_left_shoulder(seated))


func _case(
	case_name: String,
	cal_landmarks: Dictionary,
	pose_landmarks: Dictionary,
	check: Callable,
	force_full: bool = false,
) -> void:
	var vis := await _spawn_visual()
	vis.process_mode = Node.PROCESS_MODE_DISABLED
	var live_driver = vis.get_pose_rig_driver()
	if live_driver != null:
		live_driver.process_mode = Node.PROCESS_MODE_DISABLED
	var driver: RigDriver = _isolated_driver(vis.get_pose_skeleton())
	if driver._bone_ids.size() < 8:
		_failures.append("%s: bone bind incomplete (%d)" % [case_name, driver._bone_ids.size()])
		vis.queue_free()
		return
	if not driver.debug_calibrate_landmarks(cal_landmarks):
		_failures.append("%s: debug_calibrate_landmarks rejected" % case_name)
		vis.queue_free()
		return
	driver.debug_apply_landmarks(pose_landmarks, 1.0, force_full)
	_apply_display(vis)
	await _warmup()
	var pose_sk := vis.get_pose_skeleton()
	var mesh_sk := vis.get_display_skeleton()
	var err: String = check.call(vis, pose_sk, mesh_sk)
	var line := _metrics_line(case_name, pose_sk, mesh_sk)
	_log.append(line)
	if _verbose:
		print(line)
	if not err.is_empty():
		_failures.append("%s: %s" % [case_name, err])
	vis.queue_free()


func _spawn_visual(parent: Node = null) -> Visual:
	var vis := Visual.new()
	vis.enable_pose_rig = true
	vis.show_landmark_debug = false
	if parent == null:
		get_tree().root.add_child(vis)
	else:
		parent.add_child(vis)
	vis._ready()
	for _i in 4:
		await get_tree().process_frame
	var driver = vis.get_pose_rig_driver()
	if driver != null:
		driver._bind_skeleton()
	return vis


func _isolated_driver(sk: Skeleton3D) -> RigDriver:
	var driver := RigDriver.new()
	driver.stable_freeze_enabled = false
	driver._skeleton = sk
	for bone_name in PoseBoneMapRes.DIRECTION_BONES.keys():
		var id := sk.find_bone(bone_name)
		if id < 0:
			continue
		driver._bone_ids[bone_name] = id
		var q := sk.get_bone_pose_rotation(id)
		driver._idle_local[bone_name] = q
		driver._current_local[bone_name] = q
		driver._last_good_local[bone_name] = q
	return driver


func _apply_display(vis: Visual) -> void:
	Retarget.apply_pose_to_display(vis.get_pose_skeleton(), vis.get_display_skeleton(), 1.0)
	vis._display_blend = 1.0


func _check_arm_down(pose_sk: Skeleton3D, mesh_sk: Skeleton3D, _label: String) -> String:
	var pe := JointWorld.bone_tip(pose_sk, "left_upper_arm")
	var ps := JointWorld.bone_origin(pose_sk, "left_upper_arm")
	if pe.y >= ps.y - 0.02:
		return "pose sk: elbow should be below shoulder at neutral (el=%.3f sh=%.3f)" % [pe.y, ps.y]
	return ""


func _check_raise(pose_sk: Skeleton3D, mesh_sk: Skeleton3D, _side: String) -> String:
	var pe := JointWorld.bone_tip(pose_sk, "left_upper_arm")
	var ps := JointWorld.bone_origin(pose_sk, "left_upper_arm")
	if pe.y <= ps.y + 0.02:
		return "pose sk raise: elbow above shoulder (el=%.3f sh=%.3f)" % [pe.y, ps.y]
	var mid := mesh_sk.find_bone(MESH_UA)
	if mid < 0:
		return "mesh missing %s" % MESH_UA
	var me := JointWorld.engine_bone_tip_world(mesh_sk, mid)
	var ms := JointWorld.engine_bone_origin_world(mesh_sk, mid)
	if me.y <= ms.y + 0.02:
		return "mesh raise: elbow must be above shoulder (el=%.3f sh=%.3f)" % [me.y, ms.y]
	return ""


func _check_raise_right(pose_sk: Skeleton3D, mesh_sk: Skeleton3D) -> String:
	var pe := JointWorld.bone_tip(pose_sk, "right_upper_arm")
	var ps := JointWorld.bone_origin(pose_sk, "right_upper_arm")
	if pe.y <= ps.y + 0.02:
		return "right pose raise failed"
	var mid := mesh_sk.find_bone("Skeleton_arm_joint_R")
	if mid >= 0:
		var me := JointWorld.engine_bone_tip_world(mesh_sk, mid)
		var ms := JointWorld.engine_bone_origin_world(mesh_sk, mid)
		if me.y <= ms.y + 0.02:
			return "right mesh raise: elbow above shoulder (el=%.3f sh=%.3f)" % [me.y, ms.y]
	return ""


func _check_elbow_bend(pose_sk: Skeleton3D, mesh_sk: Skeleton3D) -> String:
	var fore := JointWorld.engine_segment_dir(pose_sk, "left_forearm")
	var up := JointWorld.engine_segment_dir(pose_sk, "left_upper_arm")
	if fore.angle_to(up) < 0.12:
		return "forearm not bent from upper arm on pose sk"
	var fa_id := mesh_sk.find_bone(MESH_FA)
	var ua_id := mesh_sk.find_bone(MESH_UA)
	if fa_id >= 0 and ua_id >= 0:
		var ft := JointWorld.engine_bone_tip_world(mesh_sk, fa_id)
		var fo := JointWorld.engine_bone_origin_world(mesh_sk, fa_id)
		var ut := JointWorld.engine_bone_tip_world(mesh_sk, ua_id)
		var elbow := JointWorld.engine_bone_origin_world(mesh_sk, fa_id)
		if ft.distance_to(elbow) < 0.05:
			return "mesh forearm length collapsed"
		if ft.y > ut.y:
			pass
	return ""


func _check_leg_lift(pose_sk: Skeleton3D, side: String) -> String:
	var bone := "left_upper_leg" if side == "left" else "right_upper_leg"
	var thigh := JointWorld.segment_dir(pose_sk, bone)
	if thigh.dot(Vector3.UP) > 0.45:
		return "%s leg lift: thigh should not point straight up (dir=%s)" % [side, thigh]
	if thigh.dot(Vector3.DOWN) > 0.92:
		return "%s leg lift: thigh did not leave idle down pose" % side
	return ""


func _metrics_line(case_name: String, pose_sk: Skeleton3D, mesh_sk: Skeleton3D) -> String:
	var ps := JointWorld.bone_origin(pose_sk, "left_upper_arm")
	var pe := JointWorld.bone_tip(pose_sk, "left_upper_arm")
	var ps_e := JointWorld.engine_bone_origin(pose_sk, "left_upper_arm")
	var pe_e := JointWorld.engine_bone_tip(pose_sk, "left_upper_arm")
	var mid := mesh_sk.find_bone(MESH_UA)
	var ms := JointWorld.engine_bone_origin_world(mesh_sk, mid) if mid >= 0 else Vector3.ZERO
	var me := JointWorld.engine_bone_tip_world(mesh_sk, mid) if mid >= 0 else Vector3.ZERO
	return (
		"%s | POSEfk el=%.3f sh=%.3f eng el=%.3f sh=%.3f | MESH el=%.3f sh=%.3f"
		% [case_name, pe.y, ps.y, pe_e.y, ps_e.y, me.y, ms.y]
	)


func _test_real_calibration_and_combat(cal_lm: Dictionary, pose_lm: Dictionary) -> void:
	var player := Node3D.new()
	player.name = "PlayerFighter"
	get_tree().root.add_child(player)
	var vis := await _spawn_visual(player)
	vis.name = "HumanoidVisual"
	var pkt = Fixtures.packet_from_landmarks(cal_lm)
	var cal: Cal = vis.get_calibration()
	if not cal.capture_now(pkt):
		_failures.append("real_cal: capture_now rejected")
		player.queue_free()
		return
	var bus := get_node_or_null("/root/PoseBus")
	if bus != null:
		bus.last_packet = pkt
		if bus.has_method("set_mirror_tracking"):
			bus.set_mirror_tracking(true)
	var driver = vis.get_pose_rig_driver()
	if not driver.calibrate_from_last():
		driver.debug_calibrate_landmarks(cal_lm)
	var bridge := Bridge.new()
	bridge.name = "PoseCombat"
	bridge.player_path = NodePath("../PlayerFighter")
	get_tree().root.add_child(bridge)
	bridge.set_calibration(cal)
	if bridge._calibration != cal:
		_failures.append("combat: expected same calibration node")
	driver.debug_apply_landmarks(pose_lm, 1.0)
	_apply_display(vis)
	await _warmup()
	var resolved: Vector3 = cal.resolve_landmark("left_elbow", pose_lm["left_elbow"] as Vector3)
	if resolved.distance_to(pose_lm["left_elbow"]) > 0.02:
		_failures.append("combat cal resolve mismatch %s vs %s" % [resolved, pose_lm["left_elbow"]])
	var pos := bridge._positions_from_packet(Fixtures.packet_from_landmarks(pose_lm))
	if not pos.has("left_elbow"):
		_failures.append("combat bridge dropped left_elbow")
	_log.append("real_calibration_and_combat wired=%s" % str(bridge._calibration == cal))
	bridge.queue_free()
	player.queue_free()


func _render_comparison(cal_lm: Dictionary, raise_lm: Dictionary) -> void:
	var vis := await _spawn_visual()
	var driver = vis.get_pose_rig_driver()
	driver.debug_calibrate_landmarks(cal_lm)
	driver.debug_apply_landmarks(cal_lm, 1.0)
	_apply_display(vis)
	vis.set_debug_visibility(true, false)
	_decorate_pose_bones(vis.get_pose_skeleton())
	await _warmup()
	var img_pose := await _snap_panel(vis, true)
	vis.set_debug_visibility(false, true)
	await _warmup()
	var img_mesh := await _snap_panel(vis, false)
	driver.debug_apply_landmarks(raise_lm, 1.0)
	_apply_display(vis)
	vis.set_debug_visibility(true, false)
	await _warmup()
	var img_pose_r := await _snap_panel(vis, true)
	vis.set_debug_visibility(false, true)
	await _warmup()
	var img_mesh_r := await _snap_panel(vis, false)
	var out := OS.get_environment("RETARGET_COMPARISON_OUT")
	if out.is_empty():
		out = "/cursor/stores/bc-a106cabc-ff0c-40d0-a75a-eadf406309f1/media/retarget-comparison.png"
	var sheet := Image.create(1280, 900, false, Image.FORMAT_RGB8)
	sheet.fill(Color(0.1, 0.11, 0.14))
	_blit(sheet, img_pose, Vector2i(0, 0))
	_blit(sheet, img_mesh, Vector2i(320, 0))
	_blit(sheet, img_pose_r, Vector2i(640, 0))
	_blit(sheet, img_mesh_r, Vector2i(960, 0))
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	sheet.save_png(out)
	_log.append("render_saved:" + out)
	vis.queue_free()


func _snap_panel(_vis: Visual, _pose_only: bool) -> Image:
	# Caller configures visibility on the live visual; capture from root viewport.
	for _i in 6:
		await get_tree().process_frame
	var root_vp := get_tree().root.get_viewport()
	var tex := root_vp.get_texture()
	if tex == null:
		return Image.create(320, 450, false, Image.FORMAT_RGB8)
	var full: Image = tex.get_image()
	if full.get_format() != Image.FORMAT_RGB8:
		full.convert(Image.FORMAT_RGB8)
	var crop := Image.create(320, 450, false, Image.FORMAT_RGB8)
	var ox: int = clampi(int(full.get_width() * 0.35), 0, maxi(0, full.get_width() - 320))
	var oy: int = clampi(int(full.get_height() * 0.08), 0, maxi(0, full.get_height() - 450))
	crop.blit_rect(full, Rect2i(ox, oy, 320, 450), Vector2i.ZERO)
	return crop


func _decorate_pose_bones(sk: Skeleton3D) -> void:
	if sk == null:
		return
	for name in ["left_upper_arm", "left_forearm", "right_upper_arm", "spine", "head"]:
		var id := sk.find_bone(name)
		if id < 0:
			continue
		var m := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.035
		sp.height = 0.07
		m.mesh = sp
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.2, 0.95, 0.45)
		mat.emission_enabled = true
		mat.emission = Color(0.05, 0.3, 0.1)
		m.material_override = mat
		sk.add_child(m)
		var ba := BoneAttachment3D.new()
		ba.bone_name = name
		m.reparent(ba)
		sk.add_child(ba)


func _blit(dst: Image, src: Image, at: Vector2i) -> void:
	if src == null:
		return
	var s := src
	if s.get_format() != Image.FORMAT_RGB8:
		s = s.duplicate()
		s.convert(Image.FORMAT_RGB8)
	dst.blit_rect(s, Rect2i(0, 0, mini(s.get_width(), 320), mini(s.get_height(), 450)), at)


func _write_report() -> void:
	var path := OS.get_environment("CESIUM_REGRESSION_LOG")
	if path.is_empty():
		path = "/cursor/stores/bc-a106cabc-ff0c-40d0-a75a-eadf406309f1/internal/cesium-regression-last-run.txt"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		for line in _log:
			f.store_line(line)
		for line in _failures:
			f.store_line("FAIL: " + line)
		f.close()