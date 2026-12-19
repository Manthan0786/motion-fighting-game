extends RefCounted
class_name PoseGeometryGuard
## Reject collapsed / degenerate landmark geometry (no scale guessing).

const StatureRes = preload("res://scripts/pose/pose_stature.gd")
const BoneMapRes = preload("res://scripts/pose/pose_bone_map.gd")

const MIN_SHOULDER_SPAN: float = 0.07
const MIN_SEGMENT_LEN: float = 0.04
const MIN_SPINE_LEN: float = 0.08


static func calibration_report(positions: Dictionary) -> Dictionary:
	positions = StatureRes.enrich_landmarks(positions)
	var profile := StatureRes.quality_report(positions)
	var out := {
		"ok": false,
		"message": profile.get("message", "Pose not usable"),
		"upper_body_only": profile.get("mode", "") == "upper_body",
	}
	if not profile.get("upper_body_ok", false):
		return out
	if not _shoulder_span_ok(positions):
		out["message"] = "Shoulders too close or missing — face the camera"
		return out
	if not _spine_ok(positions):
		out["message"] = "Torso spine/root too collapsed — stand or sit upright"
		return out
	if not _arm_segments_ok(positions):
		out["message"] = "Arm landmarks collapsed — show elbows and wrists"
		return out
	if profile.get("mode", "") == "full":
		if not _leg_segments_ok(positions):
			out["message"] = "Leg landmarks collapsed — show hips to feet"
			return out
	# Upper-body / seated sessions: legs optional; do not infer missing feet.
	out["ok"] = true
	out["message"] = ""
	return out


static func calibration_acceptable(positions: Dictionary) -> bool:
	return calibration_report(positions).get("ok", false)


## Live tracking: block drive when geometry collapses; never rewrite neutral reference.
static func tracking_geometry_ok(positions: Dictionary, upper_only: bool) -> bool:
	positions = StatureRes.enrich_landmarks(positions)
	if not StatureRes.upper_body_ok(positions):
		return false
	if not _shoulder_span_ok(positions):
		return false
	if not _spine_ok(positions):
		return false
	if not _arm_segments_ok(positions):
		return false
	if upper_only:
		return true
	return _leg_segments_ok(positions)


static func _shoulder_span_ok(positions: Dictionary) -> bool:
	if not positions.has("left_shoulder") or not positions.has("right_shoulder"):
		return false
	var span: float = (positions["right_shoulder"] as Vector3).distance_to(
		positions["left_shoulder"] as Vector3
	)
	return span >= MIN_SHOULDER_SPAN


static func _spine_ok(positions: Dictionary) -> bool:
	if positions.has("root") and positions.has("spine"):
		return (positions["spine"] as Vector3).distance_to(positions["root"] as Vector3) >= MIN_SPINE_LEN
	if positions.has("center_shoulder") and positions.has("spine"):
		return (positions["center_shoulder"] as Vector3).distance_to(positions["spine"] as Vector3) >= MIN_SEGMENT_LEN
	return positions.has("spine") and positions.has("head")


static func _arm_segments_ok(positions: Dictionary) -> bool:
	for side in ["left", "right"]:
		var sh := "%s_shoulder" % side
		var el := "%s_elbow" % side
		var wr := "%s_wrist" % side
		if not positions.has(sh) or not positions.has(el) or not positions.has(wr):
			return false
		if (positions[el] as Vector3).distance_to(positions[sh] as Vector3) < MIN_SEGMENT_LEN:
			return false
		if (positions[wr] as Vector3).distance_to(positions[el] as Vector3) < MIN_SEGMENT_LEN:
			return false
	return true


static func _leg_segments_ok(positions: Dictionary) -> bool:
	for side in ["left", "right"]:
		var hip := "%s_hip" % side
		var knee := "%s_knee" % side
		var ankle := "%s_ankle" % side
		if not positions.has(hip) or not positions.has(knee) or not positions.has(ankle):
			return false
		if (positions[knee] as Vector3).distance_to(positions[hip] as Vector3) < MIN_SEGMENT_LEN:
			return false
		if (positions[ankle] as Vector3).distance_to(positions[knee] as Vector3) < MIN_SEGMENT_LEN:
			return false
	return true


static func bone_segment_length(positions: Dictionary, bone_name: String) -> float:
	if not BoneMapRes.DIRECTION_BONES.has(bone_name):
		return 0.0
	var pair: Array = BoneMapRes.DIRECTION_BONES[bone_name]
	if not positions.has(pair[0]) or not positions.has(pair[1]):
		return 0.0
	return (positions[pair[1]] as Vector3).distance_to(positions[pair[0]] as Vector3)