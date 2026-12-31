extends "live_world.gd"
## Probe the same app launchers and mount objects used in the main story.
## All checkpoints are in memory and autosave is disabled for this process.
var visitor:Node3D

func key(k:Key)->void:
	for down in [true,false]:
		var e:=InputEventKey.new()
		e.keycode=k
		e.physical_keycode=k
		e.pressed=down
		Input.parse_input_event(e)
		await process_frame
	await process_frame

func point(panel:Control,p:Vector2)->void:
	for down in [true,false]:
		var e:=InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_LEFT
		e.position=panel.get_global_transform_with_canvas()*p
		e.pressed=down
		root.push_input(e,true)
		await process_frame
	await process_frame

func shot(label:String,wait:=.74)->void:
	if wait>0.:await create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_webp(out.path_join(label+".webp"),true,.965)==OK,label)
	print("STORY ",label," paused=",paused," menu=",game.menu_open)

func _run()->void:
	_boot()
	if args.has("wrist") or args.has("harbour"):
		var spec:Dictionary=game.CHECKPOINTS.route19_surf.duplicate(true)
		spec.party=[["Lapras",54],["Squirtle",36],["Eevee",31]]
		game._apply_checkpoint(spec)
		if game.item_count("town_map")<1:game.add_item("town_map",1)
		await motion.go_to(WORLD,"vm_north",true,.148)
		visitor=game.get_player()
		_time(20)
		await _arrival("vermilion_city")
		if args.has("harbour"):await _lighthouse()
		if args.has("wrist"):await _apps()
	if args.has("rides"):await _saddles()
	await _end()

func prove(place:String,scope:Node,keys:=PackedStringArray())->void:
	audit.scan(place,scope,true,keys)
	audit.scan(place,scope,false,keys)

func _lighthouse()->void:
	visitor.global_position=Vector3(458.5,.06,-67.3)
	visitor.row=0
	motion.reset_interp(visitor)
	var rig:=game.get_camera_rig() as Node3D
	rig._user_yaw=180.
	rig._user_pitch=-20.
	rig.snap()
	await shot("harbour",2.67)
	var station:=get_first_node_in_group("coast_station")
	if not check(is_instance_valid(station),"console missing"):return
	Input.action_press("move_up")
	for n in 273:
		if visitor._focus_npc==station:break
		await physics_frame
	Input.action_release("move_up")
	await shot("pier",.54)
	if not check(visitor._focus_npc==station,"pilot approach"):return
	await key(KEY_S)
	await shot("tide",2.85)
	var pilot:=get_first_node_in_group("coast_guiding")
	if not check(is_instance_valid(pilot),"pilot"):return
	prove("vermilion_pilot",current_scene,PackedStringArray(["pilot_junk","pilot_packet","pilot_tug","signal_tower","oriole"]))
	prove("vermilion_pilot",pilot)
	await key(KEY_ESCAPE)
	await create_timer(1.3).timeout
	check(not game.menu_open and visitor.controls_enabled,"leave pier")
	if args.has("returns"):await _pixels("leave_pier")

func _dial()->Node:
	var watch:=get_first_node_in_group("raised_watch")
	if not watch:
		await key(KEY_I)
		await create_timer(1.22).timeout
		watch=get_first_node_in_group("raised_watch")
	check(is_instance_valid(watch),"watch unavailable")
	return watch

func _apps()->void:
	await create_timer(2.5).timeout
	var watch:=await _dial()
	if not watch:return
	await shot("watch")
	prove("wrist",watch)
	await key(KEY_C)
	await shot("garden",1.67)
	var court:=get_first_node_in_group("coast_garden")
	if not check(is_instance_valid(court),"garden"):return
	prove("garden",court)
	await key(KEY_ESCAPE)
	await create_timer(1.26).timeout
	if args.has("returns"):await _inspect_return("exit_garden")
	watch=await _dial()
	if not watch:return
	await point(watch,watch._tile(4))
	await shot("map",.98)
	await key(KEY_G)
	await shot("relief",1.18)
	var atlas:=get_first_node_in_group("coast_atlas")
	if not check(is_instance_valid(atlas),"map relief"):return
	prove("town_map",atlas)
	await key(KEY_A)
	await create_timer(.55).timeout
	await key(KEY_A)
	await create_timer(1.3).timeout
	if args.has("returns"):await _inspect_return("exit_atlas")
	watch=await _dial()
	if not watch:return
	await key(KEY_R)
	await shot("regatta",.96)
	var race:=get_first_node_in_group("coast_race")
	if not check(is_instance_valid(race),"race"):return
	prove("regatta_select",race)
	await key(KEY_ENTER)
	await shot("race",3.92)
	prove("regatta",race)
	race.close()
	await create_timer(1.3).timeout
	if has_group("raised_watch"):await key(KEY_I)
	await create_timer(.86).timeout
	check(not paused and not game.menu_open and visitor.controls_enabled,"returned to port")
	if args.has("returns"):await _pixels("exit_port")

func _saddles()->void:
	for species:String in ["Lapras","Arcanine","Dragonite"]:
		var sea:=species=="Lapras"
		var spawn:="r19_start" if sea else ("r3_fork" if species=="Arcanine" else "r21_isle")
		var spec:Dictionary=game.CHECKPOINTS.route19_surf.duplicate(true)
		spec.party=[[species,54],["Squirtle",36]]
		spec.flags.append("volcano_badge")
		game._apply_checkpoint(spec)
		await motion.go_to(WORLD,spawn,true,.091,true)
		_time()
		await create_timer(1.24).timeout
		await _arrival(spawn)
		visitor=game.get_player()
		var rig:Node3D=game.get_camera_rig()
		rig._user_yaw=163. if sea else -37.
		rig._user_pitch=-4.
		rig.snap()
		if not check(visitor.mount_up(0) and visitor.mount.uses_model(),species+" mount"):continue
		if sea or species=="Arcanine":
			visitor.debug_move=Vector2.DOWN if sea else Vector2.RIGHT
			for j in 132:
				await create_timer(.05).timeout
				if (sea and visitor.global_position.z>170.) or (not sea and j>14):break
			if sea:check(visitor.mount.water_contact(),"sea")
		else:
			await create_timer(1.35).timeout
			check(visitor.mount.air,"sky")
		visitor.debug_move=Vector2.ZERO
		await shot(species,.7)
		prove(species,visitor.mount)
		if args.has("returns"):await _pixels(species)
		if args.has("mounts"):check(audit.made.has({"Lapras":"saddle_sea","Arcanine":"saddle_land","Dragonite":"saddle_sky"}[species]),species+" visible saddle")

func _inspect_return(label:String)->void:
	if has_group("raised_watch"):
		await key(KEY_I)
		await create_timer(.94).timeout
	await _pixels(label)

func _pixels(label:String)->void:
	await RenderingServer.frame_post_draw
	var scene:=current_scene
	var lens:=root.get_camera_3d()
	var hero:Node3D=game.get_player()
	if not check(lens!=null and is_instance_valid(hero),"actor and lens "+label):return
	var parts:=[]
	for obj:MeshInstance3D in hero._model_visual._motion.find_children("*","MeshInstance3D",true,false):
		if obj.is_visible_in_tree() and obj.layers&lens.cull_mask:parts.append([obj])
	var found:Dictionary=audit._step(root,parts)
	found.normal.save_webp(out.path_join(label+"-map.webp"),true,.934)
	print("RETURN ",label," zone=",game.event_zone(hero)," 3d=",not root.disable_3d," map=",scene.visible," actor=",hero.global_position," eye=",lens.global_position," front=",lens.get_path()," pieces=",parts.size()," pixels=",found.count," bounds=",found.bounds," busy=",game.is_busy()," paused=",paused," drawn=",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME))
	if check(found.count>54,label+" actor renders"):return
	var ui:=[]
	for node:CanvasLayer in root.find_children("*","CanvasLayer",true,false):
		if node.get_viewport()!=root or not node.visible:continue
		ui.append(node)
		node.hide()
		print("FLAT ",node.get_path())
	var retry:Dictionary=audit._step(root,parts)
	print("BARE ",label," ",retry.count)
	retry.normal.save_webp(out.path_join(label+"-bare.webp"),true,.934)
	for item:CanvasLayer in ui:item.show()
