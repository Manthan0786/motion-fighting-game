extends RefCounted
class_name PoseRigSpace
## Landmark space → character rig basis and parent-local directions.

## Bones solved in parent-before-child order.
const SOLVE_ORDER: PackedStringArray = [
	"spine", "neck", "head",
	"left_upper_arm", "left_forearm",
	"right_upper_arm", "right_forearm",
	"left_upper_leg", "left_lower_leg",
	"right_upper_leg", "right_lower_leg",
]


static func _pos(positions: Dictionary, key: String) -> Vector3:
	return positions[key] as Vector3


static func character_basis(positions: Dictionary) -> Basis:
	if not positions.has("root") or not positions.has("spine"):
		if positions.has("left_shoulder") and positions.has("right_shoulder"):
			var y: Vector3 = Vector3.UP
			if positions.has("center_shoulder"):
				var pelvis: Vector3
				if positions.has("left_hip") and positions.has("right_hip"):
					pelvis = (_pos(positions, "left_hip") + _pos(positions, "right_hip")) * 0.5
				else:
					pelvis = _pos(positions, "center_shoulder") + Vector3.DOWN * 0.2
				y = (_pos(positions, "center_shoulder") - pelvis).normalized()
			var x: Vector3 = (
				_pos(positions, "right_shoulder") - _pos(positions, "left_shoulder")
			).normalized()
			return _orthonormal_basis(x, y)
		return Basis.IDENTITY
	var y_up: Vector3 = (_pos(positions, "spine") - _pos(positions, "root"))
	if y_up.length_squared() < 0.0004:
		if positions.has("center_shoulder") and positions.has("left_shoulder"):
			y_up = _pos(positions, "center_shoulder") - _pos(positions, "root")
	if y_up.length_squared() < 0.0004:
		y_up = Vector3.UP
	else:
		y_up = y_up.normalized()
	var x_right: Vector3 = Vector3.RIGHT
	if positions.has("left_shoulder") and positions.has("right_shoulder"):
		x_right = (
			_pos(positions, "right_shoulder") - _pos(positions, "left_shoulder")
		).normalized()
	elif positions.has("left_hip") and positions.has("right_hip"):
		x_right = (_pos(positions, "right_hip") - _pos(positions, "left_hip")).normalized()
	return _orthonormal_basis(x_right, y_up)


static func _orthonormal_basis(x_hint: Vector3, y_up: Vector3) -> Basis:
	var y: Vector3 = y_up.normalized()
	var z: Vector3 = x_hint.cross(y)
	if z.length_squared() < 0.0001:
		z = Vector3.FORWARD
	z = z.normalized()
	var x: Vector3 = y.cross(z).normalized()
	return Basis(x, y, z)


## World-space segment direction expressed in parent bone's global basis.
static func direction_in_parent_space(
	global_dir: Vector3,
	parent_global_basis: Basis,
) -> Vector3:
	if global_dir.length_squared() < 0.0001:
		return Vector3.ZERO
	var d: Vector3 = global_dir.normalized()
	return (parent_global_basis.inverse() * d).normalized()


static func parent_global_basis(skeleton: Skeleton3D, bone_id: int, root_basis: Basis) -> Basis:
	var parent_id: int = skeleton.get_bone_parent(bone_id)
	if parent_id < 0:
		return root_basis
	return skeleton.get_bone_global_pose(parent_id).basis


## Parent-local bone rest offset direction (rest.origin = parent→child pivot).
static func rest_axis_parent_local(skeleton: Skeleton3D, bone_id: int) -> Vector3:
	var off: Vector3 = skeleton.get_bone_rest(bone_id).origin
	if off.length_squared() < 0.0001:
		return Vector3.ZERO
	return off.normalized()


static func segment_direction(positions: Dictionary, from_j: String, to_j: String) -> Vector3:
	if not positions.has(from_j) or not positions.has(to_j):
		return Vector3.ZERO
	var delta: Vector3 = (positions[to_j] as Vector3) - (positions[from_j] as Vector3)
	if delta.length_squared() < 0.0001:
		return Vector3.ZERO
	return delta.normalized()


static func basis_quality(b: Basis) -> float:
	return absf(b.determinant())