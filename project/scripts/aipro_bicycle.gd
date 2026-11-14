extends Node3D

const FRAME := Color("#a44535")
const RUBBER := Color("#252b2c")
const STEEL := Color("#879a9a")

func _ready() -> void:
	var rear := Vector3(0, 0.29, -0.53)
	var front := Vector3(0, 0.29, 0.53)
	var crank := Vector3(0, 0.37, -0.12)
	var seat := Vector3(0, 0.72, -0.24)
	var head := Vector3(0, 0.73, 0.37)
	for axle in [rear, front]:
		var wheel := TorusMesh.new()
		wheel.inner_radius = 0.244
		wheel.outer_radius = 0.29
		wheel.rings = 24
		wheel.ring_segments = 10
		_part(wheel, RUBBER, Transform3D(Basis(Vector3.BACK, PI * 0.5), axle))
		for i in range(3):
			var radius := Vector3(0, cos(i * PI / 3.0), sin(i * PI / 3.0)) * 0.255
			_rod(axle - radius, axle + radius, 0.006, STEEL)
	for tube in [[rear, seat], [rear, crank], [crank, seat], [seat, head], [crank, head], [head, front]]:
		_rod(tube[0], tube[1], 0.023, FRAME)
	_rod(head, head + Vector3(0, 0.14, 0), 0.018, STEEL)
	var bars := head + Vector3(0, 0.14, 0)
	_rod(bars - Vector3(0.23, 0, 0), bars + Vector3(0.23, 0, 0), 0.022, RUBBER)
	var saddle := BoxMesh.new()
	saddle.size = Vector3(0.20, 0.06, 0.27)
	_part(saddle, RUBBER, Transform3D(Basis.IDENTITY, seat + Vector3(0, 0.02, 0)))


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
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = preload("res://scripts/world/remaster_scenery.gd").material(color)
	part.transform = at
	add_child(part)
