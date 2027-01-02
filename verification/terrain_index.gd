extends SceneTree
## Compare the spatial index with the original full-map queries. Run under
## --headless from the project with --script ../verification/terrain_index.gd.

var failures := 0


func _initialize() -> void:
	ProjectSettings.set_setting("aipro/league_online_enabled", false)
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		if failures <= 5:
			printerr("FAIL terrain index ", label)


func _run() -> void:
	var builder = load("res://scripts/world/world_builder.gd")
	var original = builder.new()
	var indexed = builder.new()
	var path := "res://data/maps/safari_zone.json"
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	for world in [original, indexed]:
		world.map_file = path
		world.data = data
	indexed._index_terrain()
	_check(not indexed._terrain_cells.is_empty(), "expected dense map index")
	var candidates := 0
	var elapsed := [0, 0]
	var rng := RandomNumberGenerator.new()
	for layer in data.scatter:
		for area in layer.areas:
			candidates += int(float(area[2]) * float(area[3]) * float(layer.density))
		var results := []
		var end_states := []
		for i in 2:
			rng.seed = hash(path)
			var start := Time.get_ticks_usec()
			results.append([original, indexed][i]._layer_transforms_pure(layer, rng))
			elapsed[i] += Time.get_ticks_usec() - start
			end_states.append(rng.state)
		_check(results[0] == results[1] and end_states[0] == end_states[1], "placements " + layer.name)
	var probes := 0
	for plateau in data.plateaus:
		var r: Array = plateau.rect
		for x in [r[0], r[0] + r[2]]:
			for z in [r[1], r[1] + r[3]]:
				for offset in [-1.0, -0.6, -0.01, 0.0, 0.01, 0.6, 1.0]:
					var p := Vector3(x + offset, 0.0, z - offset)
					_check(original._blocked(p) == indexed._blocked(p)
						and original.height_at(p.x, p.z) == indexed.height_at(p.x, p.z)
						and original._height_excluding(p.x, p.z, plateau) == indexed._height_excluding(p.x, p.z, plateau),
						"plateau edge " + str(p))
					probes += 1
	# A rebuild must drop stale cells, including when switching to a map
	# with ramps that require the full set of surrounding levels.
	indexed.data = {"plateaus": [{"ramps": [{"inset": true}]}], "scatter": [{}]}
	indexed._index_terrain()
	_check(indexed._terrain_cells.is_empty(), "ramp fallback")
	original.free()
	indexed.free()
	print("TERRAIN_INDEX candidates=", candidates, " edges=", probes,
		" usec=", elapsed, " failures=", failures)
	quit(1 if failures else 0)
