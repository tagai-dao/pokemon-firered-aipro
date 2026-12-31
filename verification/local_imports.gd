extends SceneTree
## Independent native import check. The original Metal captures establish
## on-screen visibility. This checks the current local cache without a window.
const DIRECTORY := "res://assets/coast/"
const LENS := preload("res://scripts/coast/lens_table.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_inspect")


func _expect(ok: bool, label: String) -> bool:
	if not ok:
		print("FAIL ", label)
		failures += 1
	return ok


func _inventory(source: String) -> Dictionary:
	var config := ConfigFile.new()
	if not _expect(config.load(source + ".import") == OK, source + " sidecar"):
		return {}
	var imported := String(config.get_value("remap", "path", ""))
	if not _expect(imported.begins_with("res://.godot/imported/") and imported.ends_with(".scn"), source + " destination"):
		return {}
	if not _expect(config.get_value("deps", "source_file") == source, source + " mapping"):
		return {}
	var cache := imported.get_basename() + ".md5"
	if not _expect(FileAccess.file_exists(cache) and FileAccess.file_exists(imported), source + " compiled scene"):
		return {}
	var record := FileAccess.get_file_as_string(cache)
	for item in [[source, "source_md5"], [imported, "dest_md5"]]:
		var digest := FileAccess.get_md5(item[0])
		if not _expect(digest.length() == 32 and record.contains('%s="%s"' % [item[1], digest]), source + " stale " + item[1]):
			return {}
	var packed := ResourceLoader.load(source, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if not _expect(packed != null and packed.can_instantiate(), source + " load"):
		return {}
	var scene := packed.instantiate()
	if not _expect(scene is Node3D, source + " root"):
		if scene:
			scene.free()
		return {}
	var parts := scene.find_children("*", "MeshInstance3D", true, false)
	if scene is MeshInstance3D:
		parts.append(scene)
	var vertices := 0
	var triangles := 0
	var slots := 0
	var painted := 0
	var resources := {}
	for piece: MeshInstance3D in parts:
		var mesh := piece.mesh as ArrayMesh
		if not _expect(mesh != null, source + " missing mesh"):
			continue
		_expect(piece.transform.is_finite() and mesh.get_aabb().is_finite(), source + " bounds")
		_expect(mesh.get_surface_count() > 0, source + " missing surface")
		resources[mesh.get_instance_id()] = true
		for i in mesh.get_surface_count():
			slots += 1
			if piece.get_active_material(i) != null:
				painted += 1
			var n := mesh.surface_get_array_len(i)
			var indices := mesh.surface_get_array_index_len(i)
			var length := indices if indices > 0 else n
			_expect(n > 0, source + " empty vertex array")
			vertices += n
			var primitive := mesh.surface_get_primitive_type(i)
			if primitive == Mesh.PRIMITIVE_TRIANGLES:
				_expect(length > 0 and length % 3 == 0, source + " invalid triangle list")
				triangles += int(length / 3.0)
			elif primitive == Mesh.PRIMITIVE_TRIANGLE_STRIP:
				triangles += maxi(0, length - 2)
	_expect(vertices > 0 and triangles > 0, source + " empty model")
	var summary := {
		"id":source.get_file().get_basename(), "source":FileAccess.get_sha256(source),
		"cache":FileAccess.get_sha256(imported), "nodes":parts.size(), "resources":resources.size(),
		"vertices":vertices, "triangles":triangles, "surfaces":slots, "materials":painted
	}
	scene.free()
	return summary


func _inspect() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() != "headless" or args.is_empty() or not args[0].is_absolute_path():
		print("Run --headless with an absolute, unused output filename")
		quit(2)
		return
	var dest := args[0]
	if FileAccess.file_exists(dest):
		print("Choose a new output file")
		quit(2)
		return
	var entry := String(ProjectSettings.get_setting("application/run/main_scene"))
	_expect(entry == "res://scenes/front/boot.tscn" and ResourceLoader.exists(entry), "formal entry")
	var dex := load("res://scripts/dex.gd")
	var roster := {}
	for code in dex.all_species():
		var number := int(dex.species(code).get("dex_no", 0))
		if number >= 1 and number <= 151:
			roster[number] = String(code)
	_expect(roster.size() == 151 and LENS.FRAMES.size() == 151, "wrist roster")
	for code: String in roster.values():
		var values: Array = LENS.FRAMES.get(code, [])
		_expect(values.size() == 48, "16 lens samples for " + code)
		for i in range(2, values.size(), 3):
			_expect(values[i] > 0, "invalid diameter for " + code)
	var records := []
	for name in DirAccess.get_files_at(DIRECTORY):
		if not name.ends_with(".glb"):
			continue
		var item := _inventory(DIRECTORY + name)
		if not item.is_empty():
			records.append(item)
		if records.size() % 12 == 0:
			print("SCENES ", records.size())
			await process_frame
	_expect(records.size() == 176, "scene count")
	var proof := {
		"main":entry, "version":Engine.get_version_info().string,
		"lens":FileAccess.get_sha256("res://scripts/coast/lens_table.gd"),
		"wrist":LENS.FRAMES.size(), "scenes":records, "failures":failures
	}
	var output := FileAccess.open(dest, FileAccess.WRITE)
	if _expect(output != null, "write report"):
		output.store_string(JSON.stringify(proof, "\t") + "\n")
		output.close()
	print("IMPORT_CHECK models=", records.size(), " wrist=", LENS.FRAMES.size(), " failures=", failures)
	quit(1 if failures else 0)
