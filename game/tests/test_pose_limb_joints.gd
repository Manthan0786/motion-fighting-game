extends SceneTree

const Stature = preload("res://scripts/pose/pose_stature.gd")
const JointWorld = preload("res://scripts/pose/pose_joint_world.gd")
const RigDriver = preload("res://scripts/player/pose_rig_driver.gd")
const SkelBuild = preload("res://tests/pose_test_skeleton.gd")


func _standing_neutral() -> Dictionary:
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


func _seated_neutral() -> Dictionary:
	return Stature.enrich_landmarks({
		"root": Vector3(0, 1.02, 0),
		"spine": Vector3(0, 1.28, 0),
		"center_shoulder": Vector3(0, 1.38, 0),
		"head": Vector3(0, 1.62, 0),
		"left_shoulder": Vector3(-0.2, 1.35, 0),
		"right_shoulder": Vector3(0.2, 1.35, 0),
		"left_elbow": Vector3(-0.24, 1.15, 0),
		"right_elbow": Vector3(0.24, 1.15, 0),
		"left_wrist": Vector3(-0.22, 1.02, 0),
		"right_wrist": Vector3(0.22, 1.02, 0),
	})


func _left_shoulder_raise(base: Dictionary, dy: float = 0.38) -> Dictionary:
	var p := base.duplicate(true)
	var el: Vector3 = p["left_elbow"] as Vector3
	var wr: Vector3 = p["left_wrist"] as Vector3
	p["left_elbow"] = el + Vector3(0, dy, 0)
	p["left_wrist"] = wr + Vector3(0, dy - 0.04, 0)
	return p


func _left_wrist_flex(base: Dictionary) -> Dictionary:
	var p := base.duplicate(true)
	var wr: Vector3 = p["left_wrist"] as Vector3
	p["left_wrist"] = wr + Vector3(0.08, -0.22, 0.05)
	return p


func _crouch(base: Dictionary) -> Dictionary:
	var p := base.duplicate(true)
	for key in ["root", "left_hip", "right_hip"]:
		if p.has(key):
			p[key] = (p[key] as Vector3) + Vector3(0, -0.1, 0)
	if p.has("left_knee"):
		p["left_knee"] = Vector3(-0.1, 0.5, 0.2)
	if p.has("right_knee"):
		p["right_knee"] = Vector3(0.1, 0.5, 0.2)
	if p.has("left_ankle"):
		p["left_ankle"] = Vector3(-0.1, 0.06, 0.14)
	if p.has("right_ankle"):
		p["right_ankle"] = Vector3(0.1, 0.06, 0.14)
	return p


func _make_driver(sk: Skeleton3D) -> RigDriver:
	sk.name = "PoseSkeleton"
	var root := Node3D.new()
	root.name = "RigRoot"
	root.add_child(sk)
	var driver := RigDriver.new()
	driver.name = "Driver"
	driver.skeleton_path = NodePath("../PoseSkeleton")
	root.add_child(driver)
	driver._skeleton = sk
	driver._bone_ids.clear()
	driver._idle_local.clear()
	driver._current_local.clear()
	driver._last_good_local.clear()
	for bone_name in preload("res://scripts/pose/pose_bone_map.gd").DIRECTION_BONES.keys():
		var id := sk.find_bone(bone_name)
		if id < 0:
			continue
		driver._bone_ids[bone_name] = id
		var q := sk.get_bone_pose_rotation(id)
		driver._idle_local[bone_name] = q
		driver._current_local[bone_name] = q
		driver._last_good_local[bone_name] = q
	return driver


func _dir_delta(sk: Skeleton3D, bone: String, before: Vector3, after: Vector3) -> float:
	var db := before.angle_to(JointWorld.segment_dir(sk, bone))
	var da := after.angle_to(JointWorld.segment_dir(sk, bone))
	return da - db


func _suite_seated_raise() -> bool:
	var sk := SkelBuild.build()
	var driver := _make_driver(sk)
	var neutral := _seated_neutral()
	if not driver.debug_calibrate_landmarks(neutral):
		push_error("seated calibrate failed")
		return false
	var before_upper := JointWorld.segment_dir(sk, "left_upper_arm")
	driver.debug_apply_landmarks(_left_shoulder_raise(neutral), 1.0)
	var sh_y: float = JointWorld.bone_origin(sk, "left_upper_arm").y
	var el_y: float = JointWorld.bone_tip(sk, "left_upper_arm").y
	if el_y <= sh_y + 0.015:
		push_error("seated raise: elbow tip should be above shoulder pivot (el=%s sh=%s)" % [el_y, sh_y])
		return false
	var after_upper := JointWorld.segment_dir(sk, "left_upper_arm")
	if before_upper.angle_to(after_upper) < 0.12:
		push_error("seated raise: upper arm world dir barely changed")
		return false
	return true


func _suite_seated_wrist_flex() -> bool:
	var sk := SkelBuild.build()
	var driver := _make_driver(sk)
	var neutral := _seated_neutral()
	driver.debug_calibrate_landmarks(neutral)
	var upper_before := JointWorld.segment_dir(sk, "left_upper_arm")
	driver.debug_apply_landmarks(_left_wrist_flex(neutral), 1.0)
	var fore_after := JointWorld.segment_dir(sk, "left_forearm")
	var upper_after := JointWorld.segment_dir(sk, "left_upper_arm")
	if upper_before.angle_to(upper_after) > 0.18:
		push_error("wrist flex rotated upper arm too much")
		return false
	if upper_before.angle_to(fore_after) < 0.08:
		push_error("wrist flex: forearm dir should change")
		return false
	return true


func _suite_standing_raise() -> bool:
	var sk := SkelBuild.build()
	var driver := _make_driver(sk)
	var neutral := _standing_neutral()
	if not driver.debug_calibrate_landmarks(neutral):
		push_error("standing calibrate failed")
		return false
	driver.debug_apply_landmarks(_left_shoulder_raise(neutral), 1.0)
	var sh_y: float = JointWorld.bone_origin(sk, "left_upper_arm").y
	var el_y: float = JointWorld.bone_tip(sk, "left_upper_arm").y
	if el_y <= sh_y + 0.015:
		push_error("standing raise: elbow above shoulder (el=%s sh=%s)" % [el_y, sh_y])
		return false
	return true


func _suite_standing_crouch() -> bool:
	var sk := SkelBuild.build()
	var driver := _make_driver(sk)
	var neutral := _standing_neutral()
	var crouch_pose := _crouch(neutral)
	if Stature.tracking_profile(Stature.enrich_landmarks(crouch_pose)).get("mode") != "full":
		push_error("crouch fixture should stay full-body standing profile")
		return false
	driver.debug_calibrate_landmarks(neutral)
	var thigh_before := JointWorld.segment_dir(sk, "left_upper_leg")
	driver.debug_apply_landmarks(crouch_pose, 1.0)
	var thigh_after := JointWorld.segment_dir(sk, "left_upper_leg")
	if thigh_before.angle_to(thigh_after) < 0.1:
		push_error("crouch: thigh segment dir should change")
		return false
	if thigh_after.dot(Vector3.DOWN) < 0.35:
		push_error("crouch: thigh should aim more downward")
		return false
	return true


func _initialize() -> void:
	var ok := true
	if not _suite_seated_raise():
		ok = false
	if not _suite_seated_wrist_flex():
		ok = false
	if not _suite_standing_raise():
		ok = false
	if not _suite_standing_crouch():
		ok = false
	if ok:
		print("test_pose_limb_joints: all passed")
		quit(0)
	else:
		quit(1)