extends RefCounted
## A small inactive window with a deterministic 1280×720 render target.
## Enable only for tests. Application windows and player settings are untouched.
static func configure(window:Window) -> void:
	if not "compact" in OS.get_cmdline_user_args():return
	offscreen(Engine.get_main_loop() as SceneTree)
	window.unfocusable = true
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	window.content_scale_size = Vector2i(1280,720)
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP

static func offscreen(tree:SceneTree) -> void:
	if DisplayServer.get_name()=="headless":return
	RenderingServer.render_loop_enabled=false
	tree.process_frame.connect(func():
		# Read back the resolved viewport instead of presenting the display.
		RenderingServer.force_draw.call_deferred(false))

# The dummy audio thread advances in wall time, independent of fixed-fps.
# Let the final playback references retire before measuring leak-free exit.
static func settle(tree:SceneTree)->void:
	var book:=tree.get_first_node_in_group("travel_book")
	if book and book.has_method("finish_preview"):
		await book.finish_preview()
		return
	tree.paused=true
	for kind in ["AudioStreamPlayer","AudioStreamPlayer2D","AudioStreamPlayer3D"]:
		for instance in tree.root.find_children("*",kind,true,false):instance.stop()
	var until:=Time.get_ticks_msec()+246
	while Time.get_ticks_msec()<until:
		OS.delay_msec(6)
		await tree.process_frame

# Desktop exposes a local path. Web reports a suggested download name.
# The headless browser independently verifies the emitted PNG and its size.
static func exported(tree:SceneTree,path:String,folder:String,label:String)->bool:
	if path.is_empty():return false
	if not OS.has_feature("web"):
		return path.begins_with(folder) and FileAccess.file_exists(path)
	if path.get_file()!=path or not path.ends_with(".png"):return false
	var expected:=Vector2i(tree.root.get_texture().get_size())
	print("WEB_SHUTTER ",path," ",expected.x," ",expected.y," ",label)
	return true
