@tool
extends RefCounted

const Props := preload("res://scripts/world/props.gd")
const Scenery := preload("res://scripts/world/remaster_scenery.gd")

const ENAMEL := Color("#d6e2df")
const TEAL := Color("#407777")
const WOOD := Color("#98735a")
const DARK := Color("#344652")
const BOOK_COLORS := [Color("#ad5b46"), Color("#567485"), Color("#74916b"), Color("#c99753")]

static func fixture(base: String, model: String) -> String:
	if base.ends_with("/pallet_house_comparison/dp/"):
		match model:
			"lab_shelf": return "Bookshelf"
			"lab_table": return "PokemonTable"
			"desk": return "ComputerDesk"
	if base.ends_with("/oaks_lab/") and model in ["Bookshelf", "PokemonTable", "ComputerDesk", "CloneMachine"]:
		return model
	if model in ["hgss/mt_moon/cage_tall", "hgss/mt_moon/cage_wide"]:
		return "Cage"
	match model:
		"arcade/gambling-machine":
			return "Arcade"
		"hgss/mt_moon/rock_card", "hgss/mt_moon/rock_card_small":
			return "CaveRock"
		"lavender_town/stone":
			return "Memorial"
		"center_kit/pc":
			return "Terminal"
		"ship_kit/plant01":
			return "Planter"
		"lab_tank":
			return "Tank"
		"server1", "server2":
			return "ServerRack"
		"LabDesk", "ship_kit/desk01":
			return "ComputerDesk"
		"ship_kit/table01":
			return "PokemonTable"
		"furniture/loungeSofa", "furniture/loungeChair", "silph_kit/sofa":
			return "Seat"
		"furniture/desk":
			return "WoodDesk"
		"furniture/bookcaseClosedWide":
			return "Bookshelf"
	return ""


static func replace_fixture(instance: Node3D, model: String) -> void:
	var originals := Props.meshes(instance)
	if originals.is_empty():
		return
	var orientation := instance.global_basis.orthonormalized()
	var to_fixture := Transform3D(orientation, instance.global_position).affine_inverse()
	var bounds: AABB
	for i in originals.size():
		var mesh: MeshInstance3D = originals[i]
		var box := (to_fixture * mesh.global_transform) * mesh.get_aabb()
		bounds = box if i == 0 else bounds.merge(box)
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0 or (bounds.size.z <= 0.0 and model != "CaveRock"):
		return
	var geometry := Node3D.new()
	geometry.name = "RemasterFurniture"
	instance.add_child(geometry)
	var centre := bounds.get_center()
	geometry.global_transform = to_fixture.affine_inverse() * Transform3D(Basis.IDENTITY,
		Vector3(centre.x, bounds.position.y, centre.z))
	var width := bounds.size.x
	var height := bounds.size.y
	var depth := bounds.size.z
	match model:
		"CaveRock":
			_ellipsoid(geometry, Vector3(width, height, maxf(depth, width * 0.72)),
				Vector3(0, height * 0.5, 0), Color("#887a70"), 5)
		"Memorial":
			var granite := Color("#87858c")
			_box(geometry, bounds.size * Vector3(1.0, 0.19, 1.0), Vector3(0, height * 0.095, 0), granite.darkened(0.19))
			_box(geometry, bounds.size * Vector3(0.75, 0.81, 0.55), Vector3(0, height * 0.595, 0), granite)
			_box(geometry, bounds.size * Vector3(0.47, 0.15, 0.04), Vector3(0, height * 0.64, depth * 0.28), granite.lightened(0.31))
		"Terminal":
			_machine(geometry, width, height, depth, TEAL)
		"Planter":
			_box(geometry, bounds.size * Vector3(0.72, 0.36, 0.72), Vector3(0, height * 0.18, 0), WOOD)
			for i in 5:
				var angle := TAU * i / 5.0
				_ellipsoid(geometry, bounds.size * Vector3(0.42, 0.65, 0.42),
					Vector3(cos(angle) * width * 0.25, height * 0.68, sin(angle) * depth * 0.25),
					Color("#3b7557").lightened(i * 0.06), 6)
		"Bookshelf":
			_bookcase(geometry, width, height, depth)
		"Cage":
			_cage(geometry, width, height, depth)
		"ServerRack":
			_rack(geometry, width, height, depth)
		"Arcade":
			if instance.find_parent("CeladonGameCorner") != null:
				preload("res://scripts/interiors/arcade_cabinet.gd").place(geometry, bounds.size)
			else:
				_machine(geometry, width, height, depth, Color("#a45966"))
		"Tank":
			_tank(geometry, width, height, depth)
		"Seat":
			_seat(geometry, width, height, depth)
		"CloneMachine":
			_machine(geometry, width, height, depth)
		_:
			var top := TEAL if model == "PokemonTable" else (WOOD if model == "WoodDesk" else ENAMEL)
			var support := WOOD.darkened(0.17) if model == "WoodDesk" else ENAMEL
			_box(geometry, Vector3(width, height * 0.14, depth), Vector3(0, height * 0.93, 0), top)
			for side in [-1.0, 1.0]:
				_box(geometry, Vector3(width * 0.16, height * 0.86, depth * 0.86),
					Vector3(side * width * 0.38, height * 0.43, 0), support)
			_box(geometry, Vector3(width * 0.63, height * 0.23, depth * 0.56),
				Vector3(0, height * 0.70, -depth * 0.12), DARK)
	for old: MeshInstance3D in originals:
		old.hide()


static func _bookcase(node: Node3D, w: float, h: float, d: float) -> void:
	_box(node, Vector3(w, h, d * 0.25), Vector3(0, h * 0.5, 0), WOOD)
	for side in [-1.0, 1.0]:
		_box(node, Vector3(w * 0.08, h, d), Vector3(side * w * 0.46, h * 0.5, 0), WOOD)
	for row in range(4):
		var y := h * (float(row) * 0.27 + 0.035)
		_box(node, Vector3(w, h * 0.07, d), Vector3(0, y, 0), WOOD)
		for col in range(5):
			var book := h * (0.13 + 0.013 * ((row + col * 3) % 5))
			var x := w * (float(col) * 0.166 - 0.33)
			_box(node, Vector3(w * 0.12, book, d * 0.69),
				Vector3(x, y + h * 0.035 + book * 0.5, 0), BOOK_COLORS[(row + col) % BOOK_COLORS.size()])
	_box(node, Vector3(w, h * 0.06, d), Vector3(0, h * 0.97, 0), WOOD)


static func _cage(node: Node3D, w: float, h: float, d: float) -> void:
	var steel := Color("536778")
	for y in [h * 0.03, h * 0.97]:
		_box(node, Vector3(w, h * 0.06, d), Vector3(0, y, 0), DARK)
	for y in [h * 0.10, h * 0.90]:
		_box(node, Vector3(w * 0.99, h * 0.024, d * 0.04), Vector3(0, y, d * 0.48), DARK)
	for z in [-0.48, 0.48]:
		for step in range(7):
			_box(node, Vector3(w * 0.025, h * 0.9, d * 0.03),
				Vector3(w * (float(step) / 6.0 - 0.5) * 0.94, h * 0.5, d * z), steel)
	for x in [-0.48, 0.48]:
		for step in range(1, 6):
			_box(node, Vector3(w * 0.025, h * 0.9, d * 0.03),
				Vector3(w * x, h * 0.5, d * (float(step) / 6.0 - 0.5)), steel)


static func _rack(node: Node3D, w: float, h: float, d: float) -> void:
	_box(node, Vector3(w, h, d), Vector3(0, h * 0.5, 0), DARK)
	for row in range(6):
		var y := h * (0.15 + 0.135 * row)
		_box(node, Vector3(w * 0.83, h * 0.075, d * 0.045), Vector3(0, y, d * 0.5), ENAMEL)
		_box(node, Vector3(w * 0.10, h * 0.025, d * 0.055),
			Vector3(w * 0.31, y, d * 0.52), Color("#62ba99"))


static func _tank(node: Node3D, w: float, h: float, d: float) -> void:
	for y in [h * 0.08, h * 0.92]:
		_box(node, Vector3(w, h * 0.16, d), Vector3(0, y, 0), DARK)
	for x in [-0.44, 0.44]:
		for z in [-0.44, 0.44]:
			_box(node, Vector3(w * 0.09, h * 0.76, d * 0.09),
				Vector3(w * x, h * 0.5, d * z), TEAL)


static func _seat(node: Node3D, w: float, h: float, d: float) -> void:
	var cushion := Color("#729891")
	_box(node, Vector3(w, h * 0.24, d), Vector3(0, h * 0.36, 0), cushion)
	_box(node, Vector3(w, h * 0.58, d * 0.20), Vector3(0, h * 0.71, -d * 0.4), cushion.darkened(0.13))
	for x in [-0.42, 0.42]:
		_box(node, Vector3(w * 0.13, h * 0.60, d * 0.84), Vector3(w * x, h * 0.43, 0), cushion)
		for z in [-0.36, 0.36]:
			_box(node, Vector3(w * 0.09, h * 0.24, d * 0.13), Vector3(w * x, h * 0.12, d * z), WOOD)


static func _machine(node: Node3D, w: float, h: float, d: float, trim := ENAMEL) -> void:
	_box(node, Vector3(w, h * 0.21, d), Vector3(0, h * 0.105, 0), trim)
	_box(node, Vector3(w * 0.87, h * 0.68, d * 0.83), Vector3(0, h * 0.55, 0), DARK)
	_box(node, Vector3(w * 0.70, h * 0.50, d * 0.05), Vector3(0, h * 0.55, d * 0.43), TEAL)
	_box(node, Vector3(w, h * 0.14, d), Vector3(0, h * 0.93, 0), trim)
	_box(node, Vector3(w * 0.43, h * 0.05, d * 0.04), Vector3(0, h * 0.91, d * 0.51), Color("#79c6a8"))


static func _ellipsoid(node: Node3D, size: Vector3, at: Vector3, color: Color, segments: int) -> void:
	var shape := SphereMesh.new()
	shape.radial_segments = segments
	shape.rings = 4
	var mesh := MeshInstance3D.new()
	mesh.mesh = shape
	mesh.position = at
	mesh.scale = size
	mesh.material_override = Scenery.material(color)
	node.add_child(mesh)


static func _box(node: Node3D, size: Vector3, at: Vector3, color: Color) -> void:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	part.material_override = Scenery.material(color)
	part.position = at
	node.add_child(part)
