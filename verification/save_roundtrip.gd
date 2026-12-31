extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print("OK " if ok else "FAILED ", label)
	if not ok:
		failures += 1

func run() -> void:
	var save = load("res://scripts/state/save_game.gd")
	var base := "user://isolated-roundtrip-%s" % Time.get_ticks_usec()
	if DirAccess.make_dir_absolute(ProjectSettings.globalize_path(base)) != OK:
		quit(1)
		return
	save.path = base.path_join("save.json")
	save.legacy_path = ""
	save.enabled = false
	var _world = load("res://scenes/world/overworld.tscn")
	var game = root.get_node("Game")
	root.get_node("Debug").no_encounters = true
	root.get_node("Debug").no_trainers = true
	await game.start_checkpoint("pallet")
	await create_timer(1.0).timeout
	save.enabled = false
	var p = game.get_player()
	var pos: Vector3 = p.global_position
	game.state.player_name = "测试 🍃"
	game.state.money = 4817
	game.state.add_item("potion", 5)
	var count: int = game.state.item_count("potion")
	var species = game.state.party[0].species
	for i in save.SLOTS:
		save.set_slot(i)
		game.state.money = 4817 + i
		check(save.save_now(), "write slot %d" % i)
		check(not FileAccess.file_exists(save.slot_path(i) + ".tmp"), "temporary file promoted")
	game.state.money = 0
	game.state.player_name = "Mutated"
	game.state.add_item("potion", 1)
	p.global_position.x += 3.0
	save.set_slot(1)
	check(await save.restore(), "restore world")
	save.enabled = false
	check(game.state.player_name == "测试 🍃" and game.state.money == 4818, "name and money")
	check(game.state.item_count("potion") == count and game.state.party[0].species == species, "inventory and party")
	check(game.get_player().global_position.distance_to(pos) < 0.1, "player position")
	for i in save.SLOTS:
		var data: Dictionary = save.peek_slot(i)
		check(int(data.state.money) == 4817 + i and int(data.aipro_slot) == i, "isolated slot %d" % i)
	# Simulate Android shared storage and a local fallback written in the same second.
	var primary: String = save.slot_path(1)
	var local_dir := base.path_join("fallback")
	DirAccess.make_dir_absolute(ProjectSettings.globalize_path(local_dir))
	save.legacy_path = local_dir.path_join("save.json")
	var fallback := local_dir.path_join("save1.json")
	var newer: Dictionary = save.peek_file(primary)
	newer.saved_at_ms = int(newer.saved_at_ms) + 100
	newer.state.money = 6132
	var main_text := FileAccess.get_file_as_string(primary)
	for attempt in 3:
		check(save._store(primary, main_text) and save._store(fallback, JSON.stringify(newer)), "dual path fixture")
		if FileAccess.get_modified_time(primary) == FileAccess.get_modified_time(fallback):
			break
	check(FileAccess.get_modified_time(primary) == FileAccess.get_modified_time(fallback), "same second")
	check(save.read_path_for(1) == fallback and int(save.peek_slot(1).state.money) == 6132, "newer fallback wins tie")
	# Let the restored world complete deferred scene and resource work before shutdown.
	await create_timer(2.0).timeout
	# The dummy audio thread can still own the restored map's music at exit.
	# Use the same shutdown path as the badge and title roundtrips.
	await preload("compact.gd").settle(self)
	print("ROUNDTRIP failures=", failures)
	quit(0 if not failures else 1)
