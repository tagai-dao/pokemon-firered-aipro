extends SceneTree
## Launch from the real Finder bundle and its shell scripts with the production
## boot scene, then send exactly the close request used by the macOS window.
func _initialize()->void:call_deferred("_check_app")

func _check_app()->void:
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))!=OK:
		quit(2)
		return
	for i in 180:
		await process_frame
		var book:=get_first_node_in_group("travel_book")
		if not is_instance_valid(book) or not book.visible or not book._photo:continue
		await create_timer(1.27,true).timeout
		var photo:String=book._photo.resource_path
		var isolated:bool=not load("res://scripts/state/save_game.gd").enabled
		var good:=isolated and photo.ends_with("/home.webp") and "--no-analytics" in OS.get_cmdline_user_args()
		print("COAST_DOCK ",photo," save disabled=",isolated," music=",book._clip.playing," passed=",good)
		if not good:push_error("Unexpected preview state")
		root.get_node("Analytics").notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		return
	push_error("Travel book not found")
	quit(3)
