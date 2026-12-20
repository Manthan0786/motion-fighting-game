extends RefCounted
class_name PoseStature
## Standing / seated heuristics on calibrated landmark positions (y up).

const MIN_LEG_VERTICAL: float = 0.42
const MAX_KNEE_HIP_DROP: float = 0.28
const MIN_FULL_BODY_JOINTS: int = 10
const MIN_UPPER_JOINTS: int = 5

const UPPER_REQUIRED: PackedStringArray = [
	"left_shoulder", "right_shoulder", "left_wrist", "right_wrist", "spine", "head", "center_shoulder",
]


static func quality_report(positions: Dictionary) -> Dictionary:
	positions = enrich_landmarks(positions)
	var out := {
		"ok": false,
		"standing": false,
		"seated": false,
		"full_body": false,
		"upper_body_ok": false,
		"mode": "none",
		"message": "Keep torso and hands in camera frame",
	}
	if positions.is_empty():
		return out
	out["full_body"] = positions.size() >= MIN_FULL_BODY_JOINTS
	out["standing"] = is_standing(positions)
	out["seated"] = is_seated(positions)
	out["upper_body_ok"] = upper_body_ok(positions)
	if out["standing"] and out["full_body"]:
		out["mode"] = "full"
		out["message"] = ""
		out["ok"] = true
	elif out["full_body"] and _single_leg_lift_standing(positions):
		out["mode"] = "full"
		out["standing"] = true
		out["message"] = ""
		out["ok"] = true
	elif out["upper_body_ok"]:
		out["mode"] = "upper_body"
		out["ok"] = true
		if out["seated"]:
			out["message"] = "Seated OK — keep torso and hands in frame"
		else:
			out["message"] = "Upper body visible — seated or partial frame OK"
	else:
		out["message"] = "Show shoulders, arms, and head in camera"
	return out


static func tracking_profile(positions: Dictionary) -> Dictionary:
	return quality_report(enrich_landmarks(positions))


static func enrich_landmarks(positions: Dictionary) -> Dictionary:
	var p: Dictionary = positions.duplicate(true)
	if not p.has("center_shoulder") and p.has("left_shoulder") and p.has("right_shoulder"):
		p["center_shoulder"] = (p["left_shoulder"] + p["right_shoulder"]) * 0.5
	if not p.has("spine") and p.has("center_shoulder"):
		p["spine"] = p["center_shoulder"] + Vector3(0, -0.12, 0)
	if not p.has("root"):
		if p.has("left_hip") and p.has("right_hip"):
			p["root"] = (p["left_hip"] + p["right_hip"]) * 0.5
		elif p.has("spine"):
			p["root"] = p["spine"] + Vector3(0, -0.22, 0)
	return p


static func upper_body_ok(positions: Dictionary) -> bool:
	var count := 0
	for j in UPPER_REQUIRED:
		if positions.has(j):
			count += 1
	return count >= MIN_UPPER_JOINTS


static func is_seated(positions: Dictionary) -> bool:
	if is_standing(positions):
		return false
	if positions.has("left_hip") and positions.has("left_knee"):
		var drop: float = positions["left_hip"].y - positions["left_knee"].y
		if drop < MAX_KNEE_HIP_DROP:
			return true
	if positions.has("left_hip") and positions.has("left_ankle"):
		if positions["left_hip"].y - positions["left_ankle"].y < MIN_LEG_VERTICAL * 0.55:
			return true
	return upper_body_ok(positions) and not is_standing(positions)


static func is_standing(positions: Dictionary) -> bool:
	if not _leg_vertical(positions, "left") or not _leg_vertical(positions, "right"):
		return false
	if not positions.has("left_knee") or not positions.has("left_hip"):
		return false
	var knee_drop: float = positions["left_hip"].y - positions["left_knee"].y
	if _crouch_standing(positions):
		return true
	if knee_drop < MAX_KNEE_HIP_DROP:
		return false
	if positions.has("head") and positions.has("root"):
		if positions["head"].y < positions["root"].y + 0.55:
			return false
	return true


static func is_neutral_relaxed(positions: Dictionary) -> bool:
	return is_neutral_upper_body(positions, true)


static func is_neutral_upper_body(positions: Dictionary, allow_seated_lap: bool = true) -> bool:
	if not positions.has("left_wrist") or not positions.has("right_wrist"):
		return false
	if not positions.has("left_shoulder") or not positions.has("right_shoulder"):
		return false
	var lw: Vector3 = positions["left_wrist"]
	var rw: Vector3 = positions["right_wrist"]
	var ls: Vector3 = positions["left_shoulder"]
	var rs: Vector3 = positions["right_shoulder"]
	if lw.y > ls.y + 0.22 or rw.y > rs.y + 0.22:
		return false
	var torso_y: float = _ref_y(positions, ["spine", "root"], 1.2)
	if allow_seated_lap:
		if lw.y < torso_y - 0.75 or rw.y < torso_y - 0.75:
			return false
	else:
		var hip_y: float = _ref_y(positions, ["root", "spine"], 1.0)
		if lw.y < hip_y - 0.35 or rw.y < hip_y - 0.35:
			return false
	return abs(lw.x - ls.x) < 0.55 and abs(rw.x - rs.x) < 0.55


## One leg raised (knee above hip) while the other leg stays planted — still solve full skeleton.
static func _single_leg_lift_standing(positions: Dictionary) -> bool:
	for lifted in ["left", "right"]:
		var support := "right" if lifted == "left" else "left"
		var hip_k := "%s_hip" % lifted
		var knee_k := "%s_knee" % lifted
		if not positions.has(hip_k) or not positions.has(knee_k):
			continue
		var hip_y: float = (positions[hip_k] as Vector3).y
		var knee_y: float = (positions[knee_k] as Vector3).y
		if knee_y <= hip_y - 0.06:
			continue
		if not _leg_vertical(positions, support):
			continue
		if positions.has("head") and positions.has("root"):
			if (positions["head"] as Vector3).y < (positions["root"] as Vector3).y + 0.55:
				continue
		return true
	return false


static func _crouch_standing(positions: Dictionary) -> bool:
	if not positions.has("left_hip") or not positions.has("left_knee"):
		return false
	if not _leg_vertical(positions, "left") or not _leg_vertical(positions, "right"):
		return false
	var knee_drop: float = (positions["left_hip"] as Vector3).y - (positions["left_knee"] as Vector3).y
	return knee_drop >= 0.14 and knee_drop <= MAX_KNEE_HIP_DROP + 0.08


static func _leg_vertical(positions: Dictionary, side: String) -> bool:
	var hip := "%s_hip" % side
	var ankle := "%s_ankle" % side
	if not positions.has(hip) or not positions.has(ankle):
		return false
	return positions[hip].y - positions[ankle].y >= MIN_LEG_VERTICAL


static func _ref_y(positions: Dictionary, keys: Array, fallback: float) -> float:
	for k in keys:
		if positions.has(k):
			return positions[k].y
	return fallback