extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	# Hold scene dependencies before threaded transitions on headless Godot.
	var _scene_overworld = load("res://scenes/world/overworld.tscn")
	var _scene_door = load("res://scenes/door.tscn")
	var _scene_pallet_town_interiors = load("res://scenes/interiors/pallet_town_interiors.tscn")
	var game = root.get_node("Game")
	var debug = root.get_node("Debug")
	var trans = root.get_node("Transitions")
	debug.auto_dialog = true
	debug.auto_test_party = false
	debug.no_encounters = true
	root.get_node("Settings").mobile_web = true
	game.state.reset_new_game()
	var mon = game.state.add_starter("Charmander", 5)
	var home: Dictionary = game.state.heal_point()
	await trans.go_to("res://scenes/world/overworld.tscn", "start", true)
	game.state.money = 101
	for same_interior in [false, true]:
		var before := current_scene.get_instance_id()
		mon.hp = 0
		await game.whiteout()
		var p: Node3D = game.get_player()
		var target := Vector3(home.pos[0], home.pos[1], home.pos[2])
		if current_scene.scene_file_path != home.scene or p.global_position.distance_to(target) > 1.0 \
				or mon.hp != mon.max_hp or not p.controls_enabled or game.state.money != (26 if same_interior else 51) \
				or (before == current_scene.get_instance_id()) != same_interior:
			printerr("Whiteout mismatch ", current_scene.scene_file_path, " ", p.global_position, " ", game.state.money)
			quit(1)
			return
	print("Whiteout returned home, restored HP and control, and settled each loss once.")
	await preload("audio_shutdown.gd").drain(self)
	quit()
