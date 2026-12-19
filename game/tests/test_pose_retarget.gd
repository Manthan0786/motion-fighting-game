extends SceneTree

const RigSpace = preload("res://scripts/pose/pose_rig_space.gd")
const PoseBoneMapRes = preload("res://scripts/pose/pose_bone_map.gd")
const Stature = preload("res://scripts/pose/pose_stature.gd")
const Layout = preload("res://scripts/pose/pose_landmark_layout.gd")
const PoseCalibrationRes = preload("res://scripts/pose/pose_calibration.gd")


func _neutral_seated() -> Dictionary:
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


func _test_torso_basis() -> bool:
	var p := _neutral_seated()
	var b := RigSpace.character_basis(p)
	var up := b.y
	if up.dot(Vector3.UP) < 0.85:
		push_error("torso basis Y not up: %s" % str(up))
		return false
	var x := b.x
	if x.dot(Vector3.RIGHT) < 0.5:
		push_error("torso basis X not right: %s" % str(x))
		return false
	return true


func _test_neck_head_pairs() -> bool:
	var neck: Array = PoseBoneMapRes.DIRECTION_BONES["neck"]
	var head: Array = PoseBoneMapRes.DIRECTION_BONES["head"]
	if neck[1] != "center_shoulder" or head[0] != "center_shoulder":
		push_error("neck/head split missing center_shoulder anchor")
		return false
	return true


func _test_parent_local_arm() -> bool:
	var p := _neutral_seated()
	var b := RigSpace.character_basis(p)
	var dir: Vector3 = ((p["left_elbow"] as Vector3) - (p["left_shoulder"] as Vector3)).normalized()
	var local := RigSpace.direction_in_parent_space(dir, b)
	if local.length_squared() < 0.1:
		push_error("arm dir collapsed in parent space")
		return false
	return true


func _test_resolve_landmark_keeps_spread() -> bool:
	var cal := PoseCalibrationRes.new()
	cal.calibrated = true
	cal.explicit_neutral_captured = true
	cal.neutral = {
		"root": Vector3(0, 1.02, 0),
		"spine": Vector3(0, 1.28, 0),
		"left_shoulder": Vector3(-0.2, 1.35, 0),
	}
	var raw := cal.neutral["left_shoulder"] as Vector3
	var resolved: Vector3 = cal.resolve_landmark("left_shoulder", raw)
	var delta: Vector3 = cal.corrected_position("left_shoulder", raw)
	if resolved.distance_to(raw) > 0.001:
		push_error("resolve at neutral should equal raw")
		return false
	if delta.length_squared() > 0.0001:
		push_error("delta at neutral should be ~0")
		return false
	var rig := Layout.to_debug_rig_space({"root": raw if false else cal.neutral})
	var shoulder_y: float = (rig["left_shoulder"] as Vector3).y
	if absf(shoulder_y - 1.35) > 0.05:
		push_error("layout shoulder spread lost: %s" % str(rig.get("left_shoulder")))
		return false
	return true


func _test_debug_layout_anchor() -> bool:
	var raw := _neutral_seated()
	var rig := Layout.to_debug_rig_space(raw)
	if not rig.has("root"):
		push_error("layout missing root")
		return false
	var root_y: float = (rig["root"] as Vector3).y
	if absf(root_y - Layout.RIG_HIPS_Y) > 0.02:
		push_error("anchored root y expected hips: got %s" % str(rig["root"]))
		return false
	return true


func _initialize() -> void:
	if not _test_torso_basis():
		quit(1)
	if not _test_neck_head_pairs():
		quit(1)
	if not _test_parent_local_arm():
		quit(1)
	if not _test_debug_layout_anchor():
		quit(1)
	if not _test_resolve_landmark_keeps_spread():
		quit(1)
	print("test_pose_retarget: all passed")
	quit(0)