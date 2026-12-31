extends SceneTree
## Capture actual outdoor approaches for the world atlas. Output is reviewed
## before any card is added to the game. This tool never touches a save.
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
	var days:=["r2_square","r3_fork","r4_camp","r5_daycare","r6_pond","r7_grass","r8_mid","r9_meadow",
			"r10_power_plant","r11_gate","r12_deck","r13_plank","r14_bend","r15_terrace","r16_east","r17_causeway",
			"r18_road","r19_start","r20_roger","r21_isle","r22_lake","r23_river_north","r24_south","r25_rest"]
	var spots:={"indigo_plateau":"ip_arch","victory_road":"r23_vr_mouth","viridian_forest":"vf_mid","mt_moon":"r4_east",
		"sea_cottage":"r25_cottage","rock_tunnel":"r10_plaza","safari_zone":"sz_rest_center_door","seafoam_islands":"r20_entrance"}
	for j in days.size():spots["rt_"+str(j+2)]=days[j]
	var profile:="res://../art/coast/atlas_views.json" if args.has("selected") else out.path_join("selection.json")
	var final_cards:=FileAccess.file_exists(profile)
	var picks:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(profile)) if final_cards else {}
	for id:String in spots:
		if not args.has("all") and not args.has(id):continue
		var anchor:String=spots[id]
		for opt in args:
			if opt.begins_with(id+"="):anchor=opt.split("=")[1]
		var hour:=int(id in ["rt_6","rt_12","rt_14","rt_20","rt_23"])
		print("VISTA_LOADING ",id," @ ",anchor)
		await motion.go_to(tour.WORLD,anchor,true,.073)
		var person:Node3D=game.get_player()
		tour.set_hour(hour)
		await create_timer(.8).timeout
		if not is_instance_valid(person):
			push_error("Missing player "+id)
			errors+=1
			continue
		person.visible=false
		person.controls_enabled=false
		if final_cards and picks[id].size()>=5:
			person.global_position=Vector3(picks[id][3],person.global_position.y+.02,picks[id][4])
			motion.reset_interp(person)
		var loc:=person.global_position
		var rig:Node3D=game.get_camera_rig()
		game.get_hud().set_overworld_hud_visible(false)
		game.get_hud().hide()
		for card in get_nodes_in_group("place_name_card"):
			card.elapsed=-1.
			card.pending_id=""
			card.hide()
		for f in game.companions.values():
			if is_instance_valid(f):f.hide()
		var views:=[0,-73,79,178] if not final_cards else [picks[id][0]]
		var idx:=0
		for turn in views:
			rig._user_yaw=float(turn)
			rig._user_pitch=-2.5 if not final_cards else float(picks[id][1])
			rig._user_zoom=1.94 if not final_cards else float(picks[id][2])
			rig.snap()
			await create_timer(.35).timeout
			await RenderingServer.frame_post_draw
			if args.has("probes"):
				var pivot:=loc+Vector3.UP*1.17
				var eye:Vector3=rig.camera.global_position
				var ray:=PhysicsRayQueryParameters3D.create(pivot,eye,5,[person.get_rid()])
				var hit:=person.get_world_3d().direct_space_state.intersect_ray(ray)
				print("VISTA_PROBE ",id," ",turn," ",String(hit.collider.get_path())+" dist "+str(pivot.distance_to(hit.position)) if hit else "open"," head ",eye)
			var img:=root.get_texture().get_image()
			var key:=id if final_cards else "%s_%d"%[id,idx]
			img.resize(672,378,Image.INTERPOLATE_LANCZOS)
			if img.save_webp(out.path_join(key+".webp"),true,.935)!=OK:errors+=1
			idx+=1
		print("VISTA_OK ",id," zone=",game.event_zone(person)," ",loc," frames=",idx)
		game.get_hud().show()
		game.get_hud().set_overworld_hud_visible(true)
		person.visible=true
		person.controls_enabled=true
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
	print("COAST_VISTAS_DONE failures=",errors)
	quit(errors)
