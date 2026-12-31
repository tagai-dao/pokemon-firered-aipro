extends "book.gd"
## Native public launch, input, fast travel and native doorway hand-off.
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.unfocusable=true
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_size=Vector2i(1280,720)
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	game=root.get_node("Game")
	var fps:=Engine.max_fps
	var idle:=OS.low_processor_usage_mode
	var flat:=root.disable_3d
	seed(1703)
	load("res://scripts/aipro_preview.gd").open(root,"coast")
	for i in 200:
		book=get_first_node_in_group("travel_book")
		if book:break
		await process_frame
	check(book and book.visible and book._item==1 and root.disable_3d,"opens shop album")
	if not book or not book._item:
		quit(2)
		return
	check(book._clip.playing and book._clip.stream.loop and book._clip.stream.resource_path.ends_with("/workshop_ledger.ogg"),"workshop opening music")
	await snap("catalogue")
	await key(KEY_ESCAPE)
	check(not book._item and book.visible,"close grid")
	await point(Vector2(839,73))
	await key(KEY_RIGHT)
	check(book._item==2,"keyboard")
	await pad(JOY_BUTTON_DPAD_DOWN)
	check(book._item==8,"gamepad")
	await point(Vector2(1143,430),true)
	check(book._item==18,"touch")
	await key(KEY_RIGHT)
	check(book._item==1,"wrap")
	await key(KEY_X)
	await key(KEY_UP)
	await key(KEY_X)
	check(book.index==10 and book._item==1,"catalogue shortcut")
	var tour:=load("res://scripts/coast/itinerary.gd")
	var trn:=root.get_node("Transitions")
	var stamps:=load("res://scripts/coast/curio_station.gd")
	var n:=0
	var choices:=[1,10,18]
	if args.has("quick"):choices=[1]
	elif args.has("all"):choices=range(1,19)
	elif args.has("east"):choices=range(9,19)
	for unit in choices:
		if not book.visible:
			await key(KEY_M)
			check(book.visible and root.disable_3d,"reopen")
		var q:=int(unit)-1
		await point(Vector2(550+118*(q%6),171+130*floori(q/6.)))
		check(book._item==unit,"selected "+str(unit))
		await key(KEY_S)
		if not await wait_for_field("shop %02d"%unit):break
		check(not book.visible and root.disable_3d==flat and idle==OS.low_processor_usage_mode and Engine.max_fps==fps,"pacing restored")
		var city:Node3D=get_first_node_in_group("zone_streamer").loaded.get("celadon_city")
		if not city:
			check(false,"city not loaded")
			break
		var origin:Node3D=city.get_node("Doors/"+tour.shop_marker(unit))
		var p:Node3D=game.get_player()
		var d:Vector3=p.global_position-origin.global_position
		print("SHOP_TARGET ",unit," ",d)
		check(absf(d.x)<.11 and absf(d.z-1.882)<.11,"storefront")
		if n==0 or unit in [8,9,10,14,15,18] or args.has("each"):await snap("door_%02d"%unit)
		var walls:Dictionary={}
		Input.action_press("move_up")
		for i in 125:
			if trn.busy():break
			if is_instance_valid(p):
				for k in p.get_slide_collision_count():
					var c:KinematicCollision3D=p.get_slide_collision(k)
					if c.get_normal().y>.88:continue
					var node:Node=c.get_collider()
					walls[str(node.get_path())]=[c.get_position(),c.get_normal()]
			await physics_frame
		Input.action_release("move_up")
		for i in 1200:
			if not trn.busy():break
			await process_frame
		await create_timer(.814).timeout
		var room:=get_first_node_in_group("coast_room")
		check(room and room.get("unit")==unit and game.get_player().controls_enabled,"walk in "+str(unit))
		if not room:
			print("WALK_BLOCKED ",unit," ",game.get_player().global_position," ",current_scene.name," ",walls)
			await snap("halt_%02d"%unit)
			continue
		n+=1
		var music:=root.get_node("Audio")
		check(music.area_slot=="music/workshop_ledger" and music.stream(music.area_slot).loop,"room music "+str(unit))
		if n==1:
			await snap("in_shop")
			var stand:Node3D=room.get_node("Workshop")
			p=game.get_player()
			p.global_position=stand.global_position+Vector3(1.556,0,.0)
			p.face_toward(stand.global_position)
			trn.reset_interp(p)
			game.get_camera_rig().snap()
			await create_timer(.76).timeout
			await snap("at_table")
			check(p._focus_npc==stand,"focus with follower")
			print("FIELD_INPUT ",p._focus_npc," vs ",stand," ready=",not game.is_busy())
			# The walking controller polls the engine input state on a physics
			# tick. Inject the key into Input, not just the UI viewport.
			for held in [true,false]:
				var press:=InputEventKey.new()
				press.keycode=KEY_S
				press.physical_keycode=KEY_S
				press.pressed=held
				Input.parse_input_event(press)
				await process_frame
			await create_timer(.364).timeout
			var desk:=get_first_node_in_group("coast_workbench")
			check(desk!=null,"inspect with follower")
			if desk:
				desk._turn(-desk.angle)
				await key(KEY_S)
				await create_timer(.361).timeout
				await key(KEY_S)
				await create_timer(.44).timeout
				check(stamps.progress()==1,"collected")
		check(stamps.progress()==1,"stamp retained after travel")
	if not errors:
		await key(KEY_M)
		check(book.visible and root.disable_3d,"open in shop")
		await snap("passport")
		await key(KEY_M)
		check(not book.visible and root.disable_3d==flat and game.get_player().controls_enabled,"back in shop")
	print("COAST_DIRECTORY_DONE visits=",n," failures=",errors)
	# Let preview audio and async resource requests finish before forwarding
	# the result to the headless fixture runner.
	await preload("compact.gd").settle(self)
	quit(errors)
