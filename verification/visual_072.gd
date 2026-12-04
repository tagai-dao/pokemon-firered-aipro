extends SceneTree
## Render the newly reachable areas with the normal renderer; no save writes.
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for i in 3:
		await process_frame
	var game := root.get_node("Game")
	var debug := root.get_node("Debug")
	debug.fps_on = false
	debug.no_encounters = true
	debug.no_trainers = true
	debug.auto_dialog = true
	var output := "/tmp/aipro-visual072"
	DirAccess.make_dir_recursive_absolute(output)
	for checkpoint in ["league", "victory_road", "power_plant"]:
		await game.start_checkpoint(checkpoint)
		load("res://scripts/state/save_game.gd").enabled = false
		for i in 24:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output.path_join(checkpoint + ".png"))
		print("VISUAL ", checkpoint)
	quit()

var _timer := 0.0
func _process(delta: float) -> bool:
	_timer += delta
	if _timer >= 15.0:
		_timer = 0.0
		var trn := root.get_node("Transitions")
		print("VISUAL loading: scene=", current_scene.scene_file_path if current_scene else "none", "; transition=", trn._transitioning)
	return false
