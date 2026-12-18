extends RefCounted
class_name PoseBoneMap
## Sparse landmark → bone direction pairs (Vision-style names).

## Each entry: bone_name -> [start_joint, end_joint]
const DIRECTION_BONES: Dictionary = {
	"spine": ["root", "spine"],
	"neck": ["spine", "center_shoulder"],
	"head": ["center_shoulder", "head"],
	"left_upper_arm": ["left_shoulder", "left_elbow"],
	"left_forearm": ["left_elbow", "left_wrist"],
	"right_upper_arm": ["right_shoulder", "right_elbow"],
	"right_forearm": ["right_elbow", "right_wrist"],
	"left_upper_leg": ["left_hip", "left_knee"],
	"left_lower_leg": ["left_knee", "left_ankle"],
	"right_upper_leg": ["right_hip", "right_knee"],
	"right_lower_leg": ["right_knee", "right_ankle"],
}

const REST_DIRECTIONS: Dictionary = {
	"spine": Vector3(0, 1, 0),
	"neck": Vector3(0, 1, 0),
	"head": Vector3(0, 1, 0),
	"left_upper_arm": Vector3(-1, 0, 0),
	"left_forearm": Vector3(-1, 0, 0),
	"right_upper_arm": Vector3(1, 0, 0),
	"right_forearm": Vector3(1, 0, 0),
	"left_upper_leg": Vector3(0, -1, 0),
	"left_lower_leg": Vector3(0, -1, 0),
	"right_upper_leg": Vector3(0, -1, 0),
	"right_lower_leg": Vector3(0, -1, 0),
}