extends Node
## Production-path rig-debug probe: absolute mesh world pivots + checks (one process per CASE_ONLY).

const Fixtures = preload("res://tests/pose_movement_fixtures.gd")
const JW = preload("res://scripts/pose/pose_joint_world.gd")
const Stature = preload("res://scripts/pose/pose_stature.gd")
const Retarget = preload("res://scripts/characters/humanoid_bone_retarget.gd")

const CASES: Array[Dictionary] = [
	{"name": "seated_hands_down", "cal": "seated", "pose_fn": ""},
	{"name": "left_raise_seated", "cal": "seated", "pose_fn": "raise_left"},
	{"name": "right_raise_seated", "cal": "seated", "pose_fn": "raise_right"},
	{"name": "left_elbow_bend", "cal": "seated", "pose_fn": "bend_left_elbow"},
	{"name": "right_elbow_bend", "cal": "seated", "pose_fn": "bend_right_elbow"},
	{"name": "head_tilt", "cal": "seated", "pose_fn": "head_tilt"},
	{"name": "standing_neutral", "cal": "stand", "pose_fn": ""},
	{"name": "crouch", "cal": "stand", "pose_fn": "crouch"},
	{"name": "lift_left_leg", "cal": "stand", "pose_fn": "lift_left"},
	{"name": "lift_right_leg", "cal": "stand", "pose_fn": "lift_right"},
]

const MESH_L_UA := "Skeleton_arm_joint_L__4_"
const MESH_L_FA := "Skeleton_arm_joint_L__3_"
const MESH_R_UA := "Skeleton_arm_joint_R"
const MESH_R_FA := "Skeleton_arm_joint_R__2_"
const MESH_HEAD := "Skeleton_neck_joint_2"
const MESH_L_THIGH := "leg_joint_L_1"
const MESH_L_SHIN := "leg_joint_L_2"
const MESH_R_THIGH := "leg_joint_R_1"
const MESH_R_SHIN := "leg_joint_R_2"

var _out: PackedStringArray = []
var _seq: int = 1
var _baseline_legs: Dictionary = {}
var _case_baseline: Dictionary = {}


func _ready() -> void:
	var rev := OS.get_environment("GIT_REV")
	if rev.is_empty():
		rev = "unknown"
	_out.append("git_rev=%s" % rev)
	_out.append(
		"protocol=rig_debug; post-C baseline sample; continuous pose packets;"
		+ " absolute mesh engine world pivots (after flush);"
		+ " head_pitch_deg is neck-local atan2(z,y) (~-45 neutral = bind rest)"
	)
	var only := OS.get_environment("CASE_ONLY")
	var bus: Node = get_node("/root/PoseBus")
	for spec in CASES:
		if not only.is_empty() and spec["name"] != only:
			continue
		await _run_case(bus, spec)
	_flush()
	get_tree().quit()


func _flush() -> void:
	for line in _out:
		print(line)
	var path := OS.get_environment("PROBE_OUT")
	if path.is_empty():
		return
	var existing: String = ""
	if FileAccess.file_exists(path):
		existing = FileAccess.get_file_as_string(path)
		if not existing.is_empty() and not existing.ends_with("\n"):
			existing += "\n"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	if not existing.is_empty():
		f.store_string(existing)
	for line in _out:
		f.store_line(line)
	f.close()


func _reset_bus(bus: Node) -> void:
	bus.last_seq = -1
	bus.last_packet = null
	bus.packets_accepted = 0
	bus.last_receive_time_ns = 0


func _standing_cal() -> Dictionary:
	return Fixtures.standing_neutral()


func _cal_lm(key: String) -> Dictionary:
	return _standing_cal() if key == "stand" else Fixtures.upright_seated_hands_down()


func _pose_lm(spec: Dictionary, cal_lm: Dictionary) -> Dictionary:
	match spec.get("pose_fn", ""):
		"": return cal_lm.duplicate(true)
		"raise_left": return Fixtures.raise_left_shoulder(cal_lm)
		"raise_right": return Fixtures.raise_right_shoulder(cal_lm)
		"bend_left_elbow": return Fixtures.bend_left_elbow(cal_lm)
		"bend_right_elbow": return Fixtures.bend_right_elbow(cal_lm)
		"head_tilt": return Fixtures.with_head_tilt(cal_lm, 0.55)
		"crouch": return Fixtures.crouch_standing(cal_lm)
		"lift_left": return Fixtures.lift_left_leg(cal_lm)
		"lift_right": return Fixtures.lift_right_leg(cal_lm)
		_: return cal_lm.duplicate(true)


func _run_case(bus: Node, spec: Dictionary) -> void:
	_reset_bus(bus)
	_seq += 11
	var rig: Node3D = load("res://scenes/characters/rig_debug_avatar.tscn").instantiate()
	get_tree().root.call_deferred("add_child", rig)
	for _i in 42:
		await get_tree().process_frame
	var vis = rig.get_node("HumanoidVisual")
	var driver = vis.get_pose_rig_driver()
	var cal_lm := _cal_lm(spec["cal"])
	for _i in 22:
		await _tick(bus, cal_lm, vis, _probe_force_full(cal_lm))
	if not driver.calibrate_from_last():
		_out.append("%s CAL_FAIL" % spec["name"])
		rig.queue_free()
		return
	_arm_probe_stream(vis, driver, bus)
	var pose_lm := _pose_lm(spec, cal_lm)
	for _i in 70:
		await _tick(bus, cal_lm, vis, _probe_force_full(cal_lm))
	for _i in 30:
		await get_tree().process_frame
	_sync_probe_display(vis)
	_out.append("--- %s baseline_settled_cal ---" % spec["name"])
	_baseline_legs = _leg_snapshot(vis)
	_case_baseline = _mesh_metrics_snapshot(vis)
	_log_pivots(vis, driver)
	_out.append("--- %s after_pose stream ---" % spec["name"])
	for _i in 82:
		await _tick(bus, pose_lm, vis, _probe_force_full(pose_lm))
	_sync_probe_display(vis)
	JW.flush_skeleton(vis.get_display_skeleton())
	var prof := Stature.tracking_profile(Stature.enrich_landmarks(pose_lm))
	_out.append("  tracking_mode=%s" % prof.get("mode", "?"))
	if spec["name"] in ["crouch", "standing_neutral", "lift_left_leg"]:
		var psk: Skeleton3D = vis.get_pose_skeleton()
		JW.flush_skeleton(psk)
		var pl_u: int = psk.find_bone("left_upper_leg")
		var pl_l: int = psk.find_bone("left_lower_leg")
		var pr_u: int = psk.find_bone("right_upper_leg")
		var pr_l: int = psk.find_bone("right_lower_leg")
		_out.append(
			"  pose_L_knee_flex=%.2f pose_R_knee_flex=%.2f"
			% [
				_knee_flex_pose(psk, "left_upper_leg", "left_lower_leg"),
				_knee_flex_pose(psk, "right_upper_leg", "right_lower_leg"),
			]
		)
		if spec["name"] == "standing_neutral" and pl_u >= 0 and pl_l >= 0 and pr_u >= 0 and pr_l >= 0:
			_out.append(
				"  pose_L_knee_flex_legacy=%.2f pose_R_knee_flex_legacy=%.2f"
				% [
					JW.engine_leg_knee_flex_legacy_seg_deg(psk, pl_u, pl_l),
					JW.engine_leg_knee_flex_legacy_seg_deg(psk, pr_u, pr_l),
				]
			)
	_log_pivots(vis, driver)
	_run_checks(spec["name"], vis, _baseline_legs, _case_baseline)
	driver.set_probe_stream_override(false)
	rig.queue_free()


func _arm_probe_stream(vis, driver, bus: Node) -> void:
	if bus.has_method("set_mirror_tracking"):
		bus.set_mirror_tracking(true)
	if driver.has_method("set_probe_stream_override"):
		driver.set_probe_stream_override(true)
	driver._track_blend = 1.0
	vis._display_blend = 1.0
	_sync_probe_display(vis)


func _sync_probe_display(vis) -> void:
	var psk: Skeleton3D = vis.get_pose_skeleton()
	var msk: Skeleton3D = vis.get_display_skeleton()
	if psk == null or msk == null:
		return
	Retarget.apply_pose_to_display(psk, msk, 1.0)
	vis._display_blend = 1.0


func _probe_force_full(lm: Dictionary) -> bool:
	return Stature.tracking_profile(Stature.enrich_landmarks(lm)).get("mode", "") == "full"


func _tick(bus: Node, lm: Dictionary, vis = null, force_full: bool = false) -> void:
	bus.accept_packet(_pkt(lm), Time.get_ticks_usec() * 1000, 5000.0)
	if vis != null:
		var driver = vis.get_pose_rig_driver()
		if driver != null:
			driver._track_blend = 1.0
			if driver.is_probe_stream_override():
				driver.debug_apply_landmarks(
					Stature.enrich_landmarks(lm.duplicate(true)), 1.0, force_full
				)
	await get_tree().process_frame
	if vis != null:
		var driver2 = vis.get_pose_rig_driver()
		if driver2 != null:
			driver2._track_blend = 1.0
		_sync_probe_display(vis)


func _v3(v: Vector3) -> String:
	return "(%.4f, %.4f, %.4f)" % [v.x, v.y, v.z]


func _arm_pivots(msk: Skeleton3D, ua_name: String, fa_name: String) -> Dictionary:
	var ua: int = msk.find_bone(ua_name)
	var fa: int = msk.find_bone(fa_name)
	if ua < 0 or fa < 0:
		return {}
	return {
		"sh": JW.engine_bone_origin_world(msk, ua),
		"el": JW.engine_bone_tip_world(msk, ua),
		"wr": JW.engine_bone_tip_world(msk, fa),
	}


func _child_bone(msk: Skeleton3D, bone_id: int) -> int:
	for i in range(msk.get_bone_count()):
		if msk.get_bone_parent(i) == bone_id:
			return i
	return -1


## Real joint centres: hip = thigh origin, knee = shin origin, ankle = shin's child origin.
func _fmt3(v: Vector3) -> String:
	return "(%.4f, %.4f, %.4f)" % [v.x, v.y, v.z]


func _leg_pivots(msk: Skeleton3D, thigh: String, shin: String) -> Dictionary:
	var th: int = msk.find_bone(thigh)
	var sh: int = msk.find_bone(shin)
	if th < 0 or sh < 0:
		return {}
	var an: int = _child_bone(msk, sh)
	if an < 0:
		return {}
	return {
		"hip": JW.engine_bone_origin_world(msk, th),
		"knee": JW.engine_bone_origin_world(msk, sh),
		"ankle": JW.engine_bone_origin_world(msk, an),
	}


func _elbow_flex_deg(msk: Skeleton3D, ua_name: String, fa_name: String) -> float:
	var ua: int = msk.find_bone(ua_name)
	var fa: int = msk.find_bone(fa_name)
	if ua < 0 or fa < 0:
		return -1.0
	var upper: Vector3 = JW.engine_bone_tip_world(msk, ua) - JW.engine_bone_origin_world(msk, ua)
	var fore: Vector3 = JW.engine_bone_tip_world(msk, fa) - JW.engine_bone_origin_world(msk, fa)
	if upper.length_squared() < 1e-8 or fore.length_squared() < 1e-8:
		return -1.0
	var interior: float = rad_to_deg(upper.normalized().angle_to(fore.normalized()))
	return 180.0 - interior


func _head_pitch_deg(msk: Skeleton3D) -> float:
	var neck: int = msk.find_bone("Skeleton_neck_joint_1")
	var head_b: int = msk.find_bone(MESH_HEAD)
	if neck < 0 or head_b < 0:
		return -1.0
	JW.flush_skeleton(msk)
	var gp: Transform3D = msk.get_bone_global_pose(neck)
	var d: Vector3 = JW.engine_bone_tip_world(msk, head_b) - JW.engine_bone_origin_world(msk, neck)
	if d.length_squared() < 1e-8:
		return -1.0
	var local: Vector3 = gp.basis.inverse() * d
	return rad_to_deg(atan2(local.z, local.y))


func _mesh_metrics_snapshot(vis) -> Dictionary:
	var msk: Skeleton3D = vis.get_display_skeleton()
	JW.flush_skeleton(msk)
	var la := _arm_pivots(msk, MESH_L_UA, MESH_L_FA)
	var ra := _arm_pivots(msk, MESH_R_UA, MESH_R_FA)
	var hid: int = msk.find_bone(MESH_HEAD)
	var head: Vector3 = JW.engine_bone_tip_world(msk, hid) if hid >= 0 else Vector3.ZERO
	var ll := _leg_pivots(msk, MESH_L_THIGH, MESH_L_SHIN)
	var rl := _leg_pivots(msk, MESH_R_THIGH, MESH_R_SHIN)
	var sh_y: float = 0.0
	if not la.is_empty() and not ra.is_empty():
		sh_y = maxf(la.sh.y, ra.sh.y)
	return {
		"head": head,
		"head_pitch": _head_pitch_deg(msk),
		"shoulder_y": sh_y,
		"L_sh_z": la.sh.z if not la.is_empty() else 0.0,
		"R_sh_z": ra.sh.z if not ra.is_empty() else 0.0,
		"L_wrist_z": la.wr.z if not la.is_empty() else 0.0,
		"R_wrist_z": ra.wr.z if not ra.is_empty() else 0.0,
		"L_ankle_y": ll.ankle.y if not ll.is_empty() else 0.0,
		"R_ankle_y": rl.ankle.y if not rl.is_empty() else 0.0,
		"L_wr_el": la.wr.distance_to(la.el) if not la.is_empty() else 0.0,
		"R_wr_el": ra.wr.distance_to(ra.el) if not ra.is_empty() else 0.0,
		"L_flex": _elbow_flex_deg(msk, MESH_L_UA, MESH_L_FA),
		"R_flex": _elbow_flex_deg(msk, MESH_R_UA, MESH_R_FA),
	}


func _knee_flex_pose(psk: Skeleton3D, upper: String, lower: String) -> float:
	var uid: int = psk.find_bone(upper)
	var lid: int = psk.find_bone(lower)
	return JW.engine_leg_knee_flex_deg(psk, uid, lid)


func _knee_flex_deg(msk: Skeleton3D, thigh: String, shin: String) -> float:
	var lp := _leg_pivots(msk, thigh, shin)
	if lp.is_empty():
		return -1.0
	var up: Vector3 = lp.hip - lp.knee
	var down: Vector3 = lp.ankle - lp.knee
	if up.length_squared() < 1e-8 or down.length_squared() < 1e-8:
		return -1.0
	return rad_to_deg(up.angle_to(down))


func _leg_snapshot(vis) -> Dictionary:
	var msk: Skeleton3D = vis.get_display_skeleton()
	JW.flush_skeleton(msk)
	return {
		"L": _leg_pivots(msk, MESH_L_THIGH, MESH_L_SHIN),
		"R": _leg_pivots(msk, MESH_R_THIGH, MESH_R_SHIN),
	}


func _log_pivots(vis, driver) -> void:
	var msk: Skeleton3D = vis.get_display_skeleton()
	JW.flush_skeleton(msk)
	var la := _arm_pivots(msk, MESH_L_UA, MESH_L_FA)
	var ra := _arm_pivots(msk, MESH_R_UA, MESH_R_FA)
	var ll := _leg_pivots(msk, MESH_L_THIGH, MESH_L_SHIN)
	var rl := _leg_pivots(msk, MESH_R_THIGH, MESH_R_SHIN)
	var hid: int = msk.find_bone(MESH_HEAD)
	var head: Vector3 = JW.engine_bone_tip_world(msk, hid) if hid >= 0 else Vector3.ZERO
	_out.append(
		"  db=%.2f tb=%.2f" % [vis._display_blend, driver._track_blend]
	)
	if not la.is_empty():
		_out.append("  L_shoulder=%s L_elbow=%s L_wrist=%s" % [_v3(la.sh), _v3(la.el), _v3(la.wr)])
	if not ra.is_empty():
		_out.append("  R_shoulder=%s R_elbow=%s R_wrist=%s" % [_v3(ra.sh), _v3(ra.el), _v3(ra.wr)])
	_out.append("  head=%s" % _v3(head))
	var psk: Skeleton3D = vis.get_pose_skeleton()
	if psk != null:
		var lua: int = psk.find_bone("left_upper_arm")
		if lua >= 0:
			JW.flush_skeleton(psk)
			_out.append(
				"  pose_L_shoulder_y=%.4f" % JW.engine_bone_origin_world(psk, lua).y
			)
	_out.append("  head_pitch_deg=%.2f" % _head_pitch_deg(msk))
	if not la.is_empty():
		_out.append("  L_elbow_flex_deg=%.2f" % _elbow_flex_deg(msk, MESH_L_UA, MESH_L_FA))
	if not ra.is_empty():
		_out.append("  R_elbow_flex_deg=%.2f" % _elbow_flex_deg(msk, MESH_R_UA, MESH_R_FA))
	if not ll.is_empty():
		_out.append(
			"  L_thigh_o=%s L_knee=%s L_ankle=%s L_knee_flex_deg=%.2f" % [
				_v3(ll.hip), _v3(ll.knee), _v3(ll.ankle), _knee_flex_deg(msk, MESH_L_THIGH, MESH_L_SHIN),
			]
		)
	if not rl.is_empty():
		_out.append(
			"  R_thigh_o=%s R_knee=%s R_ankle=%s R_knee_flex_deg=%.2f" % [
				_v3(rl.hip), _v3(rl.knee), _v3(rl.ankle), _knee_flex_deg(msk, MESH_R_THIGH, MESH_R_SHIN),
			]
		)


func _run_checks(case_name: String, vis, baseline_legs: Dictionary, baseline_mesh: Dictionary) -> void:
	var msk: Skeleton3D = vis.get_display_skeleton()
	var psk: Skeleton3D = vis.get_pose_skeleton()
	JW.flush_skeleton(psk)
	var la := _arm_pivots(msk, MESH_L_UA, MESH_L_FA)
	var ra := _arm_pivots(msk, MESH_R_UA, MESH_R_FA)
	var checks: PackedStringArray = []
	match case_name:
		"seated_hands_down":
			if la.el.y >= la.sh.y - 0.015:
				checks.append("FAIL L_elbow not below L_shoulder")
			if ra.el.y >= ra.sh.y - 0.015:
				checks.append("FAIL R_elbow not below R_shoulder")
			var sh_y: float = maxf(la.sh.y, ra.sh.y)
			var hid: int = msk.find_bone(MESH_HEAD)
			var head_y: float = JW.engine_bone_tip_world(msk, hid).y if hid >= 0 else 0.0
			if head_y <= sh_y + 0.04:
				checks.append("FAIL head not above shoulders (headY=%.3f shY=%.3f)" % [head_y, sh_y])
			if la.wr.y > la.el.y - 0.02:
				checks.append("FAIL L wrist not below elbow")
			if ra.wr.y > ra.el.y - 0.02:
				checks.append("FAIL R wrist not below elbow")
			var ll_s := _leg_pivots(msk, MESH_L_THIGH, MESH_L_SHIN)
			var rl_s := _leg_pivots(msk, MESH_R_THIGH, MESH_R_SHIN)
			if not ll_s.is_empty() and not rl_s.is_empty():
				if absf(ll_s.ankle.y - rl_s.ankle.y) > 0.08:
					checks.append("FAIL seated ankle Y uneven (L=%.3f R=%.3f)" % [ll_s.ankle.y, rl_s.ankle.y])
		"left_raise_seated":
			if la.el.y <= la.sh.y + 0.02:
				checks.append("FAIL L_elbow not above L_shoulder")
		"right_raise_seated":
			if ra.el.y <= ra.sh.y + 0.02:
				checks.append("FAIL R_elbow not above R_shoulder")
		"left_elbow_bend":
			var flex_l: float = _elbow_flex_deg(msk, MESH_L_UA, MESH_L_FA)
			var flex0_l: float = float(baseline_mesh.get("L_flex", 0.0))
			if flex0_l - flex_l < 16.0:
				checks.append("FAIL L elbow not bent enough (flex %.1f -> %.1f deg)" % [flex0_l, flex_l])
		"right_elbow_bend":
			var flex_r: float = _elbow_flex_deg(msk, MESH_R_UA, MESH_R_FA)
			var flex0_r: float = float(baseline_mesh.get("R_flex", 0.0))
			if flex0_r - flex_r < 16.0:
				checks.append("FAIL R elbow not bent enough (flex %.1f -> %.1f deg)" % [flex0_r, flex_r])
		"head_tilt":
			var pitch: float = _head_pitch_deg(msk)
			var pitch0: float = float(baseline_mesh.get("head_pitch", pitch))
			if absf(pitch - pitch0) < 5.0:
				checks.append("FAIL head pitch delta too small (%.2f vs %.2f deg)" % [pitch, pitch0])
		"standing_neutral":
			var ll := _leg_pivots(msk, MESH_L_THIGH, MESH_L_SHIN)
			var rl := _leg_pivots(msk, MESH_R_THIGH, MESH_R_SHIN)
			var flex_l_s := _knee_flex_deg(msk, MESH_L_THIGH, MESH_L_SHIN)
			var flex_r_s := _knee_flex_deg(msk, MESH_R_THIGH, MESH_R_SHIN)
			if flex_l_s < 178.0 or flex_r_s < 178.0:
				checks.append(
					"FAIL standing knee not straight (L=%.2f R=%.2f deg)" % [flex_l_s, flex_r_s]
				)
			if absf(ll.ankle.y - rl.ankle.y) > 0.05:
				checks.append("FAIL ankle Y uneven (L=%.3f R=%.3f)" % [ll.ankle.y, rl.ankle.y])
			if absf(ll.hip.y - rl.hip.y) > 0.05:
				checks.append("FAIL hip Y uneven (L=%.3f R=%.3f)" % [ll.hip.y, rl.hip.y])
			if absf(ll.knee.y - rl.knee.y) > 0.05:
				checks.append("FAIL knee Y uneven (L=%.3f R=%.3f)" % [ll.knee.y, rl.knee.y])
			var sh0: float = float(baseline_mesh.get("shoulder_y", la.sh.y))
			if la.sh.y < sh0 - 0.12:
				checks.append("FAIL standing torso collapsed (shY=%.3f baseline=%.3f)" % [la.sh.y, sh0])
		"crouch":
			var ll := _leg_pivots(msk, MESH_L_THIGH, MESH_L_SHIN)
			var rl := _leg_pivots(msk, MESH_R_THIGH, MESH_R_SHIN)
			var flex_l := _knee_flex_deg(msk, MESH_L_THIGH, MESH_L_SHIN)
			var flex_r := _knee_flex_deg(msk, MESH_R_THIGH, MESH_R_SHIN)
			var pose_k: float = _knee_flex_pose(psk, "left_upper_leg", "left_lower_leg")
			if flex_l < 25.0 or flex_r < 25.0:
				checks.append("FAIL knee flex too straight (L=%.1f R=%.1f deg)" % [flex_l, flex_r])
			if flex_l > 165.0 or flex_r > 165.0:
				checks.append("FAIL knee not bent for crouch (L=%.1f R=%.1f deg)" % [flex_l, flex_r])
			if absf(flex_l - flex_r) > 8.0:
				checks.append(
					"FAIL crouch knee flex asymmetric (L=%.2f R=%.2f deg)" % [flex_l, flex_r]
				)
			if flex_l < pose_k - 4.0 or flex_r < pose_k - 4.0:
				checks.append(
					"FAIL crouch knee bent past pose (pose=%.2f L=%.2f R=%.2f)"
					% [pose_k, flex_l, flex_r]
				)
			if absf(flex_l - pose_k) > 6.0 or absf(flex_r - pose_k) > 6.0:
				checks.append(
					"FAIL mesh knee flex far from pose (pose=%.2f L=%.2f R=%.2f)"
					% [pose_k, flex_l, flex_r]
				)
			if absf(ll.knee.x - ll.hip.x) > 0.06 or absf(rl.knee.x - rl.hip.x) > 0.06:
				checks.append(
					"FAIL crouch knee X slid from hip (L_knee.x=%.3f L_hip.x=%.3f R_knee.x=%.3f R_hip.x=%.3f)"
					% [ll.knee.x, ll.hip.x, rl.knee.x, rl.hip.x]
				)
			var sh0: float = float(baseline_mesh.get("shoulder_y", la.sh.y))
			if la.sh.y > sh0 - 0.12:
				checks.append(
					"FAIL crouch too shallow (shY=%.3f baseline=%.3f)" % [la.sh.y, sh0]
				)
			var bl: Dictionary = baseline_legs.get("L", {})
			var br: Dictionary = baseline_legs.get("R", {})
			var la0: float = float(baseline_mesh.get("L_ankle_y", ll.ankle.y))
			var ra0: float = float(baseline_mesh.get("R_ankle_y", rl.ankle.y))
			if absf(ll.ankle.y - la0) >= 0.05:
				checks.append(
					"FAIL L ankle Y not at standing height (%.4f vs %.4f, |d|=%.4f)"
					% [ll.ankle.y, la0, absf(ll.ankle.y - la0)]
				)
			if absf(rl.ankle.y - ra0) >= 0.05:
				checks.append(
					"FAIL R ankle Y not at standing height (%.4f vs %.4f, |d|=%.4f)"
					% [rl.ankle.y, ra0, absf(rl.ankle.y - ra0)]
				)
			if bl.has("ankle"):
				var ba: Vector3 = bl["ankle"] as Vector3
				if ll.ankle.distance_to(ba) > 0.12:
					checks.append(
						"FAIL L foot slid from standing (ankle %s vs %s)"
						% [_fmt3(ll.ankle), _fmt3(ba)]
					)
			if br.has("ankle"):
				var ba_r: Vector3 = br["ankle"] as Vector3
				if rl.ankle.distance_to(ba_r) > 0.12:
					checks.append(
						"FAIL R foot slid from standing (ankle %s vs %s)"
						% [_fmt3(rl.ankle), _fmt3(ba_r)]
					)
			if bl.has("ankle") and br.has("ankle"):
				var spread0: float = (bl["ankle"] as Vector3).distance_to(br["ankle"] as Vector3)
				var spread_c: float = ll.ankle.distance_to(rl.ankle)
				if spread_c > spread0 + 0.14:
					checks.append(
						"FAIL crouch feet splayed (spread %.3f vs standing %.3f)"
						% [spread_c, spread0]
					)
			if ll.knee.y < ll.ankle.y + 0.06:
				checks.append(
					"FAIL L knee not above ankle (knee Y=%.3f ankle Y=%.3f)" % [ll.knee.y, ll.ankle.y]
				)
			if rl.knee.y < rl.ankle.y + 0.06:
				checks.append(
					"FAIL R knee not above ankle (knee Y=%.3f ankle Y=%.3f)" % [rl.knee.y, rl.ankle.y]
				)
			var pitch_c: float = _head_pitch_deg(msk)
			if pitch_c > -33.0 or pitch_c < -57.0:
				checks.append(
					"FAIL crouch head not upright (~-45 deg, head_pitch_deg=%.2f)" % pitch_c
				)
			if absf(la.sh.y - ra.sh.y) > 0.03:
				checks.append(
					"FAIL crouch shoulder Y uneven (L=%.4f R=%.4f)" % [la.sh.y, ra.sh.y]
				)
			var shz_l0: float = float(baseline_mesh.get("L_sh_z", la.sh.z))
			var shz_r0: float = float(baseline_mesh.get("R_sh_z", ra.sh.z))
			if absf(la.sh.z - shz_l0) > 0.08:
				checks.append(
					"FAIL L shoulder Z slid forward (%.4f vs standing %.4f)"
					% [la.sh.z, shz_l0]
				)
			if absf(ra.sh.z - shz_r0) > 0.08:
				checks.append(
					"FAIL R shoulder Z slid forward (%.4f vs standing %.4f)"
					% [ra.sh.z, shz_r0]
				)
			var head_c: Vector3 = JW.engine_bone_tip_world(
				msk, msk.find_bone(MESH_HEAD)
			)
			if head_c.y <= la.sh.y + 0.02 or head_c.y <= ra.sh.y + 0.02:
				checks.append(
					"FAIL crouch head not above shoulders (head Y=%.4f L_sh=%.4f R_sh=%.4f)"
					% [head_c.y, la.sh.y, ra.sh.y]
				)
			var wrz_l0: float = float(baseline_mesh.get("L_wrist_z", la.wr.z))
			var wrz_r0: float = float(baseline_mesh.get("R_wrist_z", ra.wr.z))
			if absf(la.wr.z - wrz_l0) > 0.08:
				checks.append(
					"FAIL L wrist shot forward (Z %.4f vs standing %.4f)"
					% [la.wr.z, wrz_l0]
				)
			if absf(ra.wr.z - wrz_r0) > 0.08:
				checks.append(
					"FAIL R wrist shot forward (Z %.4f vs standing %.4f)"
					% [ra.wr.z, wrz_r0]
				)
		"lift_left_leg":
			var ll := _leg_pivots(msk, MESH_L_THIGH, MESH_L_SHIN)
			var bl: Dictionary = baseline_legs.get("L", {})
			if bl.has("ankle") and ll.ankle.y <= (bl["ankle"] as Vector3).y + 0.12:
				checks.append("FAIL L ankle did not lift from baseline")
			var pose_k: float = _knee_flex_pose(psk, "left_upper_leg", "left_lower_leg")
			var mesh_k: float = _knee_flex_deg(msk, MESH_L_THIGH, MESH_L_SHIN)
			if mesh_k > pose_k + 25.0:
				checks.append(
					"FAIL L knee too straight on lift (pose=%.1f mesh=%.1f deg)" % [pose_k, mesh_k]
				)
			var pd: Vector3 = JW.engine_segment_dir(psk, "left_upper_leg")
			var md: Vector3 = (ll.knee - ll.hip).normalized()
			if pd.dot(md) < 0.92:
				checks.append("FAIL L mesh thigh dir mismatch pose (dot=%.2f)" % pd.dot(md))
			if pd.dot(Vector3.DOWN) > 0.92:
				checks.append("FAIL L pose thigh still pointing down")
			var rs: Dictionary = _leg_pivots(msk, MESH_R_THIGH, MESH_R_SHIN)
			var rsb: Dictionary = baseline_legs.get("R", {})
			if rsb.has("ankle") and absf(rs.ankle.y - (rsb["ankle"] as Vector3).y) > 0.05:
				checks.append("FAIL support R ankle left standing height (%.3f vs %.3f)" % [rs.ankle.y, (rsb["ankle"] as Vector3).y])
			if _knee_flex_deg(msk, MESH_L_THIGH, MESH_L_SHIN) > 165.0:
				checks.append("FAIL L knee not bent on lift")
		"lift_right_leg":
			var rl := _leg_pivots(msk, MESH_R_THIGH, MESH_R_SHIN)
			var br: Dictionary = baseline_legs.get("R", {})
			if br.has("ankle") and rl.ankle.y <= (br["ankle"] as Vector3).y + 0.12:
				checks.append("FAIL R ankle did not lift from baseline")
			var pose_k_r: float = _knee_flex_pose(psk, "right_upper_leg", "right_lower_leg")
			var mesh_k_r: float = _knee_flex_deg(msk, MESH_R_THIGH, MESH_R_SHIN)
			if mesh_k_r > pose_k_r + 25.0:
				checks.append(
					"FAIL R knee too straight on lift (pose=%.1f mesh=%.1f deg)" % [pose_k_r, mesh_k_r]
				)
			var pd_r: Vector3 = JW.engine_segment_dir(psk, "right_upper_leg")
			var md_r: Vector3 = (rl.knee - rl.hip).normalized()
			if pd_r.dot(md_r) < 0.92:
				checks.append("FAIL R mesh thigh dir mismatch pose (dot=%.2f)" % pd_r.dot(md_r))
			if pd_r.dot(Vector3.DOWN) > 0.92:
				checks.append("FAIL R pose thigh still pointing down")
			var ls: Dictionary = _leg_pivots(msk, MESH_L_THIGH, MESH_L_SHIN)
			var lsb: Dictionary = baseline_legs.get("L", {})
			if lsb.has("ankle") and absf(ls.ankle.y - (lsb["ankle"] as Vector3).y) > 0.05:
				checks.append("FAIL support L ankle left standing height (%.3f vs %.3f)" % [ls.ankle.y, (lsb["ankle"] as Vector3).y])
			if _knee_flex_deg(msk, MESH_R_THIGH, MESH_R_SHIN) > 165.0:
				checks.append("FAIL R knee not bent on lift")
	if checks.is_empty():
		_out.append("  CHECK ok")
	else:
		for c in checks:
			_out.append("  CHECK %s" % c)


func _pkt(lm: Dictionary):
	var p = Fixtures.packet_from_landmarks(lm)
	p.seq = _seq
	_seq += 1
	return p