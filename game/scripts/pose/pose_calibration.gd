extends Node
## Session neutral pose offsets (per joint).

const PosePacketRes = preload("res://scripts/pose/pose_packet.gd")
const StatureRes = preload("res://scripts/pose/pose_stature.gd")
const GeometryGuard = preload("res://scripts/pose/pose_geometry_guard.gd")

var last_reject_message: String = ""

var calibrated: bool = false
## True only after `capture_now` (button / training step), not auto-ingest.
var explicit_neutral_captured: bool = false
var neutral: Dictionary = {}  # joint -> Vector3

@export var sample_frames_required: int = 15

var _samples: Array[Dictionary] = []

func reset() -> void:
	calibrated = false
	explicit_neutral_captured = false
	neutral.clear()
	_samples.clear()
	_set_mirror_tracking(false)

func ingest_packet(packet) -> void:
	if int(packet.tracking_state) == int(PosePacketRes.TrackingState.LOST):
		return
	for jname in packet.joints.keys():
		var j = packet.joints[jname]
		if not j.get("valid", false):
			continue
		if not neutral.has(jname):
			neutral[jname] = Vector3.ZERO
		var pos := _joint_to_position(j)
		if not calibrated:
			_samples.append(packet.joints.duplicate(true))
			if _samples.size() >= sample_frames_required:
				_finalize_neutral()

func _finalize_neutral() -> void:
	var sums: Dictionary = {}
	var counts: Dictionary = {}
	for sample in _samples:
		for jname in sample.keys():
			var j = sample[jname]
			if not j.get("valid", false):
				continue
			var pos := _joint_to_position(j)
			if not sums.has(jname):
				sums[jname] = Vector3.ZERO
				counts[jname] = 0
			sums[jname] += pos
			counts[jname] += 1
	for jname in sums.keys():
		if counts[jname] > 0:
			neutral[jname] = sums[jname] / float(counts[jname])
	calibrated = true
	_samples.clear()


func capture_now(packet) -> bool:
	var candidate := _positions_from_packet(packet)
	var anchored := _anchor_root(candidate.duplicate(true))
	if not GeometryGuard.calibration_acceptable(anchored):
		var report: Dictionary = GeometryGuard.calibration_report(anchored)
		last_reject_message = str(report.get("message", "Calibration rejected"))
		return false
	last_reject_message = ""
	reset()
	for jname in candidate.keys():
		neutral[jname] = candidate[jname]
	calibrated = true
	explicit_neutral_captured = true
	_samples.clear()
	_set_mirror_tracking(true)
	return true


func _positions_from_packet(packet) -> Dictionary:
	var out: Dictionary = {}
	for jname in packet.joints.keys():
		var j = packet.joints[jname]
		if not j.get("valid", false):
			continue
		out[jname] = _joint_to_position(j)
	return StatureRes.enrich_landmarks(out)


func _anchor_root(positions: Dictionary) -> Dictionary:
	if not positions.has("root"):
		return positions
	var origin: Vector3 = positions["root"] as Vector3
	var out: Dictionary = {}
	for key in positions.keys():
		out[key] = (positions[key] as Vector3) - origin
	return out


func tracking_enabled() -> bool:
	return calibrated and explicit_neutral_captured


func corrected_position(jname: String, raw: Vector3) -> Vector3:
	if calibrated and neutral.has(jname):
		return raw - (neutral[jname] as Vector3)
	return raw


## Full landmark coords for bone directions / debug (not delta-only).
func resolve_landmark(jname: String, raw: Vector3) -> Vector3:
	if tracking_enabled() and neutral.has(jname):
		return (neutral[jname] as Vector3) + corrected_position(jname, raw)
	return raw

func _joint_to_position(j: Dictionary) -> Vector3:
	return Vector3(float(j["x"]), float(j["y"]), -float(j["z"]))


func set_mirror_tracking_flag(enabled: bool) -> void:
	_set_mirror_tracking(enabled)


func _set_mirror_tracking(enabled: bool) -> void:
	var st: SceneTree = Engine.get_main_loop() as SceneTree
	if st == null:
		return
	var bus: Node = st.root.get_node_or_null("PoseBus")
	if bus != null and bus.has_method("set_mirror_tracking"):
		bus.call("set_mirror_tracking", enabled)