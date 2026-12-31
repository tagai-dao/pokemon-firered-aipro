extends "book.gd"
## End-to-end harbor trip. Starts on land and uses the standard interact key.
var shipyard:Node3D
var visitor:Node3D
var beam:Node3D
var dial:Control
var base:Camera3D
var tour
var save
var args:PackedStringArray

func _run()->void:
	args=OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	game=root.get_node("Game")
	tour=load("res://scripts/coast/itinerary.gd")
	save=load("res://scripts/state/save_game.gd")
	save.enabled=false
	TranslationServer.set_locale("zh_CN")
	var debug:=root.get_node("Debug")
	debug.no_encounters=true
	debug.no_trainers=true
	debug.fps_on=false
	seed(1993)
	game._apply_checkpoint(game.CHECKPOINTS.pallet)
	tour.prepare_party()
	await root.get_node("Transitions").go_to(tour.WORLD,"vm_north",true,.178)
	await tour.stage(8,0 if args.has("day") else 2)
	visitor=game.get_player()
	if not game.is_out(0):await game.send_out(0,visitor.global_position+Vector3.LEFT*1.21)
	await create_timer(2.13).timeout
	shipyard=get_first_node_in_group("coast_station")
	beam=get_first_node_in_group("harbour_light")
	check(is_instance_valid(shipyard) and is_instance_valid(beam),"tower and station")
	if not shipyard:
		quit(1)
		return
	base=root.get_camera_3d()
	print("PORT_START ",visitor.global_position," tower=",beam.global_position," stand=",shipyard.global_position)
	await capture("walk")
	Input.action_press("move_up")
	for i in 273:
		if visitor._focus_npc==shipyard:break
		await physics_frame
	Input.action_release("move_up")
	await create_timer(.473).timeout
	print("PORT_REACH ",visitor.global_position," focus=",visitor._focus_npc)
	check(visitor._focus_npc==shipyard,"walk to the signal console")
	var walker:=root.find_child("NPC_VmMole",true,false) as Node3D
	check(is_instance_valid(walker) and walker.global_position.distance_to(visitor.global_position)>1.85,"walkway keeps the console clear")
	await capture("console")
	if visitor._focus_npc!=shipyard:
		await done()
		return
	var mixer:=root.get_node("Audio")
	var prior:String=mixer.current_music
	await board()
	if not dial:
		await done()
		return
	await capture("eye")
	if args.has("arcs"):
		for j in 4:
			await create_timer(.277 if j else .341).timeout
			await capture("arc"+str(j))
		await create_timer(.762).timeout
	else:await create_timer(2.792).timeout
	await capture("full")
	check(mixer.current_music==dial.THEME and mixer.stream(dial.THEME).loop,"circular harbour theme")
	check(not beam._prop.get_meta("cut_away",false),"tower in the shot")
	check(dial._camera.far>414. and dial._water.has_node("Rim_basalt_0"),"complete coast and sky")
	print("PORT_FRAME ",dial._point_on_screen(Vector3(0,13.4,0))," ",dial._point_on_screen(Vector3(0,-.51,14.55)))
	check(game.talking and game.menu_open and not visitor.controls_enabled and beam.guiding,"interact owns input")
	await key(KEY_S)
	check(dial._miss>0. and dial.trips==0,"reject empty water")
	await steer(KEY_LEFT,true)
	await create_timer(.42).timeout
	await steer(KEY_LEFT,false)
	check(dial.position_on_sea.x<-.84,"manual helm")
	await pad(JOY_BUTTON_B)
	await create_timer(.572).timeout
	check(not beam.guiding and not game.menu_open and visitor.controls_enabled and root.get_camera_3d()==base,"release instrument")
	check(not game.flags.has("coast_pilot"),"no award when cancelled")
	check(mixer.current_music==prior,"resume town on cancel")
	await board()
	if not dial:
		await done()
		return
	await create_timer(2.563).timeout
	for i in 3:
		var aim:Vector2=dial._point_on_screen(dial._boats[i].position+Vector3.UP*.91)
		if i==1:aim=dial._name_position(i)
		await press(aim,i==1)
		await create_timer(.997).timeout
		print("PILOT_AIM ",aim," landed=",dial.selected," boat=",dial._boats[i].position)
		check(dial.selected==i,"lock "+str(i))
		var ray:Vector3=beam._pivot.global_position.direction_to(dial._boats[i].global_position)
		var alignment:=ray.dot(-beam._pivot.global_basis.z)
		check(alignment>.9984,"lens bearing")
		await capture("lock"+str(i))
		if i==0:await pad(JOY_BUTTON_A)
		elif i==1:await press(dial.KEY_CENTER,true)
		else:await key(KEY_S)
		await create_timer(1.749).timeout
		check(dial._echo and dial._answer.stream==dial.ANSWERS[i],"ship answers "+str(i))
		await capture("return"+str(i))
		await create_timer(2.175).timeout
		check(dial.trips==i+1,"trip "+str(i))
	await create_timer(2.64).timeout
	await capture("home")
	check(game.flags.get("coast_pilot",false),"safe harbour stamp")
	await key(KEY_S)
	await create_timer(.75).timeout
	await capture("after")
	check(mixer.current_music==prior,"resume town after stamps")
	check(root.get_camera_3d()==base and not game.menu_open and not game.talking and visitor.controls_enabled,"resume field")
	if not errors:
		await key(KEY_P)
		await create_timer(.847).timeout
		var lens:=get_first_node_in_group("field_camera")
		check(is_instance_valid(lens) and 7 in lens.choices,"unlock pilot frame")
		if lens:
			for j in 9:
				if lens.frame==7:break
				await key(KEY_F)
			await key(KEY_H)
			check(lens.frame==7 and lens.clean,"select pilot frame")
			await capture("souvenir")
			# Move a real passer-by in front of the lens during this isolated,
			# paused test, and check both orbit changes and photo mode exit.
			var pose:Transform3D
			if walker:
				pose=walker.global_transform
				walker.global_position=visitor.global_position.lerp(base.global_position,.34)
				lens._frame_scene()
				check(not walker.visible,"mask front obstruction")
				lens._yaw+=PI
				lens._frame_scene()
				check(walker.visible,"reveal background figure")
				lens._yaw-=PI
				lens._frame_scene()
				check(not walker.visible,"mask again")
			await key(KEY_ESCAPE)
			if walker:
				check(walker.visible,"restore passer-by")
				walker.global_transform=pose
			await create_timer(.6).timeout
			check(not paused and visitor.controls_enabled,"leave lens")
	await done()

func steer(code:Key,held:bool)->void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=held
	root.push_input(event,true)
	await process_frame

func press(at:Vector2,touch:bool)->void:
	var event
	if touch:
		event=InputEventScreenTouch.new()
	else:
		event=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT
	event.position=dial.position+dial.frame_ratio*at
	await send(event)

func board()->void:
	var time:=Time.get_ticks_msec()+267
	while Time.get_ticks_msec()<time:await process_frame
	for down in [true,false]:
		var e:=InputEventKey.new()
		e.physical_keycode=KEY_S
		e.keycode=KEY_S
		e.pressed=down
		Input.parse_input_event(e)
		await process_frame
	await create_timer(.301).timeout
	dial=get_first_node_in_group("coast_guiding")
	check(is_instance_valid(dial),"mount")

func capture(label:String)->void:
	await process_frame
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	check(im.save_png(out.path_join(label+".png"))==OK,"capture "+label)

func done()->void:
	if is_instance_valid(dial):dial.close()
	check(not save.enabled,"no save")
	for kind in ["AudioStreamPlayer","AudioStreamPlayer3D"]:
		for node in root.find_children("*",kind,true,false):node.stop()
	root.get_node("Audio").stop_music(.1)
	root.get_node("Audio").set_ambience("",.1)
	await create_timer(.517).timeout
	print("COAST_PILOT_DONE failures=",errors)
	quit(errors)
