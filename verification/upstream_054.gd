extends SceneTree

var failed := false


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, description: String) -> void:
	if not ok:
		printerr("FAIL ", description)
		failed = true


func _run() -> void:
	var saves = load("res://scripts/state/save_game.gd")
	var mon_script = load("res://scripts/stats/mon.gd")
	var visual = load("res://scripts/aipro_model_visual.gd")
	var classes = load("res://scripts/trainer_class_models.gd")
	var scene := "res://scenes/world/overworld.tscn"
	var folder := OS.get_temp_dir().path_join("aipro-upgrade-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	saves.path = folder.path_join("account.json")
	var legacy := {"game_version":"0.1.0", "save_schema":1, "scene":scene,
			"state":{"player_name":"Original"}, "saved_at":1}
	var file := FileAccess.open(saves.path, FileAccess.WRITE)
	file.store_string(JSON.stringify(legacy))
	file.close()
	check(saves.peek_slot(0).state.player_name == "Original", "read the v0.1.0 slot")
	for i in [1, 2]:
		saves.set_slot(i)
		var record := legacy.duplicate(true)
		record.state.player_name = "Trainer%d" % i
		check(saves.write(record), "write distinct save slot")
		var restored: Dictionary = saves.peek()
		check(restored.aipro_slot == i and restored.game_version == ProjectSettings.get_setting("application/config/version"), "store slot and release")
	check(saves.peek_all().map(func(d): return d.state.player_name) == ["Original", "Trainer1", "Trainer2"], "slot isolation")
	for i in 3:
		DirAccess.remove_absolute(saves.slot_path(i))
	DirAccess.remove_absolute(folder)
	var mon = mon_script.create("Charmander", 10, null, true)
	mon.moves2 = ["ember"]
	mon.active_loadout = 1
	var restored = mon_script.from_dict(mon.to_dict())
	check(restored.shiny and restored.active_moves() == ["ember"], "shiny and second loadout round-trip")
	var sprite := Sprite3D.new()
	root.add_child(sprite)
	var rig: Node3D = visual.attach(sprite, "Charmander", 1.0, true)
	var mesh := rig.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var shiny := mesh.get_surface_override_material(0) as ShaderMaterial
	check(shiny != null and shiny.get_shader_parameter("dex") == 4 and shiny.get_shader_parameter("palette") != null, "3D shiny palette")
	sprite.free()
	var trainers = JSON.parse_string(FileAccess.get_file_as_string("res://data/trainers.json"))
	for id in ["black_belt_daisuke","cooltrainer_caroline","cooltrainer_naomi","cooltrainer_rolando","hiker_dudley","tamer_vincent"]:
		var definition: Dictionary = trainers[id]
		var key: String = classes.for_trainer(definition, str(definition.sprite).get_basename())
		check(ResourceLoader.exists("res://assets/aipro_3d/%s.glb" % key), "3D trainer " + id)
	print("UPGRADE 0.5.4 ", "failed" if failed else "passed")
	quit(1 if failed else 0)
