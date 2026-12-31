extends SceneTree
## Generate each destination photograph in the running game, at the exact spawn
## used by the travel book. Writes only to the output directory supplied.
var errors := 0
func _initialize() -> void:
	preload("compact.gd").configure(root)
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("compact"):
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
		root.content_scale_size=Vector2i(1280,720)
		root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	var out := args[0]
	DirAccess.make_dir_recursive_absolute(out)
	TranslationServer.set_locale("zh_CN")
	var debug := root.get_node("Debug")
	debug.no_trainers = true
	debug.no_encounters = true
	debug.recording = true
	debug.fps_on = false
	load("res://scripts/state/save_game.gd").enabled = false
	var tour := load("res://scripts/coast/itinerary.gd")
	var game := root.get_node("Game")
	var motion := root.get_node("Transitions")
	seed(1703)
	tour.select_avatar(3)
	game._apply_checkpoint(game.CHECKPOINTS.pallet)
	var keep := load(tour.WORLD)
	var last := ""
	for i in tour.STOPS.size():
		var stop: Array = tour.STOPS[i]
		var id: String = stop[0]
		if id=="race" or (not args.has("all") and not args.has(id)): continue
		var hour := 2 if id=="port" else (1 if id in ["lotus","lane","garden"] else 0)
		if id+"_day" in args:hour=0
		if last!=stop[4]:
			await motion.go_to(tour.WORLD,stop[4],true,.145)
		last=stop[4]
		await tour.stage(i,hour)
		var person: Node3D = game.get_player()
		var loc := person.global_position
		var rig: Node3D = game.get_camera_rig()
		await create_timer(2.58).timeout
		game.get_hud().set_overworld_hud_visible(false)
		game.get_hud().hide()
		for card in get_nodes_in_group("place_name_card"):
			card.elapsed = -1.
			card.pending_id = ""
			card.hide()
		await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		if img.save_png(out.path_join(id+".png"))!=OK:errors+=1
		if img.save_webp(out.path_join(id+".webp"),true,.94)!=OK:errors+=1
		print("POSTCARD ",id," ",game.event_zone(person)," ",loc," -> ",person.global_position," row ",person.row," orbit ",rig._user_yaw," ",rig._user_pitch," calls ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		if not is_instance_valid(game.companions.get(0)):errors+=1
		if String(game.event_zone(person)).is_empty() or absf(person.global_position.y-loc.y)>1.25:
			push_error("Missing ground/zone at "+id)
			errors+=1
		if args.has("cost"):
			var profiler:=preload("zone_cost.gd").new()
			await profiler.run(self,id)
		if args.has("turn"):
			for a in [45.,-57.,131.,-132.]:
				rig._user_yaw=wrapf(float(stop[6])+a,-180.,180.)
				rig._user_pitch=-5.
				rig._user_zoom=1.67
				rig.snap()
				await create_timer(.526).timeout
				await RenderingServer.frame_post_draw
				var screen:=root.get_texture().get_image()
				if screen.save_jpg(out.path_join(id+"_%d.jpg"%int(a)),.95)!=OK:errors+=1
		if args.has("close") and id in ["cycle","island","lane","safari"]:
			person.global_position=loc+Vector3(0.,.02,(-1.91 if id=="cycle" else -1.71) if id!="lane" else -.54)
			motion.reset_interp(person)
			rig.snap()
			await create_timer(.94).timeout
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(out.path_join(id+"_door.png"))!=OK:errors+=1
		game.get_hud().show()
		game.get_hud().set_overworld_hud_visible(true)
	for kind in ["AudioStreamPlayer","AudioStreamPlayer2D","AudioStreamPlayer3D"]:
		for item in root.find_children("*",kind,true,false):item.stop()
	var audio := root.get_node("Audio")
	audio.stop_music(.09)
	audio.set_ambience("",.09)
	await create_timer(.65).timeout
	var stream := get_first_node_in_group("zone_streamer")
	var builder := load("res://scripts/world/world_builder.gd")
	print("PREFETCH remaining=",builder._prefetch.keys()," running=",stream._loading.keys()," recycle=",stream._doomed.size())
	if args.has("drain"):
		await motion._unload_current()
		await create_timer(.32).timeout
	keep=null
	print("COAST_POSTCARD_DONE failures=",errors)
	await preload("compact.gd").settle(self)
	quit(errors)
