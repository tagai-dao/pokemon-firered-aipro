extends SceneTree

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	# Hold scene dependencies before threaded transitions on headless Godot.
	var _scene_overworld = load("res://scenes/world/overworld.tscn")
	var game = root.get_node("Game")
	var debug = root.get_node("Debug")
	var story = root.get_node("Story")
	debug.auto_test_party = false
	debug.auto_dialog = true
	debug.no_encounters = true
	game.state.reset_new_game()
	game.start_night_prologue()
	await root.get_node("Transitions").go_to("res://scenes/world/overworld.tscn", "woods_east", true)
	var gate := current_scene.find_child("MewNightTrigger", true, false) as Area3D
	if not is_instance_valid(gate):
		printerr("Night prologue gate missing")
		quit(1)
		return
	var player: Node3D = game.get_player()
	player.global_position = gate.global_position + Vector3(3.5, 0.05, 0)
	root.get_node("Transitions").reset_interp(player)
	await physics_frame
	await physics_frame
	player.debug_move = Vector2(-1, 0)
	var saw_mew := false
	var used_sprite := false
	var player_fallback := false
	for i in range(60 * 55):
		await process_frame
		var p: Node3D = game.get_player()
		if is_instance_valid(p):
			if story.running:
				p.debug_move = Vector2.ZERO
			var sprite := p.get_node("Sprite3D") as Sprite3D
			var model := sprite.get_node_or_null("AIPROModel") as Node3D
			player_fallback = player_fallback or model == null or not model.visible or sprite.layers != 0
		if current_scene != null and current_scene.scene_file_path.ends_with("overworld.tscn") and story.running and is_instance_valid(p):
			for creature in game.get_player().get_parent().get_children():
				if not creature.has_method("look_species") or creature.look_species() != "Mew":
					continue
				var sprite := creature.sprite as Sprite3D
				var model := sprite.get_node_or_null("AIPROModel") as Node3D
				saw_mew = saw_mew or (model != null and model.visible and sprite.layers == 0)
				used_sprite = used_sprite or (sprite.layers != 0 and sprite.modulate.a > 0.01)
		if game.flags.get("night_prologue_done", false) and not story.running:
			break
		if not is_instance_valid(p):
			OS.delay_msec(1)
	var zone: String = game.event_zone(game.get_player())
	print("NIGHT PROLOGUE model=", saw_mew, " sprite=", used_sprite, " player_fallback=", player_fallback, " zone=", zone)
	# Let queued scene loads and dummy audio finish before engine teardown.
	unload_current_scene()
	await process_frame
	await load("res://scripts/async_assets.gd").release_abandoned()
	await preload("compact.gd").settle(self)
	quit(0 if saw_mew and not used_sprite and not player_fallback and zone == "bedroom" else 1)
