extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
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
	for i in range(45):
		if current_scene.scene_file_path.ends_with("pallet_town_interiors.tscn"):
			break
		await create_timer(0.1).timeout
	if not current_scene.scene_file_path.ends_with("pallet_town_interiors.tscn"):
		printerr("LAB CHECK FAILED: walking into original door did not enter")
		quit(1)
		return
	await create_timer(1.2).timeout
	print("LAB CHECK scene=",current_scene.scene_file_path, " player=",game.get_player().global_position)
	quit()
