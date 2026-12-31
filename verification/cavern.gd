extends "blocks.gd"
## Cross each hand-built rock arch via the unmodified door area.
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	if args.has("compact"):
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
		root.content_scale_size=Vector2i(1280,720)
		root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	TranslationServer.set_locale("zh_CN")
	seed(1703)
	root.get_node("Debug").no_trainers=true
	root.get_node("Debug").no_encounters=true
	root.get_node("Debug").fps_on=false
	var save:=load("res://scripts/state/save_game.gd")
	save.enabled=false
	game=root.get_node("Game")
	trn=root.get_node("Transitions")
	game._apply_checkpoint(game.CHECKPOINTS.pallet)
	var tour:=load("res://scripts/coast/itinerary.gd")
	for row in [["cn_volcano","cinnabar_island","volcano"],["r10_plaza","route_10","rock_tunnel_north"],["r10_exit","route_10","rock_tunnel_south"]]:
		if not (args.has("all") or args.has(row[2])):continue
		await trn.go_to(tour.WORLD,row[0],true,.14)
		tour.set_hour(0)
		await create_timer(2.81).timeout
		var person:Node3D=game.get_player()
		var here:=person.global_position
		var cam:Node=game.get_camera_rig()
		person.row=3
		check(get_nodes_in_group("cliff_portal").size()>0,"glTF surround "+row[2])
		for style in (["main","side","edge"] if row[2]=="volcano" else ["main"]):
			person.global_position=here+Vector3(1.34 if style=="side" else 0.,.024,1.23)
			trn.reset_interp(person)
			cam._user_yaw=27. if style=="side" else (-47. if style=="edge" else .0)
			cam._user_pitch=-5.
			cam.snap()
			await create_timer(.636).timeout
			await shot(row[2]+"_"+style)
		if not args.has("pictures"):
			await door_entry(row[1],row[2])
			check(not save.enabled,"no persistent save")
			if not current_scene.scene_file_path.ends_with("overworld.tscn"):break
	for kind in ["AudioStreamPlayer","AudioStreamPlayer2D","AudioStreamPlayer3D"]:
		for node in root.find_children("*",kind,true,false):node.stop()
	await create_timer(.48,true,false,true).timeout
	print("COAST_CAVERN_DONE failures=",errors)
	await preload("compact.gd").settle(self)
	quit(int(errors>0))
