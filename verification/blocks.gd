extends SceneTree
## Cross actual city door areas on foot. The two sides of the reserve gate
## are tested from their own sides. No permanent flags and no application save.
var game: Node
var trn: Node
var out: String
var errors := 0

func _initialize() -> void:
	preload("compact.gd").configure(root)
	call_deferred("_run")

func check(ok:bool,label:String)->void:
	if not ok:errors+=1
	print("CROSS ", "OK " if ok else "FAIL ", label)

func move(action:String,seconds:float)->void:
	Input.action_press(action)
	var now:=Engine.get_physics_frames()
	while not trn.busy() and Engine.get_physics_frames()-now < Engine.physics_ticks_per_second*seconds:
		await physics_frame
	Input.action_release(action)
	for i in 2600:
		if not trn.busy():break
		await process_frame
	await create_timer(.93).timeout

func shot(label:String)->void:
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(out.path_join(label+".png"))==OK,label)
	print("CROSS_STAGE ",label," ",game.get_player().global_position," ",current_scene.name)

func door_entry(zone:String,lot:String,back:=false,axis:=Vector3.BACK)->void:
	var nameplate := lot+("_back" if back else "")
	var level:Node=get_first_node_in_group("zone_streamer").loaded[zone]
	var area := level.get_node_or_null("Doors/Door_"+nameplate) as Area3D
	check(is_instance_valid(area) and area.can_open(),nameplate+" linked and unlocked")
	if not area:return
	var origin := area.global_position
	var target := String(area.target_scene)
	var spawn_target:=String(area.target_spawn)
	var p:Node3D=game.get_player()
	var rig := game.get_camera_rig() as Node3D
	p.global_position=origin+axis*1.275+Vector3.UP*.066
	p.row=0 if back else 3
	trn.reset_interp(p)
	rig._user_yaw = 180. if back else 0.
	rig._user_pitch = -4.
	rig.snap()
	await create_timer(1.39).timeout
	for f in get_nodes_in_group("coast_entrances"):
		if f._address==lot and f._town==zone:
			check((f._rear_time>.9 and f._time<.1) if back else (f._time>.9 and f._rear_time<.1),nameplate+" only correct side open")
	await shot(nameplate+"_entrance")
	await move("move_up",2.65)
	var crossed:bool = current_scene.scene_file_path==target
	check(crossed,nameplate+" inside "+spawn_target)
	if not crossed:return
	p=game.get_player()
	check(p.controls_enabled,nameplate+" indoor movement")
	await shot(nameplate+"_inside")
	if back:
		# The park-side exit can require a ticket. Use the normal south
		# exit inside the hall instead of bypassing its flag.
		check(not current_scene.find_child("NorthDoor",true,false).can_open(),"park rules remain in force")
		var exit:=current_scene.find_child("ExitDoor",true,false) as Node3D
		p.global_position=exit.global_position+Vector3(0.,.05,-1.76)
		trn.reset_interp(p)
		game.get_camera_rig().snap()
		await create_timer(.56).timeout
	await move("move_down",3.64)
	check(current_scene.scene_file_path=="res://scenes/world/overworld.tscn" and game.get_player().controls_enabled,nameplate+" outdoor control restored")
	await shot(nameplate+"_returned")

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	TranslationServer.set_locale("zh_CN")
	seed(1703)
	root.get_node("Debug").no_encounters=true
	root.get_node("Debug").no_trainers=true
	root.get_node("Debug").fps_on=false
	var save:=load("res://scripts/state/save_game.gd")
	save.enabled=false
	game=root.get_node("Game")
	trn=root.get_node("Transitions")
	var keep:=load("res://scenes/world/overworld.tscn")
	var cast:=load("res://scenes/door.tscn")
	for trip in [["front","fuchsia","fuchsia_city","fc_safari_gate"],
		["back","fuchsia","fuchsia_city","fc_safari_gate"],
		["shop","celadon_city","celadon_city","shop_1_toys"],
		["tea","celadon_city","celadon_city","shop_10_teas"],
		["tower","lavender","lavender_town","poke_tower"]]:
		if not args.has(trip[0]) and not args.has("all"):continue
		await game.start_checkpoint(trip[1])
		root.get_node("Clock").set_time(0,12,0)
		current_scene.get_node("TimeOfDay").apply_period("midday",0.)
		await create_timer(1.62).timeout
		var back:bool=trip[0]=="back"
		await door_entry(trip[2],trip[3],back,Vector3.FORWARD if back else Vector3.BACK)
		check(not save.enabled,trip[0]+" no persistent save")
	for kind in ["AudioStreamPlayer","AudioStreamPlayer3D"]:
		for node in root.find_children("*",kind,true,false):node.stop()
	root.get_node("Audio").stop_music(.1)
	root.get_node("Audio").set_ambience("",.1)
	await create_timer(.8).timeout
	keep=null
	cast=null
	print("COAST_BLOCKS_DONE failures=",errors)
	await preload("compact.gd").settle(self)
	quit(errors)
