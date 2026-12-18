extends RefCounted
class_name PoseLandmarkLayout
## Landmark points → side-by-side debug rig space (matches PoseSkeleton hips height).

const StatureRes = preload("res://scripts/pose/pose_stature.gd")

## Local Y for anchored root (see FighterHumanoidVisual hips rest).
const RIG_HIPS_Y: float = 0.92


static func packet_to_joint_positions(packet, calibration) -> Dictionary:
	var out: Dictionary = {}
	for jname in packet.joints.keys():
		var j = packet.joints[jname]
		if not j.get("valid", false):
			continue
		var raw := Vector3(float(j["x"]), float(j["y"]), -float(j["z"]))
		if calibration != null and calibration.tracking_enabled():
			raw = calibration.corrected_position(jname, raw)
		out[jname] = raw
	return out


static func to_debug_rig_space(positions: Dictionary) -> Dictionary:
	var enriched: Dictionary = StatureRes.enrich_landmarks(positions)
	if enriched.is_empty():
		return enriched
	var origin: Vector3 = Vector3.ZERO
	if enriched.has("root"):
		origin = enriched["root"] as Vector3
	elif enriched.has("spine"):
		origin = enriched["spine"] as Vector3
	var rig: Dictionary = {}
	for key in enriched.keys():
		rig[key] = (enriched[key] as Vector3) - origin + Vector3(0, RIG_HIPS_Y, 0)
	return rig