extends SceneTree
## Exercise a one-frame Web export before running a suite in the headless browser.
func _initialize()->void:
	call_deferred("_check")

func _check()->void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_size=Vector2i(320,180)
	var bg:=ColorRect.new()
	bg.color=Color("315963")
	bg.size=Vector2(320,180)
	root.add_child(bg)
	await process_frame
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	var err:=img.save_webp("user://proof/check.webp")
	print("OFFSCREEN_FRAME ",img.get_size()," ",err," ",img.get_pixel(30,25))
	quit(err)
