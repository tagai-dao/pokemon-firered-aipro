extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	# Hold scene dependencies before threaded transitions on headless Godot.
	var _scene_overworld = load("res://scenes/world/overworld.tscn")
	var _scene_door = load("res://scenes/door.tscn")
	var _scene_pallet_town_interiors = load("res://scenes/interiors/pallet_town_interiors.tscn")
	var game = root.get_node("Game")
	root.get_node("Debug").fps_on = false
	await game.start_checkpoint("pallet")
	root.get_node("Clock").set_time(0, 12, 0)
	var door := current_scene.find_child("Door_lab", true, false) as Area3D
	if not is_instance_valid(door):
		printerr("LAB CHECK FAILED: door missing")
		quit(1)
		return
	var player: Node3D = game.get_player()
	player.global_position = door.global_position + Vector3(0, 0.05, 1.4)
	await create_timer(0.3).timeout
	player.debug_move = Vector2(0, -1)
	# Threaded scene loads use wall time even when --fixed-fps accelerates simulation.
	var entry_deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < entry_deadline:
		if current_scene != null and current_scene.scene_file_path.ends_with("pallet_town_interiors.tscn"):
			break
		await process_frame
	if current_scene == null or not current_scene.scene_file_path.ends_with("pallet_town_interiors.tscn"):
		printerr("LAB CHECK FAILED: walking into original door did not enter")
		quit(1)
		return
	var travel = root.get_node("Transitions")
	while travel.busy():
		await process_frame
	player = game.get_player()
	var exit_door := current_scene.find_child("ExitDoor", true, false) as Area3D
	if exit_door == null:
		printerr("LAB CHECK FAILED: exit door missing")
		quit(1)
		return
	player.global_position = exit_door.global_position + Vector3(0, 0.05, -1.4)
	player.debug_move = Vector2(0, 1)
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		if current_scene != null and current_scene.scene_file_path.ends_with("overworld.tscn") and not travel.busy():
			game.get_player().debug_move = Vector2.ZERO
			# Release outstanding zone requests before the headless renderer shuts down.
			unload_current_scene()
			await process_frame
			await load("res://scripts/async_assets.gd").release_abandoned()
			await preload("audio_shutdown.gd").drain(self)
			print("LAB CHECK: walked in and returned to Pallet Town")
			quit()
			return
		await process_frame
	printerr("LAB CHECK FAILED: walking out did not return control")
	quit(1)
