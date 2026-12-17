extends RefCounted
## JSON → PosePacket (docs/UDP_PROTOCOL.md).

const PACKET := preload("res://scripts/pose/pose_packet.gd")

static func parse_json(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK:
		return {"ok": false, "reject_reason": "invalid_json", "packet": null}
	var data = json.data
	if typeof(data) != TYPE_DICTIONARY:
		return {"ok": false, "reject_reason": "not_object", "packet": null}

	if not data.has("version") or int(data["version"]) != PACKET.PROTOCOL_VERSION:
		return {"ok": false, "reject_reason": "bad_version", "packet": null}

	for key in ["seq", "capture_timestamp_ns", "send_timestamp_ns", "camera_id", "pose_mode", "tracking_state", "joints"]:
		if not data.has(key):
			return {"ok": false, "reject_reason": "missing_%s" % key, "packet": null}

	var joints_data = data["joints"]
	if typeof(joints_data) != TYPE_DICTIONARY:
		return {"ok": false, "reject_reason": "joints_not_object", "packet": null}

	var p = PACKET.new()
	p.version = int(data["version"])
	p.seq = int(data["seq"])
	p.capture_timestamp_ns = int(data["capture_timestamp_ns"])
	p.send_timestamp_ns = int(data["send_timestamp_ns"])
	p.camera_id = str(data["camera_id"])
	p.pose_mode = str(data["pose_mode"])
	p.tracking_state = PACKET.tracking_state_from_string(str(data["tracking_state"]))

	for jname in joints_data.keys():
		var jr = joints_data[jname]
		if typeof(jr) != TYPE_DICTIONARY:
			return {"ok": false, "reject_reason": "joint_not_object", "packet": null}
		if not jr.has("x") or not jr.has("y") or not jr.has("z") or not jr.has("valid"):
			return {"ok": false, "reject_reason": "joint_missing_fields", "packet": null}
		var entry := {
			"x": float(jr["x"]),
			"y": float(jr["y"]),
			"z": float(jr["z"]),
			"valid": bool(jr["valid"]),
		}
		if jr.has("confidence"):
			entry["confidence"] = float(jr["confidence"])
		p.joints[str(jname)] = entry

	return {"ok": true, "packet": p, "reject_reason": ""}