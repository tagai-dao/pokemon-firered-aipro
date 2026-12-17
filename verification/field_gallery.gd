extends SceneTree
## godot --path project --resolution 1024x576 --fixed-fps 30 --script ../verification/field_gallery.gd -- /absolute/output [page] [--stride]
## Samples one full walk cycle from a common starting phase for comparison.
func _initialize():
	call_deferred("run")
func run():
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not DirAccess.dir_exists_absolute(args[0]) or DisplayServer.get_name() == "headless":
		printerr("Requires a renderer and an existing absolute output directory")
		quit(1)
		return
	# --stride captures frames 21..42 across the transition at frame 25.
	var stride := args.has("--stride")
	args.erase("--stride")
	var cols := 3 if stride else 4
	var pages := range(17 if stride else 10)
	if args.size() > 1:
		if not args[1].is_valid_int() or args[1].to_int() not in pages:
			quit(1)
			return
		pages = [args[1].to_int()]
	root.get_node("Debug").fps_on = false
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 6.5
	cam.position = Vector3(0,0,12)
	var light := DirectionalLight3D.new()
	root.add_child(light)
	light.rotation_degrees = Vector3(-36,-30,0)
	var list = []
	var model_visual = load("res://scripts/aipro_model_visual.gd")
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://data/species.json"))
	var ids := {}
	for name in data:
		if data[name] is Dictionary and int(data[name].get("dex_no",0)) in range(1,152):
			ids[int(data[name].dex_no)] = name
	for page in pages:
		list.clear()
		for i in range(cols*cols):
			var dex = page*cols*cols+i+1
			if dex>151: break
			var sprite = Sprite3D.new()
			root.add_child(sprite)
			sprite.position = Vector3((i%3-1)*3.8,1.1-floor(i/3.0)*2.05,0) if stride else Vector3((i%4-1.5)*2.85,1.68-floor(i/4.0)*1.59,0)
			var m = model_visual.attach(sprite,ids[dex],(1.10 if dex in [16,17,18,19,22,26,138] else 1.77) if stride else 1.26)
			if not is_instance_valid(m):
				printerr("Missing model ", dex)
				quit(1)
				return
			m.set_enabled(true)
			m._motion._phase = 0.0
			m._motion._idle_time = 0.0
			list.append(m)
		for i in range(56 if stride else 32):
			for m in list:
				m.pose(Vector3(0.92 if stride else 0.48,0,1), &"Run" if stride and i >= 25 else &"Walk",1.0/30 if stride else 0.033,-1.0)
			await process_frame
			if (stride and i >= 21 and i <= 42) or (not stride and i in [8,12,16,20,24,28]):
				RenderingServer.force_draw()
				var path := args[0].path_join("walk%02d-%02d.jpg" % [page,i])
				if root.get_texture().get_image().save_jpg(path,0.93) != OK:
					printerr("Unable to save ", path)
					quit(1)
					return
		for m in list:m.get_parent().queue_free()
		await process_frame
		print("GALLERY ",page," ",list.size())
	quit()
