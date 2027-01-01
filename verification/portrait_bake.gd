extends SceneTree
## Offline WebGL render pass. Reuses the game's posed rigs, lighting, and shiny palettes.
const EDGE := 224

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var preview = load("res://scripts/ui/pokemon_model_preview.gd").new()
	preview.size = Vector2(608,608)
	preview.full_body = true
	root.add_child(preview)
	var dex: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/species.json"))
	var completed := 0
	for key in dex:
		if not dex[key] is Dictionary: continue
		var n := int(dex[key].get("dex_no",0))
		if n < 1 or n > 151: continue
		if not args.has("--all") and not n in [1,4,6,7,25,52,94,129,130,143,149,151]: continue
		for shiny in [false,true]:
			preview.pose_facing = Vector3(-0.15,0,1)
			if key in ["Pikachu","Raichu","Eevee"]: preview.pose_facing.x = 0.045
			if key == "Gyarados": preview.pose_facing = Vector3(1,0,0.4)
			if not preview.show_model(key,shiny):
				push_error("No model " + key)
				quit(1)
				return
			for frame in 180:
				if preview.portrait_ready():break
				await process_frame
			if not preview.portrait_ready():
				push_error("No portrait " + key)
				quit(2)
				return
			var camera: Camera3D = preview._stage.get_camera_3d()
			preview._key_light.rotation_degrees = Vector3(-32,-23,0)
			preview._key_light.light_energy = 1.48
			preview._fill_light.rotation_degrees = Vector3(-10,49,0)
			preview._fill_light.light_energy = 0.68
			preview._rim_light.light_energy = 1.46
			camera.size *= 1.18
			await process_frame
			await RenderingServer.frame_post_draw
			var img: Image = preview._stage.get_texture().get_image()
			var box := img.get_used_rect()
			for extra in 5:
				if box.has_area() and Rect2i(Vector2i.ZERO,img.get_size()).grow(-3).encloses(box):break
				camera.size *= 1.30
				await RenderingServer.frame_post_draw
				img = preview._stage.get_texture().get_image()
				box = img.get_used_rect()
			if not box.has_area() or not Rect2i(Vector2i.ZERO,img.get_size()).grow(-2).encloses(box):
				push_error("Portrait bounds " + key + str(box))
				quit(3)
				return
			var crop := img.get_region(box)
			crop.convert(Image.FORMAT_RGBA8)
			crop.fix_alpha_edges()
			crop.adjust_bcs(1.17,1.08,1.25)
			var ratio := float(EDGE-8)/maxi(box.size.x,box.size.y)
			crop.resize(maxi(1,roundi(box.size.x*ratio)),maxi(1,roundi(box.size.y*ratio)),Image.INTERPOLATE_LANCZOS)
			var out := Image.create_empty(EDGE,EDGE,false,Image.FORMAT_RGBA8)
			out.blit_rect(crop,Rect2i(Vector2i.ZERO,crop.get_size()),(out.get_size()-crop.get_size())/2)
			out.fix_alpha_edges()
			var filename := "%03d%s.webp" % [n,"s" if shiny else ""]
			out.save_webp("user://proof/"+filename,true,0.96)
			completed += 1
			print("BAKE ",filename," ",key," ",box)
			await process_frame
	print("BAKED ",completed)
	quit(0 if completed == (302 if args.has("--all") else 24) else 4)
