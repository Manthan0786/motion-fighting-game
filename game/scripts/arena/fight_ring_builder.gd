extends Node3D
## Procedural boxing/MMA ring geometry — keeps ~16m play bounds on the floor collider.

const RING_HALF: float = 3.5
const CANVAS_THICKNESS: float = 0.12
const CANVAS_TOP_Y: float = 0.14
const APRON_HALF: float = 7.5
const POST_HEIGHT: float = 1.35
const ROPE_COUNT: int = 3

var _mat_canvas: StandardMaterial3D
var _mat_apron: StandardMaterial3D
var _mat_rope: StandardMaterial3D
var _mat_post: StandardMaterial3D
var _mat_backdrop: StandardMaterial3D
var _mat_rope_turnbuckle: StandardMaterial3D


func _ready() -> void:
	_build_materials()
	_build_apron()
	_build_canvas()
	_build_corner_posts()
	_build_ropes()
	_build_backdrop()
	_style_floor_mesh()


func _build_materials() -> void:
	_mat_canvas = StandardMaterial3D.new()
	_mat_canvas.albedo_color = Color(0.82, 0.78, 0.7)
	_mat_canvas.roughness = 0.85

	_mat_apron = StandardMaterial3D.new()
	_mat_apron.albedo_color = Color(0.12, 0.12, 0.14)
	_mat_apron.roughness = 0.9

	_mat_rope = StandardMaterial3D.new()
	_mat_rope.albedo_color = Color(0.92, 0.15, 0.12)
	_mat_rope.roughness = 0.55

	_mat_post = StandardMaterial3D.new()
	_mat_post.albedo_color = Color(0.25, 0.25, 0.28)
	_mat_post.metallic = 0.15
	_mat_post.roughness = 0.45

	_mat_rope_turnbuckle = StandardMaterial3D.new()
	_mat_rope_turnbuckle.albedo_color = Color(0.75, 0.72, 0.2)
	_mat_rope_turnbuckle.metallic = 0.35
	_mat_rope_turnbuckle.roughness = 0.4

	_mat_backdrop = StandardMaterial3D.new()
	_mat_backdrop.albedo_color = Color(0.04, 0.04, 0.06)
	_mat_backdrop.roughness = 1.0
	_mat_backdrop.cull_mode = BaseMaterial3D.CULL_DISABLED


func _add_box_mesh(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh_inst.mesh = box
	mesh_inst.position = pos
	mesh_inst.material_override = mat
	parent.add_child(mesh_inst)
	return mesh_inst


func _build_apron() -> void:
	var apron := Node3D.new()
	apron.name = "Apron"
	add_child(apron)
	var outer := APRON_HALF * 2.0
	var inner := RING_HALF * 2.0
	var thick := 0.08
	var y := thick * 0.5
	# Four apron strips around the canvas.
	_add_box_mesh(apron, Vector3(outer, thick, outer - inner), Vector3(0, y, (inner + outer) * 0.5), _mat_apron)
	_add_box_mesh(apron, Vector3(outer, thick, outer - inner), Vector3(0, y, -(inner + outer) * 0.5), _mat_apron)
	_add_box_mesh(apron, Vector3(outer - inner, thick, inner), Vector3((inner + outer) * 0.5, y, 0), _mat_apron)
	_add_box_mesh(apron, Vector3(outer - inner, thick, inner), Vector3(-(inner + outer) * 0.5, y, 0), _mat_apron)


func _build_canvas() -> void:
	var pad_y := CANVAS_TOP_Y - CANVAS_THICKNESS * 0.5
	_add_box_mesh(self, Vector3(RING_HALF * 2.0, CANVAS_THICKNESS, RING_HALF * 2.0), Vector3(0, pad_y, 0), _mat_canvas)
	# Faint center mark
	var mat_line := _mat_apron.duplicate() as StandardMaterial3D
	mat_line.albedo_color = Color(0.35, 0.32, 0.3)
	_add_box_mesh(self, Vector3(0.06, 0.01, RING_HALF * 2.0 - 0.2), Vector3(0, CANVAS_TOP_Y + 0.005, 0), mat_line)
	_add_box_mesh(self, Vector3(RING_HALF * 2.0 - 0.2, 0.01, 0.06), Vector3(0, CANVAS_TOP_Y + 0.005, 0), mat_line)


func _build_corner_posts() -> void:
	var corners := [
		Vector3(RING_HALF, 0, RING_HALF),
		Vector3(-RING_HALF, 0, RING_HALF),
		Vector3(RING_HALF, 0, -RING_HALF),
		Vector3(-RING_HALF, 0, -RING_HALF),
	]
	for i in corners.size():
		var post_root := Node3D.new()
		post_root.name = "Post_%d" % i
		post_root.position = corners[i]
		add_child(post_root)
		var cyl := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.07
		mesh.bottom_radius = 0.09
		mesh.height = POST_HEIGHT
		cyl.mesh = mesh
		cyl.position = Vector3(0, POST_HEIGHT * 0.5 + CANVAS_TOP_Y, 0)
		cyl.material_override = _mat_post
		post_root.add_child(cyl)
		var pad := MeshInstance3D.new()
		var pad_mesh := BoxMesh.new()
		pad_mesh.size = Vector3(0.22, 0.08, 0.22)
		pad.mesh = pad_mesh
		pad.position = Vector3(0, CANVAS_TOP_Y + 0.04, 0)
		pad.material_override = _mat_rope_turnbuckle
		post_root.add_child(pad)


func _build_ropes() -> void:
	var ropes_root := Node3D.new()
	ropes_root.name = "Ropes"
	add_child(ropes_root)
	var heights: Array[float] = []
	for r in ROPE_COUNT:
		heights.append(CANVAS_TOP_Y + 0.35 + r * 0.28)
	for side in 4:
		_build_rope_side(ropes_root, side, heights)


func _build_rope_side(parent: Node3D, side: int, heights: Array[float]) -> void:
	var along_z := side % 2 == 0
	var sign := 1.0 if side < 2 else -1.0
	var span := RING_HALF * 2.0
	for h in heights:
		var rope := MeshInstance3D.new()
		var box := BoxMesh.new()
		if along_z:
			box.size = Vector3(span + 0.12, 0.045, 0.045)
			rope.position = Vector3(0, h, sign * RING_HALF)
		else:
			box.size = Vector3(0.045, 0.045, span + 0.12)
			rope.position = Vector3(sign * RING_HALF, h, 0)
		rope.mesh = box
		rope.material_override = _mat_rope
		parent.add_child(rope)


func _build_backdrop() -> void:
	var backdrop := Node3D.new()
	backdrop.name = "Backdrop"
	add_child(backdrop)
	var wall_h := 5.5
	var dist := 9.0
	var thick := 0.25
	_add_box_mesh(backdrop, Vector3(dist * 2.0, wall_h, thick), Vector3(0, wall_h * 0.5, -dist), _mat_backdrop)
	_add_box_mesh(backdrop, Vector3(thick, wall_h, dist * 2.0), Vector3(-dist, wall_h * 0.5, 0), _mat_backdrop)
	_add_box_mesh(backdrop, Vector3(thick, wall_h, dist * 2.0), Vector3(dist, wall_h * 0.5, 0), _mat_backdrop)
	# Crowd suggestion: dim ledge behind far wall
	var crowd := _mat_backdrop.duplicate() as StandardMaterial3D
	crowd.albedo_color = Color(0.08, 0.06, 0.1)
	_add_box_mesh(backdrop, Vector3(dist * 2.0, 1.2, 0.4), Vector3(0, wall_h + 0.6, -dist - 0.5), crowd)


func _style_floor_mesh() -> void:
	var arena := get_parent()
	if arena == null:
		return
	var floor_mesh: MeshInstance3D = arena.get_node_or_null("Floor/MeshInstance3D")
	if floor_mesh != null:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.08, 0.08, 0.1)
		mat.roughness = 1.0
		floor_mesh.material_override = mat