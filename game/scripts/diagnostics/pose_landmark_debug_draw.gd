extends Node3D
## Side-by-side landmark stick figure in rig anchor space (mirror hips height).

const BoneMapRes = preload("res://scripts/pose/pose_bone_map.gd")
const LayoutRes = preload("res://scripts/pose/pose_landmark_layout.gd")
const PoseCalibrationRes = preload("res://scripts/pose/pose_calibration.gd")

@export var side_offset: Vector3 = Vector3(-1.35, 0, 0)
@export var joint_radius: float = 0.028
@export var line_radius: float = 0.012

var _root: Node3D
var _joint_meshes: Dictionary = {}
var _line_mesh: MeshInstance3D
var _hint: Label3D


func _ready() -> void:
	_root = Node3D.new()
	_root.name = "LandmarkRoot"
	_root.position = side_offset
	add_child(_root)
	_line_mesh = MeshInstance3D.new()
	_line_mesh.name = "BoneLines"
	_root.add_child(_line_mesh)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.95, 0.55, 1)
	mat.emission_enabled = true
	mat.emission = Color(0.1, 0.45, 0.25)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_mesh.material_override = mat
	_hint = Label3D.new()
	_hint.name = "CalibrateHint"
	_hint.text = "Press C — calibrate neutral"
	_hint.font_size = 28
	_hint.position = Vector3(0, 1.55, 0.15)
	_hint.modulate = Color(1.0, 0.92, 0.35)
	_hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_root.add_child(_hint)
	var bus := _pose_bus()
	if bus != null and bus.has_signal("pose_received"):
		if not bus.pose_received.is_connected(_on_pose):
			bus.pose_received.connect(_on_pose)


func _pose_bus() -> Node:
	var st := Engine.get_main_loop()
	if st == null:
		return null
	return st.root.get_node_or_null("PoseBus")


func _on_pose(packet) -> void:
	var calibration := _find_calibration()
	var raw_positions := LayoutRes.packet_to_joint_positions(packet, calibration)
	var positions := LayoutRes.to_debug_rig_space(raw_positions)
	_draw_landmarks(positions, calibration != null and calibration.tracking_enabled())


func _find_calibration() -> PoseCalibrationRes:
	var vis := get_parent()
	if vis == null:
		return null
	return vis.get_node_or_null("PoseCalibration") as PoseCalibrationRes


func _draw_landmarks(positions: Dictionary, calibrated: bool) -> void:
	_hint.visible = not calibrated
	if positions.is_empty():
		for jname in _joint_meshes.keys():
			_joint_meshes[jname].visible = false
		_line_mesh.mesh = null
		return
	var used_joints: Dictionary = {}
	for bone_name in BoneMapRes.DIRECTION_BONES.keys():
		var pair: Array = BoneMapRes.DIRECTION_BONES[bone_name]
		if not positions.has(pair[0]) or not positions.has(pair[1]):
			continue
		used_joints[pair[0]] = true
		used_joints[pair[1]] = true
	for jname in used_joints.keys():
		_ensure_joint_mesh(jname)
		var m: MeshInstance3D = _joint_meshes[jname]
		m.position = positions[jname]
		m.visible = true
	var verts: PackedVector3Array = PackedVector3Array()
	for bone_name in BoneMapRes.DIRECTION_BONES.keys():
		var pair: Array = BoneMapRes.DIRECTION_BONES[bone_name]
		if not positions.has(pair[0]) or not positions.has(pair[1]):
			continue
		verts.append(positions[pair[0]])
		verts.append(positions[pair[1]])
	_line_mesh.mesh = _lines_to_mesh(verts)
	for jname in _joint_meshes.keys():
		if not used_joints.has(jname):
			_joint_meshes[jname].visible = false


func _ensure_joint_mesh(jname: String) -> void:
	if _joint_meshes.has(jname):
		return
	var mi := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = joint_radius
	mi.mesh = sp
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.85, 0.2)
	mat.emission_enabled = true
	mat.emission = Color(0.35, 0.28, 0.05)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	mi.name = "J_%s" % jname
	_root.add_child(mi)
	_joint_meshes[jname] = mi


func _lines_to_mesh(verts: PackedVector3Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if verts.is_empty():
		return mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_LINES)
	for v in verts:
		st.add_vertex(v)
	st.commit(mesh)
	return mesh