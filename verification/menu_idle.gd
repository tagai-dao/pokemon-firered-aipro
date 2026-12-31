extends SceneTree
## Compare tab redraws on a real clock. This is not a --fixed-fps test.
var frames:=0
var painted:=0
func _initialize() -> void:
	call_deferred("_start")

func _start()->void:
	root.unfocusable=true
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	for i in range(420):
		await process_frame
		var b:=get_first_node_in_group("travel_book")
		if not b or not b.visible or not b._photo:continue
		await create_timer(1.5,true).timeout
		b.draw.connect(func():painted+=1)
		RenderingServer.frame_post_draw.connect(func():frames+=1)
		var t:=Time.get_ticks_msec()
		var elapsed:=0
		while elapsed<4200:
			await process_frame
			elapsed=Time.get_ticks_msec()-t
		print("COAST_MENU_IDLE elapsed=",elapsed," frames=",frames," book=",painted," music=",b._clip.playing,
			" max_fps=",Engine.max_fps," low=",OS.low_processor_usage_mode," 3d=",not root.disable_3d)
		root.get_node("Analytics").notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		return
	quit(2)
