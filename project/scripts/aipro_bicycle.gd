extends Node3D

const FRAME := Color("#cb4532")
const RUBBER := Color("#252b2c")
const STEEL := Color("#879a9a")

# All parts are rigid. Share one vertex-coloured surface per handlebar fit.
static var _frames: Dictionary = {}
var _builder: SurfaceTool
var _vertex_count := 0

# Hip centres in Ride already sit above ground. Only add the difference
# to the saddle contact plane, with clearance for the seated pelvis.
var rider_lift := 0.20
var grip := Vector3(0.24, 1.16, 0.28)

func _init(model := "red") -> void:
	match model:
		"green", "chase":
			rider_lift = 0.245
			grip.y = 1.19
		"field_biker":
			rider_lift = 0.47
			grip = Vector3(0.35, 1.44, 0.31)
		"field_cyclist_m", "field_cyclist_f":
			# Procedural riding pose uses a seat-relative origin.
			rider_lift = 0.72
			grip = Vector3(0.23, 0.87, 0.37)

func _ready() -> void:
	var body := MeshInstance3D.new()
	if not _frames.has(grip):
		_frames[grip] = _build_frame()
	body.mesh = _frames[grip]
	add_child(body)


func _build_frame() -> ArrayMesh:
	_builder = SurfaceTool.new()
	_builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rear := Vector3(0, 0.29, -0.53)
	var front := Vector3(0, 0.29, 0.53)
	var crank := Vector3(0, 0.37, 0.18)
	var seat := Vector3(0, 0.72, 0.0)
	var head := Vector3(0, 0.73, 0.37)
	for axle in [rear, front]:
		var wheel := TorusMesh.new()
		wheel.inner_radius = 0.202
		wheel.outer_radius = 0.29
		wheel.rings = 24
		wheel.ring_segments = 8
		_part(wheel, RUBBER, Transform3D(Basis(Vector3.BACK, PI * 0.5), axle))
		for i in range(3):
			var radius := Vector3(0, cos(i * PI / 3.0), sin(i * PI / 3.0)) * 0.255
			_rod(axle - radius, axle + radius, 0.006, STEEL)
	for tube in [[crank, seat], [seat, head], [crank, head], [head, front]]:
		_rod(tube[0], tube[1], 0.023, FRAME)
	# Twin stays straddle the tyre and keep the frame legible from behind.
	for sign_x in [-1.0, 1.0]:
		var hub := rear + Vector3(sign_x * 0.078, 0, 0)
		_rod(hub, seat, 0.021, FRAME)
		_rod(hub, crank, 0.021, FRAME)
		_rod(hub, Vector3(sign_x * 0.115, 0.66, -0.70), 0.014, STEEL)
		_rod(Vector3(sign_x * 0.115, 0.66, -0.70), seat, 0.014, STEEL)
	_rod(rear - Vector3.RIGHT * 0.09, rear + Vector3.RIGHT * 0.09, 0.046, STEEL)
	# Rear mudguard follows the tyre without touching the saddle or feet.
	for i in 8:
		var angle := -0.92 + i * 0.34
		var center := rear + Vector3(0, cos(angle), -sin(angle)) * 0.324
		_box(Vector3(0.15, 0.034, 0.116), center, FRAME, -angle)
	_box(Vector3(0.28, 0.04, 0.42), Vector3(0, 0.675, -0.54), RUBBER)
	for rail in [-1, 0, 1]:
		_box(Vector3(0.036, 0.018, 0.40), Vector3(rail * 0.10, 0.70, -0.54), STEEL)
	_box(Vector3(0.17, 0.095, 0.062), Vector3(0, 0.64, -0.76), RUBBER)
	_box(Vector3(0.14, 0.068, 0.038), Vector3(0, 0.64, -0.80), Color("#ff3725"))
	var bars := Vector3(0.0, grip.y, grip.z)
	_rod(head, bars, 0.018, STEEL)
	_rod(bars - Vector3(grip.x, 0, 0), grip, 0.022, RUBBER)
	_box(Vector3(0.23, 0.06, 0.27), seat + Vector3(0, 0.02, 0), RUBBER)
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.vertex_color_is_srgb = true
	finish.roughness = 0.72
	_builder.set_material(finish)
	var result := _builder.commit()
	_builder = null
	return result


func _box(size: Vector3, center: Vector3, color: Color, pitch := 0.0) -> void:
	var box := BoxMesh.new()
	box.size = size
	_part(box, color, Transform3D(Basis(Vector3.RIGHT, pitch), center))


func _rod(a: Vector3, b: Vector3, radius: float, color: Color) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = a.distance_to(b)
	mesh.radial_segments = 8
	var direction := a.direction_to(b)
	var rotation := Quaternion(Vector3.UP, direction)
	_part(mesh, color, Transform3D(Basis(rotation), (a + b) * 0.5))


func _part(mesh: PrimitiveMesh, color: Color, at: Transform3D) -> void:
	var arrays := mesh.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var offset := _vertex_count
	_vertex_count += vertices.size()
	_builder.set_color(color)
	for i in vertices.size():
		_builder.set_normal(at.basis * normals[i])
		_builder.add_vertex(at * vertices[i])
	for idx in arrays[Mesh.ARRAY_INDEX]:
		_builder.add_index(offset + idx)
