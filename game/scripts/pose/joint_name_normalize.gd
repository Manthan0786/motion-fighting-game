extends RefCounted
class_name JointNameNormalize

static func vision_to_short(vision_name: String) -> String:
	var s := vision_name
	if s.begins_with("human_"):
		s = s.substr(6)
	if s.ends_with("_3D"):
		s = s.substr(0, s.length() - 3)
	return s

static func expand_positions(joints: Dictionary) -> Dictionary:
	var out := joints.duplicate(true)
	for jname in joints.keys():
		var short := vision_to_short(str(jname))
		if short != jname:
			out[short] = joints[jname]
		if str(jname) == "human_root_3D":
			out["root"] = joints[jname]
	return out