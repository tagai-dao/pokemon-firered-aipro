@tool
extends RefCounted
## Batched building finishes. Geometry is batched by colour under the existing fade pivot.

const IVORY := Color("#908575")
const SAND := Color("#806957")
const BRICK := Color("#6d4638")
const GLASS := Color("#28495c")
const SKY := Color("#36617a")
const TEAL := Color("#285354")
const SLATE := Color("#203940")
const RED := Color("#9e302e")
const GOLD := Color("#ab7539")

var _batches := {}
var _cube := BoxMesh.new()


func _piece(color: Color, at: Vector3, size: Vector3, angle := 0.0, shape: PrimitiveMesh = null) -> void:
	if not _batches.has(color):
		_batches[color] = SurfaceTool.new()
	var basis := Basis(Vector3.BACK, angle) * Basis.from_scale(size)
	_batches[color].append_from(_cube if shape == null else shape, 0, Transform3D(basis, at))


func _finish(root: Node3D, parts: Array, label: String) -> void:
	var mesh := ArrayMesh.new()
	for color: Color in _batches:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.90
		mat.metallic_specular = 0.16
		_batches[color].set_material(mat)
		_batches[color].commit(mesh)
	var detail := MeshInstance3D.new()
	detail.name = label
	detail.mesh = mesh
	root.add_child(detail)
	parts.append(detail)


func _paint(piece: MeshInstance3D, color: Color) -> void:
	var mat := piece.get_active_material(0).duplicate() as StandardMaterial3D
	mat.albedo_color = color
	mat.emission_enabled = false
	mat.clearcoat_enabled = false
	mat.roughness = 0.72
	mat.metallic_specular = 0.22
	piece.set_surface_override_material(0, mat)


func storefront(pivot: Node3D, center: bool) -> void:
	var model := pivot.get_node("HighDetailBuilding") as Node3D
	var parts: Array = pivot.get_parent().get_meta("geoms")
	var finishes := {"PCBody": Color("#827360"), "PCEave": IVORY, "DoorFrame": SAND,
		"GlassFront": GLASS, "DoorGlass": SKY, "PCRoofDome": Color("#ac3934"),
		"Canopy": RED, "BallBtn": IVORY, "BallTop": RED, "BallBot": IVORY}
	if not center:
		finishes = {"Body": IVORY, "Eave": IVORY, "SignFace": GLASS, "DoorGlass": GLASS,
			"ShopWindowL": SKY, "ShopWindowR": SKY, "RoofMain": Color("#275886")}
	for part: MeshInstance3D in parts:
		var key := String(part.name)
		if finishes.has(key):
			_paint(part, finishes[key])
		# The imported frame and pane share a front plane.
		if key == "DoorGlass":
			part.position.z += 0.006
		if key == "DoorSplit":
			part.position.z += 0.006
	for side: float in [-1.0, 1.0]:
		var x := side * (0.282 if center else 0.30)
		var y := 0.30 if center else 0.28
		var z := 0.507 if center else 0.504
		var h := 0.28 if center else 0.26
		_piece(SKY if center else GLASS, Vector3(x, y + 0.086, z), Vector3(0.267, 0.076, 0.008))
		_piece(IVORY, Vector3(x, y + 0.045, z + 0.006), Vector3(0.285, 0.016, 0.01))
		_piece(IVORY, Vector3(x, y, z + 0.009), Vector3(0.012, h, 0.013))
		_piece(IVORY, Vector3(x, y - h * 0.5, z), Vector3(0.29, 0.023, 0.045))
		_piece(SAND, Vector3(x, y - h * 0.5 - 0.022, z), Vector3(0.28, 0.021, 0.033))
		if center:
			_piece(IVORY, Vector3(side * 0.422, y, z), Vector3(0.015, h, 0.021))
			_piece(RED, Vector3(side * 0.454, 0.32, 0.484), Vector3(0.022, 0.46, 0.024))
			_piece(SLATE, Vector3(side * 0.172, 0.42, 0.54), Vector3(0.022, 0.035, 0.104))
			_piece(GOLD, Vector3(side * 0.027, 0.192, 0.533), Vector3(0.009, 0.058, 0.011))
	if center:
		_piece(IVORY, Vector3(0, 0.22, 0.53), Vector3(0.011, 0.31, 0.013))
		_piece(SLATE, Vector3(0, 0.42, 0.613), Vector3(0.409, 0.026, 0.025))
		_piece(RED, Vector3(0, 0.528, 0.486), Vector3(0.98, 0.035, 0.023))
		# Two low stone treads meet the existing raised entry platform.
		_piece(SAND, Vector3(0, 0.025, 0.578), Vector3(0.37, 0.05, 0.136))
		_piece(IVORY, Vector3(0, 0.063, 0.547), Vector3(0.345, 0.04, 0.083))
		_piece(BRICK, Vector3(0, 0.02, 0.647), Vector3(0.37, 0.021, 0.004))
	_finish(model, parts, "ViridianShopfront")
	pivot.get_parent().set_meta("geoms", parts)


func school(pivot: Node3D, size: Vector3, door_x: float) -> void:
	var front := size.z * 0.5
	var wall := size.y * 0.75
	_piece(SAND, Vector3(0, wall * 0.5, 0), Vector3(size.x, wall, size.z))
	_piece(BRICK, Vector3(0, 0.18, 0), Vector3(size.x + 0.12, 0.36, size.z + 0.12))
	_piece(TEAL, Vector3(0, wall, 0), Vector3(size.x + 0.38, 0.20, size.z + 0.38))
	_piece(IVORY, Vector3(0, wall - 0.15, 0), Vector3(size.x + 0.22, 0.108, size.z + 0.22))
	_piece(SLATE, Vector3(0, wall + 0.50, 0), Vector3(size.x + 0.32, 0.92, size.z + 0.32), 0.0, PrismMesh.new())
	_piece(TEAL, Vector3(0, wall + 0.98, 0), Vector3(0.26, 0.10, size.z + 0.36))
	for side: float in [-1.0, 1.0]:
		_piece(TEAL, Vector3(side * 1.63, wall + 0.52, front + 0.17), Vector3(3.46, 0.13, 0.17), -side * 0.275)
		for level: float in [0.99, 2.34]:
			for col: float in [1.18, 2.30]:
				var x := side * col
				_piece(IVORY, Vector3(x, level, -front - 0.03), Vector3(0.96, 1.0, 0.09))
				_piece(GLASS, Vector3(x, level, -front - 0.081), Vector3(0.81, 0.83, 0.05))
				_piece(IVORY, Vector3(x, level, front + 0.03), Vector3(0.96, 1.0, 0.09))
				_piece(GLASS, Vector3(x, level, front + 0.081), Vector3(0.81, 0.83, 0.05))
				_piece(SKY, Vector3(x, level + 0.265, front + 0.11), Vector3(0.80, 0.26, 0.03))
				_piece(IVORY, Vector3(x, level, front + 0.127), Vector3(0.049, 0.86, 0.037))
				_piece(IVORY, Vector3(x, level + 0.12, front + 0.128), Vector3(0.84, 0.05, 0.045))
				_piece(TEAL, Vector3(x, level - 0.49, front + 0.08), Vector3(1.01, 0.089, 0.23))
			for z: float in [-2.5, -0.84, 0.84, 2.5]:
				_piece(IVORY, Vector3(side * (size.x * 0.5 + 0.02), level, z), Vector3(0.09, 0.98, 1.14))
				_piece(GLASS, Vector3(side * (size.x * 0.5 + 0.07), level, z), Vector3(0.05, 0.82, 0.98))
				_piece(IVORY, Vector3(side * (size.x * 0.5 + 0.10), level, z), Vector3(0.04, 0.85, 0.05))
		_piece(IVORY, Vector3(door_x + side * 0.581, 0.95, front + 0.15), Vector3(0.115, 1.9, 0.21))
		_piece(GLASS, Vector3(door_x + side * 0.253, 1.17, front + 0.108), Vector3(0.407, 0.89, 0.04))
	_piece(BRICK, Vector3(door_x, 0.93, front + 0.05), Vector3(1.11, 1.86, 0.10))
	_piece(TEAL, Vector3(door_x, 1.92, front + 0.27), Vector3(1.55, 0.17, 0.64))
	_piece(GOLD, Vector3(door_x, 1.85, front + 0.59), Vector3(1.55, 0.057, 0.05))
	# Clock faces the square and gives the school a readable silhouette above the market.
	for ring in [0.49, 0.40]:
		var dial := CylinderMesh.new()
		dial.top_radius = ring
		dial.bottom_radius = ring
		dial.height = 0.10
		dial.radial_segments = 24
		var color := GOLD if ring > 0.45 else IVORY
		var at := Vector3(0, wall + 0.11, front + (0.20 if ring > 0.45 else 0.27))
		_batches[color].append_from(dial, 0, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), at))
	_piece(SLATE, Vector3(-0.093, wall + 0.17, front + 0.337), Vector3(0.29, 0.065, 0.04), -0.55)
	_piece(SLATE, Vector3(0.075, wall + 0.23, front + 0.34), Vector3(0.334, 0.06, 0.04), 1.02)
	var parts: Array = []
	_finish(pivot, parts, "ViridianSchool")
	pivot.get_parent().set_meta("geoms", parts)


func cottage(root: Node3D, parts: Array, width: float, h: float, z: float, door: float) -> void:
	# Recessed sash windows and a striped porch facing the cape.
	for i in range(1, 16):
		_piece(SAND, Vector3(0, h*i/16, z), Vector3(width, 0.022, 0.018))
	for side in [-1.0, 1.0]:
		_piece(IVORY, Vector3(side*(width/2-0.08), h/2, z), Vector3(0.16, h, 0.15))
	_piece(SLATE, Vector3(0, 0.12, z), Vector3(width, 0.24, 0.16))
	_piece(TEAL, Vector3(0, h-0.06, z), Vector3(width*1.04, 0.15, 0.32))
	for row in 2:
		var y := h*(0.29 + 0.43*row)
		for side in [-1.0, 1.0]:
			var x: float = width*0.293*side
			var w := width*0.226
			var a := h*0.242
			_piece(SLATE, Vector3(x,y,z+0.04), Vector3(w+0.14,a+0.14,0.09))
			_piece(GLASS, Vector3(x,y,z+0.09), Vector3(w,a,0.03))
			_piece(SKY, Vector3(x,y+a*0.24,z+0.11), Vector3(w,a*0.48,0.02))
			_piece(IVORY, Vector3(x,y,z+0.12), Vector3(0.062,a,0.05))
			_piece(IVORY, Vector3(x,y,z+0.12), Vector3(w,0.05,0.05))
			_piece(IVORY, Vector3(x,y-a/2-0.065,z+0.13), Vector3(w+0.27,0.1,0.29))
			if row == 0:
				_piece(BRICK, Vector3(x,y-a/2-0.17,z+0.24), Vector3(w,0.22,0.26))
				for i in 7:
					var stem := Vector3(x+(i-3)*w/8,y-a/2,z+0.25)
					_piece(TEAL,stem,Vector3(0.17,0.17,0.17),i*0.7)
					_piece(GOLD if i%2 else RED,stem+Vector3(0,0.105,0.04),Vector3.ONE*0.105,i*0.5)
	var d := minf(1.86,h*0.55)
	_piece(SLATE,Vector3(door,d/2,z+0.07),Vector3(1.24,d,0.15))
	_piece(TEAL,Vector3(door,d/2,z+0.16),Vector3(1.02,d-0.12,0.07))
	_piece(GOLD,Vector3(door+0.37,d*0.45,z+0.24),Vector3.ONE*0.105)
	_piece(SKY,Vector3(door,d*0.72,z+0.21),Vector3(0.71,d*0.33,0.05))
	_piece(IVORY,Vector3(door,0.06,z+0.26),Vector3(1.44,0.12,0.55))
	for i in range(-4,5):
		var cloth := TEAL if i%2 == 0 else IVORY
		_piece(cloth,Vector3(door+i*0.2,d+0.1,z+0.33),Vector3(0.2,0.1,0.68))
		_piece(cloth,Vector3(door+i*0.2,d,z+0.65),Vector3(0.2,0.14,0.05))
	_finish(root,parts,"CapePorch")
