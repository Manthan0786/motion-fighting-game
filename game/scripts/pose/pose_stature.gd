extends RefCounted
class_name PoseStature
## Standing / seated heuristics on calibrated landmark positions (y up).

const MIN_LEG_VERTICAL: float = 0.42
const MAX_KNEE_HIP_DROP: float = 0.28
const MIN_FULL_BODY_JOINTS: int = 10

static func quality_report(positions: Dictionary) -> Dictionary:
	var out := {
		"ok": false,
		"standing": false,
		"full_body": false,
		"message": "Stand up — full body in frame",
	}
	if positions.is_empty():
		return out
	out["full_body"] = positions.size() >= MIN_FULL_BODY_JOINTS
	out["standing"] = is_standing(positions)
	if not out["full_body"]:
		out["message"] = "Stand back — show head to feet in camera"
	elif not out["standing"]:
		out["message"] = "Stand up (not seated) — hips above knees"
	else:
		out["message"] = ""
		out["ok"] = true
	return out


static func is_standing(positions: Dictionary) -> bool:
	if not _leg_vertical(positions, "left") or not _leg_vertical(positions, "right"):
		return false
	if not positions.has("left_knee") or not positions.has("left_hip"):
		return false
	var knee_drop: float = positions["left_hip"].y - positions["left_knee"].y
	if knee_drop < MAX_KNEE_HIP_DROP:
		return false
	if positions.has("head") and positions.has("root"):
		if positions["head"].y < positions["root"].y + 0.55:
			return false
	return true


static func is_neutral_relaxed(positions: Dictionary) -> bool:
	if not positions.has("left_wrist") or not positions.has("right_wrist"):
		return false
	if not positions.has("left_shoulder") or not positions.has("right_shoulder"):
		return false
	var lw: Vector3 = positions["left_wrist"]
	var rw: Vector3 = positions["right_wrist"]
	var ls: Vector3 = positions["left_shoulder"]
	var rs: Vector3 = positions["right_shoulder"]
	var hip_y: float = _ref_y(positions, ["root", "spine"], 1.0)
	if lw.y > ls.y + 0.18 or rw.y > rs.y + 0.18:
		return false
	if lw.y < hip_y - 0.35 or rw.y < hip_y - 0.35:
		return false
	return abs(lw.x - ls.x) < 0.45 and abs(rw.x - rs.x) < 0.45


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