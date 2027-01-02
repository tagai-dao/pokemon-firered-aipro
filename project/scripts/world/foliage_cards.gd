extends Node3D

const Props: = preload("res://scripts/world/props.gd")
const Meadow := preload("res://scripts/coast/meadow.gd")
const SHADER: = preload("res://shaders/hgss_foliage.gdshader")
const GRASS: = "res://assets/sprites/foliage/pallet_roadside_atlas_v1.png"
const BUSHES: = "res://assets/sprites/foliage/pallet_bushes_atlas_v1.png"
static var _frames: = {}
var count: = 0
var bushes: = 0

static func frames(path: String, _columns: int, _rows: int) -> Array:
	if _frames.has(path): return _frames[path]
	var forest: = path == "res://assets/sprites/foliage/viridian/understory-v1.png"
	var style: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/sprites/foliage/viridian/understory-v1.json")) if forest else JSON.parse_string(FileAccess.get_file_as_string("res://data/foliage_styles.json")).pallet_2d
	var entries: Array = style.bush_frames if path == BUSHES else style.frames
	var texture: Texture2D = load(path)
	var result: = []
	for entry in entries:
		var mat: = ShaderMaterial.new()
		mat.shader = preload("res://shaders/pallet_meadow.gdshader") if path == GRASS or path == BUSHES else SHADER
		mat.set_shader_parameter("albedo_tex", texture)
		mat.set_shader_parameter("uv_rect", Vector4(entry.uv[0], entry.uv[1], entry.uv[2], entry.uv[3]))
		mat.set_shader_parameter("tint", Color(0.90, 0.92, 0.88))
		mat.set_shader_parameter("match_leaf_palette", true)
		if forest:
			mat.set_shader_parameter("leaf_shadow", Color.html(style.palette[0]))
			mat.set_shader_parameter("leaf_mid", Color.html(style.palette[1]))
			mat.set_shader_parameter("leaf_light", Color.html(style.palette[2]))
		else:
			mat.set_shader_parameter("leaf_shadow", Color("#3a6b28"))
			mat.set_shader_parameter("leaf_mid", Color("#528e36"))
			mat.set_shader_parameter("leaf_light", Color("#72b446"))
		mat.set_shader_parameter("sway", 0.035)
		result.append({"material": mat, "aspect": entry.aspect})
	_frames[path] = result
	return result




static func _cottage_beds(data: Dictionary) -> Array:
	# Two staggered drifts under the front window, inside the fence and
	# clear of the front step. Use the existing white and yellow flowers.
	var beds := []
	for house in data.get("buildings", []):
		if house.id not in ["player_house", "rival_house"]:
			continue
		var mirror := -1.0 if house.id == "rival_house" else 1.0
		var win := Vector2(house.pos[0] + 1.10, house.pos[1] + 2.25)
		for spot in [Vector3(-0.78, 0.08, 0.32), Vector3(-0.53, -0.04, 0.51),
				Vector3(-0.29, 0.12, 0.42), Vector3(-0.12, -0.08, 0.54),
				Vector3(0.23, 0.05, 0.48), Vector3(0.45, -0.05, 0.55),
				Vector3(0.70, 0.14, 0.38)]:
			var point := win + Vector2(spot.x * mirror, spot.y)
			var frame := 1 if spot.z < 0.40 else (4 if spot.z < 0.50 else 5)
			beds.append({"pos": [point.x, point.y], "height": spot.z, "frame": frame, "y": 0.0})
	return beds


static func _sort(data: Dictionary) -> Dictionary:
	var default_atlas: = String(data.get("foliage_atlas", GRASS))
	var groups: = {}
	var stats: = {"flowers": 0, "planter": 0, "bushes": 0}
	var cards: Array = data.get("foliage_cards", [])
	var patches: FastNoiseLite
	if data.get("id") == "pallet_town":
		cards = cards + _cottage_beds(data)
		patches = FastNoiseLite.new()
		patches.seed = 1107
		patches.frequency = 0.26
		patches.fractal_octaves = 2
	for plant in cards:
		var s: = float(plant.height)
		if patches != null and (plant.has("lawn") or plant.has("tree_base") or plant.has("flower_cluster")):
			# Sample by world position, not by card index: the mobile subset
			# and a reloaded zone keep the same clearings and flower patches.
			var density := patches.get_noise_2d(plant.pos[0], plant.pos[1])
			if plant.has("tree_base") and density < -0.04:
				continue
			if plant.frame >= 4:
				if density < 0.12:
					continue
				s *= 1.18 + 0.16 * density
			elif plant.has("lawn") and density < 0.02:
				continue
		var atlas_path: = String(plant.get("atlas", default_atlas))
		var cx: = floori(float(plant.pos[0]) / 8.0)
		var cz: = floori(float(plant.pos[1]) / 8.0)
		var key: = "%s_%d_%d_%d" % [atlas_path.get_file(), plant.frame, cx, cz]
		var group = groups.get(key)
		if group == null:
			group = {"frame": int(plant.frame), "atlas": atlas_path, "count": 0, "rows": [], 
				"origin": Vector3((cx + 0.5) * 8, 0, (cz + 0.5) * 8)}
			groups[key] = group
		var o: Vector3 = group.origin

		(group.rows as Array).append_array([s, 0.0, 0.0, float(plant.pos[0]) - o.x, 
			0.0, s, 0.0, float(plant.y) + 0.012, 0.0, 0.0, s, float(plant.pos[1]) - o.z])
		group.count += 1
		if plant.frame >= 4: stats.flowers += 1
		if plant.get("planter", false): stats.planter += 1
		if plant.get("wall_cover", false): stats.bushes += 1
	for key in groups:
		groups[key]["buffer"] = PackedFloat32Array(groups[key].rows)
		groups[key].erase("rows")
	return {"groups": groups, "stats": stats}



func build(prop_root: Node3D, data: Dictionary, tick: = Callable(), off_thread: = Callable()) -> void :
	var sorted: Dictionary = data.get("foliage_draw", {})
	data.erase("foliage_draw")
	var coastal_road:bool=data.get("id","") in preload("res://scripts/coast/littoral.gd").ROADS
	if data.get("id","") in preload("res://scripts/coast/districts.gd").GREEN:
		if not sorted.is_empty():
			count = await Meadow.display(self, sorted, tick)
			return
		var mobile := Settings.mobile_web
		if off_thread.is_valid():
			if not await off_thread.call(func() -> void: sorted.merge(Meadow.sample(data, mobile))):
				return
		else:
			sorted = Meadow.sample(data,mobile)
		count = await Meadow.display(self,sorted,tick)
		return
	if sorted.is_empty():
		if off_thread.is_valid():
			if not await off_thread.call( func() -> void : sorted.merge(_sort(data))): return
		else:
			sorted = _sort(data)
	var groups: Dictionary = sorted.groups
	set_meta("flower_sprites", sorted.stats.flowers)
	set_meta("planter_flower_sprites", sorted.stats.planter)
	bushes += sorted.stats.bushes
	for key in groups:
		var group: Dictionary = groups[key]
		var frame: Dictionary = frames(group.atlas, 4, 2)[group.frame]
		var quad: = QuadMesh.new()
		quad.size = Vector2(float(frame.aspect), 1)
		quad.center_offset.y = 0.5
		var mm: = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = quad
		mm.instance_count = group.count
		mm.buffer = group.buffer
		var origin: Vector3 = group.origin
		var node: = MultiMeshInstance3D.new()
		node.name = "Cards_" + key
		node.position = origin
		node.multimesh = mm
		node.material_override = frame.material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.extra_cull_margin = 0.5
		if coastal_road:
			# The eight-metre panels are centred in their own local cells.
			# Beyond this distance their individual blades are under two pixels.
			node.visibility_range_end=37.
			node.visibility_range_end_margin=3.
		Props.pallet_decor(node, true)
		add_child(node)
		count += mm.instance_count
		if tick.is_valid() and not await tick.call(): return
	var bush_atlas: = frames(BUSHES, 2, 2)
	for old in prop_root.get_children():


		if not is_instance_valid(old): continue
		if not old.has_meta("geoms"): continue
		var is_bush: = false
		for geom in old.get_meta("geoms"):
			is_bush = is_bush or (geom is MeshInstance3D and geom.mesh != null and geom.mesh.resource_path.contains("berry_bush_full.glb"))
		if not is_bush: continue
		for geom in old.get_meta("geoms"):
			geom.visible = false
		var at: Vector3 = old.global_position
		var index: = int(fposmod(sin(at.x * 127.1 + at.z * 311.7) * 43758.5453, 1.0) * 4) % 4
		var frame: Dictionary = bush_atlas[index]
		var quad: = QuadMesh.new()
		quad.size = Vector2(1.03, 1.03 / float(frame.aspect))
		quad.center_offset.y = quad.size.y / 2
		var bush: = MeshInstance3D.new()
		bush.name = "Bush2D"
		bush.mesh = quad
		bush.material_override = frame.material
		bush.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bush.extra_cull_margin = 0.6
		if coastal_road:
			bush.visibility_range_end=49.
			bush.visibility_range_end_margin=3.
		Props.pallet_decor(bush, true)
		old.add_child(bush)
		bushes += 1
		if tick.is_valid() and not await tick.call(): return
