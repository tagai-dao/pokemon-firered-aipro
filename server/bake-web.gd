extends SceneTree
## Bake deterministic CPU-heavy scenery in the isolated export snapshot.
## The source maps, original foliage and procedural builders remain intact.


func _initialize() -> void:
	ProjectSettings.set_setting("aipro/league_online_enabled", false)
	call_deferred("_run")


# Use the post-import references. Different models can share a texture
# whose file name belongs to only one of them in the staged Web project.
func _index_field_models() -> bool:
	var kits := {}
	for city in ["celadon", "cerulean", "pewter", "vermilion", "viridian"]:
		var kit: String = city + "_kit"
		var folder := "res://assets/models/" + kit + "/"
		var models := {}
		for file in DirAccess.get_files_at(folder):
			if not file.ends_with(".glb"):
				continue
			var images: Array[String] = []
			for ref in ResourceLoader.get_dependencies(folder + file):
				var path := ref.split("::")[-1]
				images.append(path.trim_prefix(folder))
			images.sort()
			models[file.get_basename()] = images
		kits[kit] = models
	var out := FileAccess.open("res://data/web_field_models.json", FileAccess.WRITE)
	if out == null:
		return false
	out.store_string(JSON.stringify(kits))
	out.close()
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/web_field_models.json")) == kits


func _save_mesh(mesh: ArrayMesh, path: String) -> bool:
	if not mesh or mesh.get_surface_count() == 0:
		return false
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	return ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS) == OK


# Remaster hides these meshes after measuring them. Keep the imported node
# hierarchy and local bounds for collision, door anchors and camera fades.
# A separate scene lets visible instances of the same model keep their art.
func _bake_building_guide(props: Script, model: String) -> bool:
	var source := load(props.model_path(model)) as PackedScene
	if not source:
		return false
	var building := source.instantiate()
	var meshes: Array = props.meshes(building)
	for part: MeshInstance3D in meshes:
		var bounds := part.get_aabb()
		part.mesh = part.mesh.create_placeholder()
		if part.get_aabb() != bounds:
			building.free()
			return false
	var guide := PackedScene.new()
	var packed := not meshes.is_empty() and guide.pack(building) == OK
	building.free()
	if not packed:
		return false
	var path: String = props.building_guide_path(model)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	return ResourceSaver.save(guide, path, ResourceSaver.FLAG_COMPRESS) == OK \
			and ResourceLoader.get_dependencies(path).is_empty()


func _bake_scatter(world: Script, name: String, data: Dictionary) -> bool:
	# Run the ordinary builder so earlier placements and per-instance colour
	# draws advance its RNG exactly as they do on a live map.
	var layers := []
	var builder = world.new()
	builder.map_file = "res://data/maps/" + name
	builder.frame_budget = 0
	builder.scatter_generated.connect(func(before: int, after: int, placements: Dictionary) -> void:
		layers.append({"before": before, "after": after, "placements": placements}))
	root.add_child(builder)
	var complete: bool = builder.is_decorated
	builder.free()
	if not complete or layers.size() != data.scatter.size():
		return false
	var path: String = world.scatter_cache_path(data.id)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var stream := FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if not stream or not stream.store_var({"map": world.scatter_signature(data), "layers": layers}, false):
		return false
	stream.close()
	if world.read_scatter(path, data) != layers:
		return false
	print("WEB_SCATTER_OK ", data.id, " layers=", layers.size())
	return true


func _bake_cliffs(world: Script, data: Dictionary) -> int:
	# A single large wall can take hundreds of milliseconds to triangulate
	# on the browser thread. Keep small walls procedural to limit downloads.
	const MIN_VERTICES := 8192
	var builder = world.new()
	builder.data = data
	builder._index_terrain()
	var count := 0
	for p in data.get("plateaus", []):
		if p.has("masonry") or p.has("round_rim") or float(p.get("bevel", 0.0)) > 0.0:
			continue
		var lines: Array = builder.cliff_lines(p)
		for i in lines.size():
			# The wall grid is capped at 40 rows plus the top edge.
			if (lines[i].points.size() + 1) * 41 < MIN_VERTICES:
				continue
			var mesh: ArrayMesh = builder.cliff_mesh(p, lines[i], i)
			if mesh.surface_get_array_len(0) < MIN_VERTICES:
				continue
			var path: String = world.cliff_cache_path(data.id, p.id, i)
			if not _save_mesh(mesh, path):
				builder.free()
				return -1
			count += 1
	builder.free()
	return count


func _run() -> void:
	if not DirAccess.dir_exists_absolute("res://data/zone_foliage"):
		push_error("Expected a staged Web project")
		quit(1)
		return
	if not _index_field_models():
		push_error("Could not record imported field model dependencies")
		quit(1)
		return
	var vista := load("res://scripts/world/vista_horizon.gd")
	var rim := load("res://scripts/world/terrain/round_rim.gd")
	var world := load("res://scripts/world/world_builder.gd")
	var foliage := load("res://scripts/world/foliage_cards.gd")
	var meadow := load("res://scripts/coast/meadow.gd")
	var districts := load("res://scripts/coast/districts.gd")
	for ring in vista.RINGS:
		var mesh: ArrayMesh = vista._ridge_mesh(ring[1], ring[2], ring[3], ring[4],
				ring[5].srgb_to_linear(), ring[6].srgb_to_linear())
		if not _save_mesh(mesh, "res://data/web_geometry/vista/" + ring[0] + ".res"):
			quit(1)
			return
	var count := 0
	var cliffs := 0
	var guides := {}
	for name in DirAccess.get_files_at("res://data/maps"):
		if not name.ends_with(".json"):
			continue
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/" + name))
		for spec in data.get("buildings", []):
			var model := String(spec.model)
			if not model.contains("_kit/") or guides.has(model) or not world.Remaster.has_building_model(name, spec):
				continue
			if not _bake_building_guide(world.Props, model):
				push_error("Building guide failed for " + model)
				quit(1)
				return
			guides[model] = true
		if not data.get("scatter", []).is_empty() and not _bake_scatter(world, name, data):
			push_error("Scatter cache round-trip failed for " + name)
			quit(1)
			return
		var walls := _bake_cliffs(world, data)
		if walls < 0:
			push_error("Cliff bake failed for " + name)
			quit(1)
			return
		cliffs += walls
		for plateau in data.get("plateaus", []):
			if not plateau.has("round_rim"):
				continue
			var pair: Dictionary = rim.build(plateau)
			for label in ["top", "wall"]:
				var path := "res://data/web_geometry/%s/%s_%s.res" % [data.id, plateau.id, label]
				if not _save_mesh(pair[label], path):
					quit(1)
					return
		if not data.has("foliage_file"):
			continue
		for mobile in [false, true]:
			var file: String = data.mobile_foliage_file if mobile else data.foliage_file
			var cards = world._read_foliage(file)
			if not cards is Array:
				quit(1)
				return
			data["foliage_cards"] = cards
			var draw: Dictionary = meadow.sample(data, mobile) if data.id in districts.GREEN else foliage._sort(data)
			draw["source_count"] = cards.size()
			var path: String = world.draw_cache_path(file)
			DirAccess.make_dir_recursive_absolute(path.get_base_dir())
			var stream := FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
			if not stream or not stream.store_var(draw, false):
				quit(1)
				return
			stream.close()
			var check := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
			if not check or check.get_var(false) != draw:
				push_error("Foliage cache round-trip failed for " + path)
				quit(1)
				return
			check.close()
			count += 1
	print("WEB_BAKE_OK ", count, " foliage datasets, ", cliffs, " large cliffs, ", guides.size(), " building guides")
	quit(0)
