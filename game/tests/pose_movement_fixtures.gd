extends RefCounted
## Synthetic landmark poses for seated / standing movement regression.

const Stature = preload("res://scripts/pose/pose_stature.gd")


static func upright_seated_hands_down() -> Dictionary:
	return Stature.enrich_landmarks({
		"root": Vector3(0, 1.02, 0),
		"spine": Vector3(0, 1.28, 0),
		"center_shoulder": Vector3(0, 1.38, 0),
		"head": Vector3(0, 1.62, 0),
		"left_shoulder": Vector3(-0.2, 1.35, 0),
		"right_shoulder": Vector3(0.2, 1.35, 0),
		"left_elbow": Vector3(-0.24, 1.12, 0),
		"right_elbow": Vector3(0.24, 1.12, 0),
		"left_wrist": Vector3(-0.22, 0.98, 0),
		"right_wrist": Vector3(0.22, 0.98, 0),
	})


static func seated_missing_legs() -> Dictionary:
	return upright_seated_hands_down()


static func standing_neutral() -> Dictionary:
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


static func with_head_tilt(base: Dictionary, pitch: float) -> Dictionary:
	var p := base.duplicate(true)
	if p.has("head"):
		p["head"] = (p["head"] as Vector3) + Vector3(0, sin(pitch) * 0.08, cos(pitch) * 0.06)
	return p


static func with_torso_lean(base: Dictionary, forward: float) -> Dictionary:
	var p := base.duplicate(true)
	var d := Vector3(0, 0, forward)
	for k in ["spine", "center_shoulder", "head", "left_shoulder", "right_shoulder"]:
		if p.has(k):
			p[k] = (p[k] as Vector3) + d
	return p


static func raise_left_shoulder(base: Dictionary, dy: float = 0.38) -> Dictionary:
	var p := base.duplicate(true)
	p["left_elbow"] = (p["left_elbow"] as Vector3) + Vector3(0, dy, 0)
	p["left_wrist"] = (p["left_wrist"] as Vector3) + Vector3(0, dy - 0.05, 0)
	return p


static func raise_right_shoulder(base: Dictionary, dy: float = 0.38) -> Dictionary:
	var p := base.duplicate(true)
	p["right_elbow"] = (p["right_elbow"] as Vector3) + Vector3(0, dy, 0)
	p["right_wrist"] = (p["right_wrist"] as Vector3) + Vector3(0, dy - 0.05, 0)
	return p


static func bend_left_elbow(base: Dictionary) -> Dictionary:
	var p := base.duplicate(true)
	var s: Vector3 = p["left_shoulder"] as Vector3
	var e: Vector3 = p["left_elbow"] as Vector3
	var upper: Vector3 = (e - s).normalized()
	p["left_wrist"] = e - upper * 0.12 + Vector3(-0.04, 0, 0.03)
	return p


static func bend_right_elbow(base: Dictionary) -> Dictionary:
	var p := base.duplicate(true)
	var s: Vector3 = p["right_shoulder"] as Vector3
	var e: Vector3 = p["right_elbow"] as Vector3
	var upper: Vector3 = (e - s).normalized()
	p["right_wrist"] = e - upper * 0.12 + Vector3(0.04, 0, 0.03)
	return p


static func crouch_standing(base: Dictionary) -> Dictionary:
	var p := base.duplicate(true)
	var torso_drop: float = 0.42
	var hip_drop: float = 0.22
	for k in [
		"spine", "head", "left_shoulder", "right_shoulder",
		"left_elbow", "right_elbow", "left_wrist", "right_wrist",
	]:
		if p.has(k):
			p[k] = (p[k] as Vector3) + Vector3(0, -torso_drop, 0.04)
	for k in ["left_hip", "right_hip"]:
		if p.has(k):
			p[k] = (p[k] as Vector3) + Vector3(0, -hip_drop, 0.03)
	if p.has("root"):
		p["root"] = (p["root"] as Vector3) + Vector3(0, -hip_drop, 0.03)
	var lk: Vector3 = p["left_knee"] as Vector3
	var rk: Vector3 = p["right_knee"] as Vector3
	p["left_knee"] = lk + Vector3(0, -0.16, 0.28)
	p["right_knee"] = rk + Vector3(0, -0.16, 0.28)
	return p


static func lift_left_leg(base: Dictionary) -> Dictionary:
	var p := base.duplicate(true)
	p["left_knee"] = (p["left_knee"] as Vector3) + Vector3(0, 0.55, 0.12)
	p["left_ankle"] = (p["left_ankle"] as Vector3) + Vector3(0, 0.68, 0.16)
	return p


static func lift_right_leg(base: Dictionary) -> Dictionary:
	var p := base.duplicate(true)
	p["right_knee"] = (p["right_knee"] as Vector3) + Vector3(0, 0.55, 0.12)
	p["right_ankle"] = (p["right_ankle"] as Vector3) + Vector3(0, 0.68, 0.16)
	return p


static func combined_lunge_armraise(base: Dictionary) -> Dictionary:
	var p := raise_left_shoulder(base, 0.32)
	p = lift_right_leg(p)
	p["spine"] = (p["spine"] as Vector3) + Vector3(0, 0, 0.06)
	return p


static func packet_from_landmarks(landmarks: Dictionary):
	var PosePacket = preload("res://scripts/pose/pose_packet.gd")
	var pkt = PosePacket.new()
	pkt.tracking_state = PosePacket.TrackingState.OK
	for jname in landmarks.keys():
		var v: Vector3 = landmarks[jname]
		pkt.joints[jname] = {"x": v.x, "y": v.y, "z": -v.z, "valid": true}
	return pkt