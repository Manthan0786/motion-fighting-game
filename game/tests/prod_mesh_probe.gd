extends Node
## Rig-debug production-path mesh pivot probe (one Godot process per CASE_ONLY).

const Fixtures = preload("res://tests/pose_movement_fixtures.gd")
const JW = preload("res://scripts/pose/pose_joint_world.gd")
const Stature = preload("res://scripts/pose/pose_stature.gd")

const CASES: Array[Dictionary] = [
	{"name": "seated_hands_down", "cal": "seated", "pose_fn": "", "pose_bone": "left_upper_arm", "mesh_bone": "Skeleton_arm_joint_L__4_"},
	{"name": "left_raise_seated", "cal": "seated", "pose_fn": "raise_left", "pose_bone": "left_upper_arm", "mesh_bone": "Skeleton_arm_joint_L__4_"},
	{"name": "right_raise_seated", "cal": "seated", "pose_fn": "raise_right", "pose_bone": "right_upper_arm", "mesh_bone": "Skeleton_arm_joint_R"},
	{"name": "left_elbow_bend", "cal": "seated", "pose_fn": "bend_left_elbow", "pose_bone": "left_forearm", "mesh_bone": "Skeleton_arm_joint_L__3_"},
	{"name": "head_tilt", "cal": "seated", "pose_fn": "head_tilt", "pose_bone": "head", "mesh_bone": "Skeleton_neck_joint_2"},
	{"name": "standing_neutral", "cal": "stand", "pose_fn": "", "pose_bone": "spine", "mesh_bone": "torso_joint_3"},
	{"name": "crouch", "cal": "stand", "pose_fn": "crouch", "pose_bone": "left_lower_leg", "mesh_bone": "leg_joint_L_2", "mesh_bone2": "leg_joint_L_1"},
	{"name": "lift_left_leg", "cal": "stand", "pose_fn": "lift_left", "pose_bone": "left_lower_leg", "mesh_bone": "leg_joint_L_2", "mesh_bone2": "leg_joint_L_1"},
]

var _out: PackedStringArray = []
var _seq: int = 1


func _ready() -> void:
	_out.append("git_rev=%s" % OS.get_environment("GIT_REV"))
	_out.append("protocol=rig_debug; post-C baseline; continuous packets; target bone/mesh per case")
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
	var f := FileAccess.open(path, FileAccess.WRITE)
	for line in _out:
		f.store_line(line)
	f.close()


func _reset_bus(bus: Node) -> void:
	bus.last_seq = -1
	bus.last_packet = null
	bus.packets_accepted = 0
	bus.last_receive_time_ns = 0


func _cal_lm(key: String) -> Dictionary:
	if key == "stand":
		return Stature.enrich_landmarks({
			"root": Vector3(0, 1.02, 0), "spine": Vector3(0, 1.28, 0),
			"left_shoulder": Vector3(-0.22, 1.38, 0), "right_shoulder": Vector3(0.22, 1.38, 0),
			"left_elbow": Vector3(-0.28, 1.18, 0), "right_elbow": Vector3(0.28, 1.18, 0),
			"left_wrist": Vector3(-0.25, 1.0, 0), "right_wrist": Vector3(0.25, 1.0, 0),
			"left_hip": Vector3(-0.12, 1.05, 0), "right_hip": Vector3(0.12, 1.05, 0),
			"left_knee": Vector3(-0.12, 0.65, 0), "right_knee": Vector3(0.12, 0.65, 0),
			"left_ankle": Vector3(-0.12, 0.2, 0), "right_ankle": Vector3(0.12, 0.2, 0),
			"head": Vector3(0, 1.62, 0),
		})
	return Fixtures.upright_seated_hands_down()


func _pose_lm(spec: Dictionary, cal_lm: Dictionary) -> Dictionary:
	match spec.get("pose_fn", ""):
		"": return cal_lm.duplicate(true)
		"raise_left": return Fixtures.raise_left_shoulder(cal_lm)
		"raise_right": return Fixtures.raise_right_shoulder(cal_lm)
		"bend_left_elbow": return Fixtures.bend_left_elbow(cal_lm)
		"head_tilt": return Fixtures.with_head_tilt(cal_lm, 0.4)
		"crouch": return Fixtures.crouch_standing(cal_lm)
		"lift_left": return Fixtures.lift_left_leg(cal_lm)
		_: return cal_lm.duplicate(true)


func _run_case(bus: Node, spec: Dictionary) -> void:
	_reset_bus(bus)
	_seq += 7
	var rig: Node3D = load("res://scenes/characters/rig_debug_avatar.tscn").instantiate()
	get_tree().root.call_deferred("add_child", rig)
	for _i in 42:
		await get_tree().process_frame
	var vis = rig.get_node("HumanoidVisual")
	var driver = vis.get_pose_rig_driver()
	for _i in 22:
		await _tick(bus, _cal_lm(spec["cal"]))
	if not driver.calibrate_from_last():
		_out.append("%s CAL_FAIL" % spec["name"])
		rig.queue_free()
		return
	var cal_lm := _cal_lm(spec["cal"])
	var pose_lm := _pose_lm(spec, cal_lm)
	for _i in 22:
		await _tick(bus, cal_lm)
	var base := _sample(vis, spec)
	for _i in 82:
		await _tick(bus, pose_lm)
	JW.flush_skeleton(vis.get_display_skeleton())
	JW.flush_skeleton(vis.get_pose_skeleton())
	var end := _sample(vis, spec)
	_log(spec, vis, driver, base, end)
	rig.queue_free()


func _tick(bus: Node, lm: Dictionary) -> void:
	bus.accept_packet(_pkt(lm), Time.get_ticks_usec() * 1000, 5000.0)
	await get_tree().process_frame


func _sample(vis, spec: Dictionary) -> Dictionary:
	var psk: Skeleton3D = vis.get_pose_skeleton()
	var msk: Skeleton3D = vis.get_display_skeleton()
	var mid: int = msk.find_bone(spec["mesh_bone"])
	var out := {"mesh_y": JW.engine_bone_tip_world(msk, mid).y, "int_tip": JW.bone_tip(psk, spec["pose_bone"]).y}
	if spec.has("mesh_bone2"):
		out["mesh_y2"] = JW.engine_bone_tip_world(msk, msk.find_bone(spec["mesh_bone2"])).y
	return out


func _log(spec: Dictionary, vis, driver, base: Dictionary, end: Dictionary) -> void:
	var d_mesh: float = end["mesh_y"] - base["mesh_y"]
	var vis_m := "yes" if absf(d_mesh) >= 0.03 else "no"
	_out.append(
		"%s | target_pose=%s mesh=%s db=%.2f tb=%.2f d_mesh_tipY=%.4f visible=%s" % [
			spec["name"], spec["pose_bone"], spec["mesh_bone"],
			vis._display_blend, driver._track_blend, d_mesh, vis_m,
		]
	)
	if base.has("mesh_y2"):
		_out.append("  thigh d_mesh_tipY=%.4f" % (end["mesh_y2"] - base["mesh_y2"]))


func _pkt(lm: Dictionary):
	var p = Fixtures.packet_from_landmarks(lm)
	p.seq = _seq
	_seq += 1
	return p