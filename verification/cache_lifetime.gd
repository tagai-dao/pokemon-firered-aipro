extends SceneTree
## Exercise incremental eviction with retained, shared and in-flight resources.

var checks := 0
var failures := 0


func _initialize() -> void:
	ProjectSettings.set_setting("aipro/league_online_enabled", false)
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL cache ", label)


func _run() -> void:
	var props = load("res://scripts/world/props.gd")
	var sprites = load("res://scripts/pokemon_sprites.gd")
	props.release_scene_cache()
	sprites.release_scene_cache()
	var holder := Node3D.new()
	props._scenes["shared"] = PackedScene.new()
	props._scenes["old"] = PackedScene.new()
	props._mats["coat"] = StandardMaterial3D.new()
	props._mats["unused"] = StandardMaterial3D.new()
	var mesh := BoxMesh.new()
	var key := mesh.get_instance_id()
	props._hull_cache[key] = PackedVector3Array()
	var work: Array = props.trim_work()
	_check(props.trim_slice(work, 1) == 0 and not work.is_empty(), "expired time budget")
	# A new area can adopt a resource after the cache was enumerated.
	holder.set_meta(&"_prop_source", props._scenes["shared"])
	holder.set_meta(&"_material", props._mats["coat"])
	props._scenes["new"] = PackedScene.new()
	_check(props.trim_slice(work, 0) == 2 and work.is_empty(), "finish a suspended sweep")
	_check(props._scenes.keys() == ["shared", "new"] and props._mats.keys() == ["coat"], "live and new resources")
	_check(props._hull_cache.has(key), "active mesh hull")
	holder.free()
	mesh = null
	_check(not is_instance_id_valid(key), "collision cache does not retain meshes")
	_check(props.trim_unused() == 4 and props._hull_cache.is_empty(), "last instance released")

	var old := Node3D.new()
	var live := Node3D.new()
	var added := Node3D.new()
	props._cells[Vector2i.ZERO] = [old, live, old]
	props._tree_cells[Vector2i.ONE] = [old]
	props._scenes["kept"] = PackedScene.new()
	work = props.trim_work(false)
	old.free()
	props._cells[Vector2i.ZERO].append(added)
	_check(props.trim_slice(work, 0) == 0 and props._scenes.has("kept"), "camera-only cleanup")
	_check(props._tree_cells.is_empty() and props._cells[Vector2i.ZERO] == [live, added], "remove dead faders, keep new ones")
	live.free()
	added.free()
	_check(props.trim_unused() == 1 and props._cells.is_empty(), "empty camera cells removed")

	var body = load("res://scripts/creature.gd").new()
	body.species = "Pidgey"
	body.transformed_species = "Caterpie"
	var keep: Dictionary = sprites.party_keys([{"species":"Eevee", "shiny":true}], [body])
	body.free()
	_check(keep.has("Caterpie") and keep.has("Eevee|shiny"), "party and transformed bodies")
	sprites.claim("zone:first", ["Pidgey", "Weedle"])
	sprites.claim("zone:second", ["Pidgey"])
	for id in ["Pidgey", "Weedle", "Caterpie", "Eevee|shiny", "Meowth", "Oddish", "Zubat"]:
		sprites._cache[id] = {}
	sprites._preparing["Meowth"] = true
	sprites._full_loading["Oddish"] = true
	_check(sprites.release("zone:first", keep) == 1 and sprites._cache.has("Pidgey"), "shared zone ownership")
	_check(sprites.trim_unowned(keep) == 1 and not sprites._cache.has("Zubat"), "stray sprite")
	_check(sprites._cache.size() == 5 and sprites._cache.has("Meowth") and sprites._cache.has("Oddish"),
		"outstanding animation loads")
	sprites._preparing.clear()
	sprites._full_loading.clear()
	_check(sprites.release("zone:second", keep) == 1 and sprites.trim_unowned(keep) == 2, "last owner left")
	_check(sprites.trim({}) == 2 and sprites._cache.is_empty(), "scene transition")
	_check_zone_cleanup()
	if OS.has_feature("web"):
		await _check_web_sheets(sprites)
	print("CACHE_LIFETIME checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _check_web_sheets(sprites) -> void:
	var field: Dictionary = sprites._field_spec("Pikachu")
	_check(field.has("pmd") and field.pmd.Idle.texture != null and not field.has("icon"), "field idle without menu")
	_check(field.pmd.Attack.texture == null and field.pmd.Walk.texture == null, "defer unused poses")
	_check(sprites.resolve_chain("Pikachu", ["missing", "Attack"]) == "Attack" and field.pmd.Attack.texture != null,
		"direct action before warmup")
	var menu: Dictionary = await sprites.prepare_species("Pikachu")
	_check(menu.icon != null and menu.party_icon != null and menu.front != null and menu.texture == field.texture,
		"menu fills deferred portraits and preserves idle")
	# Exhaust this frame's allowance to exercise cancellation on fast devices too.
	sprites._sheet_frame = Engine.get_process_frames()
	sprites._sheet_start = Time.get_ticks_usec() - 10000
	sprites.want_full("Pikachu")
	var pending = sprites._full_loading.get("Pikachu")
	sprites.want_full("Pikachu")
	_check(pending != null and sprites._full_loading.get("Pikachu") == pending, "coalesce duplicate requests")
	sprites.want_full("Pidgey", true)
	_check(sprites._full_loading.size() == 2 and sprites.trim_unowned({}) == 0, "one budget shared by both sides")
	sprites.drop_full({"Pidgey|shiny": true})
	_check(not sprites._full_loading.has("Pikachu") and sprites._full_loading.has("Pidgey|shiny")
		and field.pmd.Attack.texture == null, "cancel one fighter")
	sprites.want_full("Pikachu")
	_check(sprites._full_loading.get("Pikachu") != pending, "replacement has its own request")
	await sprites.load_full("Pikachu")
	await sprites.load_full("Pidgey", true)
	_check(sprites.is_full("Pikachu") and sprites.is_full("Pidgey", true) and sprites._full_loading.is_empty(),
		"await both fighters through cancellation")
	var shiny: Dictionary = sprites.spec("Pidgey", true)
	_check(shiny.icon != null and "/pmd_shiny/" in String(shiny.pmd.Attack.path), "separate shiny sheets")
	sprites.drop_full({})
	_check(not sprites.is_full("Pikachu") and field.pmd.Idle.texture != null, "keep idle after battle")
	sprites._sheet_frame = Engine.get_process_frames()
	sprites._sheet_start = Time.get_ticks_usec() - 10000
	sprites.want_full("Pikachu")
	sprites.release_scene_cache()
	await process_frame
	await process_frame
	_check(sprites._cache.is_empty() and sprites._full_loading.is_empty() and field.pmd.Attack.texture == null,
		"scene change cannot revive a previous request")


func _check_zone_cleanup() -> void:
	var stream = load("res://scripts/world/zone_streamer.gd").new()
	_check(stream._cleanup_budget(1, 1000) == 2.0 and stream._cleanup_budget(2, 17667) == 2.0,
		"small slices at 60 Hz")
	_check(stream._cleanup_budget(2, 19667) == 0.0, "only one slice per frame")
	var budget := 0.0
	for frame in range(3, 35):
		budget = stream._cleanup_budget(frame, 17667 + (frame - 2) * 120000)
	_check(budget > 9.0 and budget <= 10.0, "slow device with bounded work")
	_check(stream._cleanup_budget(40, 5000000) == 2.0 and stream._cleanup_budget(41, 15000000) == 2.0,
		"no extra work after an idle period or tab switch")

	var retired := Node3D.new()
	var next := Node3D.new()
	var moved := Node3D.new()
	var gone := Node3D.new()
	var trees := Node3D.new()
	retired.add_child(moved)
	retired.add_child(gone)
	retired.add_child(trees)
	for i in 256:
		var tree := Node3D.new()
		tree.set_meta(&"tree_card", true)
		tree.add_child(MeshInstance3D.new())
		trees.add_child(tree)
	stream._doom("old", retired)
	stream._reap(0.0)
	_check(is_instance_valid(retired) and stream._doomed.size() == 1, "expired slice keeps a tree row pending")
	moved.reparent(next, false)
	gone.free()
	stream._reap_all()
	_check(not is_instance_valid(retired) and not is_instance_valid(trees) and stream._doomed_ids.is_empty(),
		"complete retirement despite an already released child")
	_check(is_instance_valid(moved) and moved.get_parent() == next, "preserve a child adopted by a live zone")
	next.free()
	stream.free()
