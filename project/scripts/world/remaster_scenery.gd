@tool
extends RefCounted
## Render meshes fitted to the original prop bounds after collision is generated.

const Props := preload("res://scripts/world/props.gd")
const ZONES := ["pallet_town", "route_1", "viridian_city"]
const GYM_COLORS := {
	"viridian_city": Color("#665b79"), "pewter_city": Color("#646b76"),
	"cerulean_city": Color("#3f76b5"), "vermilion_city": Color("#bd852f"),
	"celadon_city": Color("#4f8b62"), "fuchsia_city": Color("#72508d"),
	"saffron_city": Color("#855a92"), "cinnabar_island": Color("#ac523d"),
}
const LANDMARKS := {
	"shop": [Color("#d9cbb4"), Color("#607795"), 0.78],
	"museum": [Color("#cfc0a8"), Color("#77756b"), 0.72],
	"pokemon_tower": [Color("#aaa5bc"), Color("#584968"), 0.60],
	"silph": [Color("#93b4b9"), Color("#426774"), 0.86],
	"depart": [Color("#e4c3a1"), Color("#934f4d"), 0.88],
	"battle_tower": [Color("#b1c6d1"), Color("#3e5972"), 0.67],
	"fan_club": [Color("#e9ceb4"), Color("#67795e"), 0.75],
	"bike_shop": [Color("#d1ded8"), Color("#bd783d"), 0.80],
	"sea_cottage": [Color("#e8cba7"), Color("#4f7585"), 0.76],
	"game_corner": [Color("#c8a591"), Color("#7d456c"), 0.79],
	"prize": [Color("#d5c6ae"), Color("#775b87"), 0.76],
	"hotel": [Color("#d9b6a3"), Color("#886355"), 0.86],
	"mansion": [Color("#b7b59c"), Color("#606653"), 0.72],
	"school": [Color("#dfc7a1"), Color("#62818a"), 0.75],
	"memorial_house": [Color("#c2bfad"), Color("#675e79"), 0.69],
	"safari_office": [Color("#d4c19a"), Color("#6b805a"), 0.77],
	"safari_gate": [Color("#c5bb9c"), Color("#617e54"), 0.68],
	"copycat": [Color("#dbc2ba"), Color("#816e91"), 0.74],
	"dojo": [Color("#cdb492"), Color("#574c4a"), 0.66],
	"mr_psychic": [Color("#ccc0d2"), Color("#755f81"), 0.71],
	"lab": [Color("#bacbc8"), Color("#597989"), 0.82],
	"restaurant": [Color("#ddbc96"), Color("#965c47"), 0.76],
}
const LEAF_COLORS := [Color("#32764b"), Color("#4c995b"), Color("#68ad62")]
static var _tree_kits: Dictionary = {}
static var _materials: Dictionary = {}
static var _grass: ArrayMesh
static var _roof_materials: Dictionary = {}

static func has_building_model(map_file: String, spec: Dictionary) -> bool:
	if map_file.get_file().get_basename() in ZONES:
		return true
	var source := String(spec.model).get_file()
	return (
		LANDMARKS.has(source) or source in ["house", "house_a", "house_b", "house_c", "house2",
			"house_player", "house_rival", "block_a", "block_b", "pokecenter", "pokemart", "gym", "gatehouse", "gate"]
	)


static var _glass_mat: StandardMaterial3D
static var _lantern_mat: StandardMaterial3D
static var _glb_buildings: Dictionary = {}


static func _load_building_scene(file_name: String) -> PackedScene:
	if not _glb_buildings.has(file_name):
		var path := "res://assets/aipro_3d/remaster_buildings/" + file_name
		_glb_buildings[file_name] = load(path) as PackedScene if ResourceLoader.exists(path) else null
	return _glb_buildings[file_name] as PackedScene


static func _try_glb_building(pivot: Node3D, size: Vector3, id: String, source: String) -> bool:
	var file_name := ""
	if id == "player_house":
		file_name = "house_red.glb"
	elif source == "pokecenter":
		file_name = "pokecenter.glb"
	elif source == "pokemart":
		file_name = "pokemart.glb"
	elif source == "gym" or id == "gym":
		file_name = "gym.glb"
	elif source == "gatehouse":
		file_name = "gatehouse.glb"
	elif source == "museum":
		file_name = "museum.glb"
	elif source == "lab" or id == "lab":
		file_name = "oaks_lab.glb"
	elif source in ["house", "house_a", "house_b", "house_c", "house2", "house_rival"] or id == "rival_house":
		file_name = "house_blue.glb"
	if file_name.is_empty():
		return false
	var scene := _load_building_scene(file_name)
	if scene == null:
		return false
	var model := scene.instantiate() as Node3D
	if model == null:
		return false
	model.name = "HighDetailBuilding"
	model.scale = Vector3(size.x, size.y, size.z)
	pivot.add_child(model)
	var parts: Array = []
	for m: MeshInstance3D in Props.meshes(model):
		parts.append(m)
	pivot.get_parent().set_meta("geoms", parts)
	return true


static func material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.84
		mat.metallic = 0.0
		_materials[color] = mat
	return _materials[color]


static func _window_glass_material() -> StandardMaterial3D:
	if _glass_mat == null:
		_glass_mat = StandardMaterial3D.new()
		_glass_mat.albedo_color = Color("#4a7994")
		_glass_mat.roughness = 0.16
		_glass_mat.metallic = 0.12
		_glass_mat.metallic_specular = 0.78
		_glass_mat.clearcoat_enabled = true
		_glass_mat.clearcoat = 0.8
		_glass_mat.clearcoat_roughness = 0.1
		_glass_mat.emission_enabled = true
		_glass_mat.emission = Color("#ffcf82")
		_glass_mat.emission_energy_multiplier = 0.34
	return _glass_mat


static func _lantern_material() -> StandardMaterial3D:
	if _lantern_mat == null:
		_lantern_mat = StandardMaterial3D.new()
		_lantern_mat.albedo_color = Color("#fff3cf")
		_lantern_mat.roughness = 0.25
		_lantern_mat.emission_enabled = true
		_lantern_mat.emission = Color("#ffbe55")
		_lantern_mat.emission_energy_multiplier = 1.65
	return _lantern_mat


static func _ellipsoid(detail: int) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radial_segments = detail
	mesh.rings = 8
	mesh.radius = 0.5
	mesh.height = 1.0
	return mesh


static func _tree_mesh(shrub: bool, variation: int) -> ArrayMesh:
	var key := int(shrub) * 3 + variation
	if _tree_kits.has(key):
		return _tree_kits[key]
	var result := ArrayMesh.new()
	if not shrub:
		var trunk := CylinderMesh.new()
		trunk.top_radius = 0.052
		trunk.bottom_radius = 0.105
		trunk.height = 0.65
		trunk.radial_segments = 10
		var branches := SurfaceTool.new()
		branches.append_from(trunk, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.325, 0)))
		# Flared root buttresses for grounded realism.
		for ri in 4:
			var ra := TAU * float(ri) / 4.0 + 0.35
			var rb := Basis(Vector3.UP, ra) * Basis(Vector3.RIGHT, 0.45) * Basis.from_scale(Vector3(0.45, 0.28, 0.45))
			branches.append_from(trunk, 0, Transform3D(rb, Vector3(cos(ra) * 0.06, 0.06, sin(ra) * 0.06)))
		for side in [-1.0, 1.0]:
			var branch := Basis(Vector3.BACK, side * 0.56).scaled(Vector3(0.56, 0.68, 0.56))
			branches.append_from(trunk, 0, Transform3D(branch, Vector3(-side * 0.085, 0.41, 0)))
		branches.set_material(material(Color("#77563f")))
		branches.commit(result)
	var crown := _ellipsoid(11)
	var rng := RandomNumberGenerator.new()
	rng.seed = 131 + variation * 57
	# Two-tone layered canopy: richer shaded lower clusters + sunlit upper crown.
	var lower_leaves := SurfaceTool.new()
	var upper_leaves := SurfaceTool.new()
	var base_leaf: Color = LEAF_COLORS[variation]
	var count := 7 if shrub else 11
	for i in count:
		var angle := TAU * float(i) / count + rng.randf_range(-0.20, 0.20)
		var radius := rng.randf_range(0.18, 0.34)
		var y_pos := (0.32 if shrub else 0.62) + rng.randf_range(-0.08, 0.14)
		var centre := Vector3(cos(angle) * radius, y_pos, sin(angle) * radius)
		var size := Vector3(rng.randf_range(0.40, 0.62), rng.randf_range(0.38, 0.58), rng.randf_range(0.40, 0.62))
		if i % 2 == 0:
			lower_leaves.append_from(crown, 0, Transform3D(Basis.IDENTITY.scaled(size), centre))
		else:
			upper_leaves.append_from(crown, 0, Transform3D(Basis.IDENTITY.scaled(size * 0.94), centre + Vector3(0, 0.08, 0)))
	upper_leaves.append_from(crown, 0, Transform3D(Basis.IDENTITY.scaled(Vector3(0.64, 0.50, 0.64)), Vector3(0, 0.56 if shrub else 0.86, 0)))
	lower_leaves.set_material(material(base_leaf.darkened(0.12)))
	lower_leaves.commit(result)
	upper_leaves.set_material(material(base_leaf.lightened(0.08)))
	upper_leaves.commit(result)
	_tree_kits[key] = result
	return result


static func canopy_mesh(variation: int) -> ArrayMesh:
	return _tree_mesh(false, variation)


static func _replace(inst: Node3D) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "RemasterGeometry"
	inst.add_child(pivot)
	for old: MeshInstance3D in Props.meshes(inst):
		old.hide()
	return pivot


static func replace_nature(inst: Node3D, kind: String, origin: Vector3) -> void:
	var bounds := Props.bounds(inst)
	var pivot := _replace(inst)
	var width := maxf(bounds.size.x, bounds.size.z)
	var height := maxf(bounds.size.y, 0.36)
	pivot.global_transform = Transform3D(Basis.IDENTITY, origin)
	var mi := MeshInstance3D.new()
	if kind == "rock":
		mi.mesh = _ellipsoid(7)
		mi.material_override = material(Color("#a4987c"))
		mi.position.y = height * 0.45
		mi.scale = Vector3(width, height, width * 0.72)
	else:
		mi.mesh = _tree_mesh(kind == "shrub", posmod(hash(origin), LEAF_COLORS.size()))
		mi.scale = Vector3(width, height, width)
	mi.visibility_range_end = 105.0
	pivot.add_child(mi)
	inst.set_meta("geoms", [mi])


static func _part(root: Node3D, shape: PrimitiveMesh, at: Vector3, tint: Color, parts: Array) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = shape
	mesh.position = at
	mesh.material_override = material(tint)
	root.add_child(mesh)
	parts.append(mesh)
	return mesh


static func _box(root: Node3D, size: Vector3, at: Vector3, tint: Color, parts: Array) -> void:
	var box := BoxMesh.new()
	box.size = size
	_part(root, box, at, tint, parts)


static func _roof_material(tint: Color) -> ShaderMaterial:
	if not _roof_materials.has(tint):
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/remaster_roof.gdshader")
		mat.set_shader_parameter("tile_color", tint)
		_roof_materials[tint] = mat
	return _roof_materials[tint]


static func _house_trim(root: Node3D, size: Vector3, openings: Array[Vector3], parts: Array, door_x: float, door_w: float, door_h: float, porch: bool) -> void:
	var batch := SurfaceTool.new()
	var box := BoxMesh.new()
	for x in [-size.x * 0.485, size.x * 0.485]:
		for z in [-size.z * 0.488, size.z * 0.488]:
			batch.append_from(box, 0, Transform3D(Basis.from_scale(Vector3(0.13, size.y, 0.13)),
				Vector3(x, size.y * 0.5, z)))
	for opening in openings:
		var sill_width := size.x * 0.27
		batch.append_from(box, 0, Transform3D(Basis.from_scale(Vector3(sill_width, 0.085, 0.21)),
			opening - Vector3.UP * size.y * 0.20))
		for side in [-1.0, 1.0]:
			batch.append_from(box, 0, Transform3D(Basis.from_scale(Vector3(size.x * 0.043, size.y * 0.33, 0.055)),
				opening + Vector3(side * size.x * 0.116, 0, 0)))
	# Give the door a readable silhouette from an oblique follow camera.
	# All pieces share the existing trim surface and have no collision.
	if porch:
		var front := size.z * 0.5
		var span := door_w * 1.52
		var reach := minf(door_w * 0.65, 0.56)
		var head := door_h + 0.18
		batch.append_from(box, 0, Transform3D(Basis(Vector3.RIGHT, 0.13) * Basis.from_scale(Vector3(span, 0.11, reach)),
			Vector3(door_x, head, front + reach * 0.5)))
		for side in [-1.0, 1.0]:
			batch.append_from(box, 0, Transform3D(Basis(Vector3.RIGHT, 0.78) * Basis.from_scale(Vector3(0.075, reach * 0.8, 0.075)),
				Vector3(door_x + side * span * 0.37, head - reach * 0.32, front + reach * 0.30)))
		batch.append_from(box, 0, Transform3D(Basis.from_scale(Vector3(span, 0.13, reach)), Vector3(door_x, 0.065, front + reach * 0.46)))
		# The front gable faces the walking route. Trim follows the actual roof slope.
		var rise := size.y * (0.34 / 0.72)
		var run := size.x * 0.55
		for side in [-1.0, 1.0]:
			batch.append_from(box, 0, Transform3D(Basis(Vector3.BACK, -side * atan2(rise, run)) * Basis.from_scale(Vector3(Vector2(run, rise).length(), 0.09, 0.10)),
				Vector3(side * run * 0.5, size.y + size.y * (0.16 / 0.72), front * 1.12)))
	batch.set_material(material(Color("#d3c3a3")))
	var mesh := MeshInstance3D.new()
	mesh.mesh = batch.commit()
	root.add_child(mesh)
	parts.append(mesh)


static func replace_building(inst: Node3D, spec: Dictionary, map_file: String) -> void:
	var orientation := Transform3D(inst.global_basis.orthonormalized(), inst.global_position)
	var inverse := orientation.affine_inverse()
	var bounds := AABB()
	var has_bounds := false
	for mesh: MeshInstance3D in Props.meshes(inst):
		var box := (inverse * mesh.global_transform) * mesh.get_aabb()
		bounds = bounds.merge(box) if has_bounds else box
		has_bounds = true
	if not has_bounds:
		return
	var pivot := _replace(inst)
	var width := bounds.size.x
	var depth := maxf(bounds.size.z, 1.8)
	var height := bounds.size.y
	var centre := bounds.get_center()
	var base := Vector3(centre.x, bounds.position.y, centre.z)
	pivot.global_transform = orientation * Transform3D(Basis.IDENTITY, base)
	var door_x := float(spec.get("door_dx", 0.0)) - base.x
	var id := String(spec.id)
	var main := Color("#cbba98")
	var trim := Color("#e3d7c3")
	var roof := Color("#517e9e")
	var source := String(spec.model).get_file()
	if _try_glb_building(pivot, Vector3(width, height, depth), id, source):
		return
	if source == "gatehouse" or id == "league_gate":
		_gate(pivot, Vector3(width, height, depth), door_x, id == "league_gate")
		return
	if source == "gym":
		var accent: Color = GYM_COLORS.get(map_file.get_file().get_basename(), roof)
		_gym(pivot, door_x,
			Vector3(width, height, depth), accent)
		return
	if LANDMARKS.has(source):
		_landmark(pivot, Vector3(width, height, depth), source,
			door_x)
		return
	if id == "player_house" or source == "pokecenter":
		roof = Color("#bd654a")
	elif source == "pokemart":
		roof = Color("#496d9b")
		main = Color("#e2e4d5")
	elif id in ["lab", "gym"]:
		roof = Color("#718476")
	var wall := height * 0.72
	var front := depth * 0.5
	var parts: Array = []
	_box(pivot, Vector3(width, wall, depth), Vector3(0, wall * 0.5, 0), main, parts)
	_box(pivot, Vector3(width * 1.025, 0.15, depth * 1.04), Vector3(0, 0.13, 0), Color("#aaa79a"), parts)
	var gable := PrismMesh.new()
	gable.size = Vector3(width * 1.12, height * 0.35, depth * 1.14)
	var roof_mesh := _part(pivot, gable, Vector3(0, wall + height * 0.165, 0), roof, parts)
	roof_mesh.material_override = _roof_material(roof)
	# Roof ridge beam + crisp eave fascia trim.
	_box(pivot, Vector3(0.16, 0.14, depth * 1.16), Vector3(0, wall + height * 0.34, 0), roof.darkened(0.24), parts)
	_box(pivot, Vector3(width * 1.12, 0.14, depth * 1.14), Vector3(0, wall, 0), trim, parts)
	# Warm stone wainscoting band along the base.
	_box(pivot, Vector3(width * 1.03, 0.34, depth * 1.045), Vector3(0, 0.22, 0), Color("#9d988c"), parts)
	if source in ["pokecenter", "pokemart"]:
		var mark := Color("#d76a58") if source == "pokecenter" else Color("#5a85ad")
		_box(pivot, Vector3(width * 0.45, wall * 0.18, 0.16),
			Vector3(0, wall * 0.87, front + 0.03), mark, parts)
		if source == "pokecenter":
			# Iconic glowing Pokeball crest on the roof ridge.
			var ball := SphereMesh.new()
			ball.radius = minf(width * 0.11, 0.46)
			ball.height = ball.radius * 2.0
			ball.radial_segments = 14
			ball.rings = 8
			var crest := _part(pivot, ball, Vector3(0, wall + height * 0.24, front * 0.62), Color("#e65042"), parts)
			crest.material_override = _lantern_material()
	if String(spec.id).begins_with("shop_"):
		var awning := Color("#c19a69").lerp(Color("#69918c"), float(posmod(hash(id), 6)) / 5.0)
		_box(pivot, Vector3(width * 0.82, 0.13, 0.65),
			Vector3(0, wall * 0.76, front + 0.19), awning, parts)
	var door_h := minf(wall * 0.73, 1.55)
	var door_w := minf(width * 0.23, 0.92)
	_box(pivot, Vector3(door_w + 0.18, door_h + 0.14, 0.10), Vector3(door_x, door_h * 0.5, front + 0.025), trim, parts)
	_box(pivot, Vector3(door_w, door_h, 0.09), Vector3(door_x, door_h * 0.5, front + 0.08), Color("#465865"), parts)
	# Warm glowing porch lantern beside the entrance.
	var lantern_box := BoxMesh.new()
	lantern_box.size = Vector3(0.14, 0.20, 0.14)
	var lantern_x := door_x + (door_w * 0.68 if door_x <= 0.0 else -door_w * 0.68)
	var lantern := _part(pivot, lantern_box, Vector3(lantern_x, door_h * 0.82, front + 0.15), Color("#fff3cf"), parts)
	lantern.material_override = _lantern_material()
	var openings: Array[Vector3] = []
	for x in [-width * 0.31, width * 0.31]:
		if absf(x - door_x) < door_w * 0.9:
			continue
		for z in [-front, front]:
			_box(pivot, Vector3(width * 0.23, wall * 0.42, 0.09), Vector3(x, wall * 0.60, z), trim, parts)
			var glass_box := BoxMesh.new()
			glass_box.size = Vector3(width * 0.185, wall * 0.32, 0.09)
			var glass := _part(pivot, glass_box, Vector3(x, wall * 0.60, z + signf(z) * 0.036), Color("#547f8c"), parts)
			glass.material_override = _window_glass_material()
			# Window cross mullions.
			_box(pivot, Vector3(0.06, wall * 0.33, 0.105), Vector3(x, wall * 0.60, z + signf(z) * 0.055), trim, parts)
			_box(pivot, Vector3(width * 0.19, 0.055, 0.105), Vector3(x, wall * 0.60, z + signf(z) * 0.055), trim, parts)
			# Front window planter box with colorful blossoms on houses.
			if z > 0.0 and source in ["house", "house_a", "house_b", "house_c", "house2"]:
				_box(pivot, Vector3(width * 0.23, 0.14, 0.22), Vector3(x, wall * 0.37, z + 0.13), Color("#8c5e3c"), parts)
				_box(pivot, Vector3(width * 0.20, 0.09, 0.16), Vector3(x, wall * 0.44, z + 0.14), Color("#46874a"), parts)
				var bloom_col := Color("#ef6c7c") if x < 0.0 else Color("#f2c85b")
				_box(pivot, Vector3(width * 0.16, 0.07, 0.12), Vector3(x, wall * 0.48, z + 0.15), bloom_col, parts)
			openings.append(Vector3(x, wall * 0.60, z + signf(z) * 0.055))
	_house_trim(pivot, Vector3(width, wall, depth), openings, parts, door_x, door_w, door_h,
		not id.begins_with("shop_") and source not in ["pokemart", "pokecenter"])
	if source in ["house", "house_a", "house_b", "house_c", "house2"]:
		var chimney := Vector3(width * 0.26, wall + height * 0.23, -depth * 0.26)
		_box(pivot, Vector3(0.35, height * 0.30, 0.39), chimney, Color("#a77864"), parts)
		_box(pivot, Vector3(0.44, 0.085, 0.47), chimney + Vector3.UP * height * 0.15, trim, parts)
	inst.set_meta("geoms", parts)


static func _gate(pivot: Node3D, size: Vector3, door_x: float, league: bool) -> void:
	var parts: Array = []
	var stone := Color("#a6aeb4") if league else Color("#c1baaa")
	var slate := Color("#353e59") if league else Color("#486477")
	var gold := Color("#c8a356")
	var front := size.z * 0.5
	var opening := size.x * (0.56 if league else 0.26)
	var top := size.y * 0.74
	var wing := (size.x - opening) * 0.5
	if league:
		door_x = 0.0
	for side in [-1.0, 1.0]:
		var x: float = side * (opening + wing) * 0.5
		_box(pivot, Vector3(wing, top, size.z), Vector3(x, top * 0.5, 0), stone, parts)
		_box(pivot, Vector3(wing * 1.08, top * 0.14, size.z * 1.06), Vector3(x, top * 0.07, 0), slate, parts)
		_box(pivot, Vector3(wing * 1.10, top * 0.12, size.z * 1.08), Vector3(x, top * 0.91, 0), stone.lightened(0.22), parts)
		if league:
			_box(pivot, Vector3(wing * 0.62, top * 0.48, 0.12), Vector3(x, top * 0.56, front + 0.03), slate, parts)
			_box(pivot, Vector3(wing * 0.12, top * 0.32, 0.14), Vector3(x, top * 0.56, front + 0.09), gold, parts)
	_box(pivot, Vector3(size.x * 1.04, size.y * 0.17, size.z * 1.07),
		Vector3(0, size.y * 0.80, 0), slate, parts)
	if league:
		for i in range(9):
			var x := opening * (float(i) / 8.0 - 0.5)
			_box(pivot, Vector3(opening * 0.03, top, 0.12), Vector3(x, top * 0.5, front - 0.11), slate, parts)
		for y in [top * 0.31, top * 0.71]:
			_box(pivot, Vector3(opening, top * 0.05, 0.15), Vector3(0, y, front - 0.08), gold, parts)
		var crest := CylinderMesh.new()
		crest.top_radius = size.y * 0.145
		crest.bottom_radius = crest.top_radius
		crest.height = 0.16
		crest.radial_segments = 8
		var badge := _part(pivot, crest, Vector3(0, size.y * 0.90, front + 0.10), gold, parts)
		badge.rotation.x = PI * 0.5
	else:
		var roof := PrismMesh.new()
		roof.size = Vector3(size.x * 1.05, size.y * 0.18, size.z * 1.10)
		var roof_mesh := _part(pivot, roof, Vector3(0, size.y * 0.91, 0), slate, parts)
		roof_mesh.material_override = _roof_material(slate)
		for side in [-1.0, 1.0]:
			_box(pivot, Vector3(opening, top, 0.12), Vector3(door_x * side, top * 0.5, side * front), Color("#66848a"), parts)
	pivot.get_parent().set_meta("geoms", parts)


static func _landmark(pivot: Node3D, size: Vector3, source: String, door_x: float) -> void:
	var profile: Array = LANDMARKS[source]
	var wall: Color = profile[0]
	var trim: Color = profile[1]
	var shoulder: float = profile[2]
	var front := size.z * 0.5
	var wall_h := size.y * shoulder
	var parts: Array = []
	_box(pivot, Vector3(size.x, wall_h, size.z), Vector3(0, wall_h * 0.5, 0), wall, parts)
	var crown := size.y - wall_h
	if source in ["sea_cottage", "fan_club", "pokemon_tower", "mansion", "dojo", "memorial_house"]:
		var roof := PrismMesh.new()
		roof.size = Vector3(size.x * 1.05, crown, size.z * 1.05)
		var roof_mesh := _part(pivot, roof, Vector3(0, wall_h + crown * 0.5, 0), trim, parts)
		roof_mesh.material_override = _roof_material(trim)
	else:
		_box(pivot, Vector3(size.x * 1.02, crown * 0.35, size.z * 1.02),
			Vector3(0, wall_h, 0), trim, parts)
		_box(pivot, Vector3(size.x * 0.68, crown, size.z * 0.72),
			Vector3(0, wall_h + crown * 0.5, 0), wall.darkened(0.13), parts)
		if source == "lab":
			# Oak's Lab iconic rooftop observatory dome & skylight strip.
			var dome := SphereMesh.new()
			dome.radius = minf(size.x * 0.18, 1.35)
			dome.height = dome.radius * 1.7
			dome.radial_segments = 14
			dome.rings = 8
			_part(pivot, dome, Vector3(size.x * 0.18, wall_h + crown * 0.92, -size.z * 0.12), Color("#dde6e8"), parts)
			var skylight := BoxMesh.new()
			skylight.size = Vector3(size.x * 0.42, 0.14, size.z * 0.36)
			var sk_mesh := _part(pivot, skylight, Vector3(-size.x * 0.14, wall_h + crown * 1.02, 0.0), Color("#6ea4be"), parts)
			sk_mesh.material_override = _window_glass_material()
	var rows := clampi(int(wall_h / 1.25), 1, 8)
	for row in rows:
		var y := wall_h * (float(row) + 0.66) / rows
		for col in [-0.37, -0.18, 0.18, 0.37]:
			var x: float = col * size.x
			if row == 0 and absf(x - door_x) < 0.95:
				continue
			for z in [-front, front]:
				_box(pivot, Vector3(size.x * 0.125, wall_h * 0.43 / rows, 0.12),
					Vector3(x, y, z), trim.lightened(0.16), parts)
	var door_h := minf(1.8, wall_h * 0.70)
	_box(pivot, Vector3(1.12, door_h, 0.13), Vector3(door_x, door_h * 0.5, front + 0.05),
		trim.darkened(0.22), parts)
	pivot.get_parent().set_meta("geoms", parts)


static func _gym(pivot: Node3D, door_x: float, size: Vector3, accent: Color) -> void:
	var parts: Array = []
	var front := size.z * 0.5
	var wall := Color("#c8cfce")
	var stone := Color("#798689")
	var glass := accent.lerp(Color("#a4ccd4"), 0.49)
	_box(pivot, size * Vector3(1.0, 0.76, 1.0), Vector3(0, size.y * 0.38, 0), wall, parts)
	_box(pivot, size * Vector3(1.04, 0.13, 1.035), Vector3(0, size.y * 0.815, 0), accent, parts)
	_box(pivot, size * Vector3(0.72, 0.12, 0.72), Vector3(0, size.y * 0.94, 0), stone, parts)
	var door := Vector2(minf(1.14, size.x * 0.21), minf(1.72, size.y * 0.53))
	_box(pivot, Vector3(door.x + 0.23, door.y + 0.18, 0.12), Vector3(door_x, door.y * 0.5, front), accent, parts)
	_box(pivot, Vector3(door.x, door.y, 0.12), Vector3(door_x, door.y * 0.5, front + 0.08), glass, parts)
	_box(pivot, Vector3(0.045, door.y, 0.14), Vector3(door_x, door.y * 0.5, front + 0.12), stone, parts)
	for side in [-1.0, 1.0]:
		for z in [-front, front]:
			var x: float = side * size.x * 0.32
			_box(pivot, Vector3(size.x * 0.22, size.y * 0.29, 0.10),
				Vector3(x, size.y * 0.44, z), glass, parts)
			_box(pivot, Vector3(size.x * 0.10, size.y * 0.76, 0.14),
				Vector3(side * size.x * 0.46, size.y * 0.38, z), stone, parts)
	var badge := CylinderMesh.new()
	badge.top_radius = minf(size.y * 0.13, 0.51)
	badge.bottom_radius = badge.top_radius
	badge.radial_segments = 8
	badge.height = 0.13
	var mark := _part(pivot, badge, Vector3(door_x, size.y * 0.70, front + 0.065), accent, parts)
	mark.rotation.x = PI * 0.5
	pivot.get_parent().set_meta("geoms", parts)


static func grass_mesh() -> ArrayMesh:
	if _grass != null:
		return _grass
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1996
	for i in 9:
		var angle := TAU * float(i) / 9.0 + rng.randf_range(-0.2, 0.2)
		var axis := Vector3(cos(angle), 0, sin(angle))
		var across := Vector3(-axis.z, 0, axis.x)
		var height := rng.randf_range(0.31, 0.62)
		var width := rng.randf_range(0.023, 0.046)
		var base := axis * rng.randf_range(0.025, 0.14)
		var middle := base + axis * rng.randf_range(0.035, 0.13) + Vector3.UP * height * 0.57
		var end := middle + axis * rng.randf_range(0.10, 0.26) + Vector3.UP * height * 0.43
		var points := [base - across * width, base + across * width,
			middle - across * width * 0.72, middle + across * width * 0.72, end]
		var shade := rng.randf_range(0.15, 0.95)
		for j in [0, 2, 1, 1, 2, 3, 2, 4, 3]:
			var vertex: Vector3 = points[j]
			builder.set_uv(Vector2(shade, 1.0 - clampf(vertex.y / 0.62, 0.0, 1.0)))
			builder.add_vertex(vertex)
	builder.generate_normals()
	_grass = builder.commit()
	return _grass


static func flower_mesh(kind: int) -> ArrayMesh:
	var stem := CylinderMesh.new()
	stem.top_radius = 0.012
	stem.bottom_radius = 0.016
	stem.height = 0.18
	stem.radial_segments = 5
	var result := ArrayMesh.new()
	var stems := SurfaceTool.new()
	var petal := _ellipsoid(6)
	var flowers := SurfaceTool.new()
	for i in 3:
		var centre := Vector3((i - 1) * 0.19, 0.0, cos(float(i) * 2.1) * 0.14)
		var height := 0.14 + 0.035 * i
		stems.append_from(stem, 0, Transform3D(Basis.IDENTITY.scaled(Vector3(1, height / 0.18, 1)), centre + Vector3.UP * height * 0.5))
		for j in 5:
			var angle := TAU * j / 5.0
			var offset := Vector3(cos(angle) * 0.043, height, sin(angle) * 0.043)
			flowers.append_from(petal, 0, Transform3D(Basis.IDENTITY.scaled(Vector3(0.065, 0.034, 0.065)), centre + offset))
	stems.set_material(material(Color("#548045")))
	stems.commit(result)
	flowers.set_material(material(Color("#f7e7b0") if kind == 0 else Color("#f0be59")))
	flowers.commit(result)
	return result
