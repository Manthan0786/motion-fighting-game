extends RefCounted
## JSON → PosePacket (Swift tracker schema).

const PACKET := preload("res://scripts/pose/pose_packet.gd")

static func parse_json(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK:
		return {"ok": false, "reject_reason": "invalid_json", "packet": null}
	var data = json.data
	if typeof(data) != TYPE_DICTIONARY:
		return {"ok": false, "reject_reason": "not_object", "packet": null}

	# Swift tracker schema
	if data.has("protocol_version"):
		return _parse_swift(data)
	# Legacy stub (pre-merge Godot spike)
	if data.has("version"):
		return _parse_legacy(data)
	return {"ok": false, "reject_reason": "unknown_schema", "packet": null}


static func _parse_swift(data: Dictionary) -> Dictionary:
	if int(data.get("protocol_version", -1)) != PACKET.PROTOCOL_VERSION:
		return {"ok": false, "reject_reason": "bad_version", "packet": null}
	for key in ["sequence", "timestamp_monotonic_s", "pose_mode", "tracking_state", "joints"]:
		if not data.has(key):
			return {"ok": false, "reject_reason": "missing_%s" % key, "packet": null}

	var joints_data = data["joints"]
	if typeof(joints_data) != TYPE_ARRAY:
		return {"ok": false, "reject_reason": "joints_not_array", "packet": null}

	var p = PACKET.new()
	p.version = int(data["protocol_version"])
	p.seq = int(data["sequence"])
	p.capture_timestamp_s = float(data["timestamp_monotonic_s"])
	p.send_timestamp_s = float(data.get("send_timestamp_monotonic_s", p.capture_timestamp_s))
	p.capture_timestamp_ns = int(p.capture_timestamp_s * 1_000_000_000.0)
	p.send_timestamp_ns = int(p.send_timestamp_s * 1_000_000_000.0)
	p.camera_id = str(data.get("camera_unique_id", ""))
	p.pose_mode = str(data["pose_mode"])
	p.tracking_state = PACKET.tracking_state_from_string(str(data["tracking_state"]))
	p.calibration_applied = bool(data.get("calibration_applied", false))

	for entry in joints_data:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		if not entry.has("name"):
			continue
		var jname := str(entry["name"])
		p.joints[jname] = {
			"x": float(entry.get("x", 0.0)),
			"y": float(entry.get("y", 0.0)),
			"z": float(entry.get("z", 0.0)),
			"valid": bool(entry.get("valid", false)),
		}
		if entry.has("confidence"):
			p.joints[jname]["confidence"] = float(entry["confidence"])
	return {"ok": true, "packet": p, "reject_reason": ""}


static func _parse_legacy(data: Dictionary) -> Dictionary:
	if int(data["version"]) != PACKET.PROTOCOL_VERSION:
		return {"ok": false, "reject_reason": "bad_version", "packet": null}
	var p = PACKET.new()
	p.version = int(data["version"])
	p.seq = int(data["seq"])
	p.capture_timestamp_ns = int(data["capture_timestamp_ns"])
	p.send_timestamp_ns = int(data["send_timestamp_ns"])
	p.capture_timestamp_s = float(p.capture_timestamp_ns) / 1_000_000_000.0
	p.send_timestamp_s = float(p.send_timestamp_ns) / 1_000_000_000.0
	p.camera_id = str(data["camera_id"])
	p.pose_mode = str(data["pose_mode"])
	p.tracking_state = PACKET.tracking_state_from_string(str(data["tracking_state"]))
	var joints_data = data["joints"]
	if typeof(joints_data) != TYPE_DICTIONARY:
		return {"ok": false, "reject_reason": "joints_not_object", "packet": null}
	for jname in joints_data.keys():
		var jr = joints_data[jname]
		p.joints[str(jname)] = {
			"x": float(jr["x"]),
			"y": float(jr["y"]),
			"z": float(jr["z"]),
			"valid": bool(jr["valid"]),
		}
	return {"ok": true, "packet": p, "reject_reason": ""}