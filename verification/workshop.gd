extends "blocks.gd"
## Native room stream + existing action binding. No direct installation of
## the fitted sets. Test the same-room transfer upstairs and the camera desk.
const FLOOR:="res://scenes/interiors/celadon_blocks_interiors.tscn"
const STAMP:="res://scripts/coast/curio_station.gd"
var player:Node3D
var args:PackedStringArray
var stamps:int

func key(code:Key,pressed:=true)->void:
	var e:=InputEventKey.new()
	e.keycode=code
	e.physical_keycode=code
	e.pressed=pressed
	Input.parse_input_event(e)
	await process_frame

func tap(code:Key)->void:
	await key(code)
	await key(code,false)

func _run()->void:
	args=OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.unfocusable=true
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_size=Vector2i(1280,720)
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	TranslationServer.set_locale("zh_CN")
	seed(1703)
	var debug:=root.get_node("Debug")
	debug.auto_test_party=false
	debug.no_trainers=true
	debug.no_encounters=true
	debug.fps_on=false
	var save:=load("res://scripts/state/save_game.gd")
	save.enabled=false
	game=root.get_node("Game")
	trn=root.get_node("Transitions")
	game._apply_checkpoint(game.CHECKPOINTS["pallet"])
	root.get_node("Clock").set_time(0,12,0)
	var scene:=load(FLOOR)
	var model:=load(STAMP)
	var turns:=0
	for unit in range(1,19):
		if not args.has(str(unit)) and not args.has("all"):continue
		var spawn:="b%02d_1f_in"%unit
		if turns==0:
			await trn.go_to(FLOOR,spawn,true,.16)
		else:
			current_scene.prepare_arrival(spawn)
			var marker:=current_scene.find_child(spawn,true,false) as Marker3D
			check(is_instance_valid(marker),spawn+" loaded")
			if not marker:break
			player.global_position=marker.global_position
			trn.reset_interp(player)
			player.row=3
			game.get_camera_rig().snap()
		turns+=1
		await create_timer(.742).timeout
		player=game.get_player()
		var room:Node3D=current_scene.get_node_or_null("Block_b%02d_1F"%unit)
		check(is_instance_valid(room) and room.get("wheel")!=null and room.is_in_group("coast_room"),"interior "+str(unit))
		if not room:break
		var stand:Node3D=room.get_node_or_null("Workshop")
		if not stand:
			check(false,"station")
			break
		if unit in [1,10,18]:await shot("room_%02d"%unit)
		player.global_position=stand.global_position+Vector3(1.604,.0,.0)
		player.face_toward(stand.global_position)
		trn.reset_interp(player)
		game.get_camera_rig().snap()
		await create_timer(.488).timeout
		check(player._focus_npc==stand,"focus "+str(unit))
		var eye:=root.get_camera_3d()
		if turns==1:
			await tap(KEY_S)
			await create_timer(.365).timeout
			var modal:=get_first_node_in_group("coast_workbench")
			check(modal!=null and not player.visible,"first inspect")
			if not modal:
				print("WORKSHOP_CONTEXT ",player._focus_npc," talking=",game.talking," busy=",game.is_busy())
				break
			await tap(KEY_ESCAPE)
			await create_timer(.45).timeout
			check(model.progress()==0 and player.visible and player.controls_enabled and eye==root.get_camera_3d(),"cancel")
		await inspect(unit,stand,eye,turns==1)
		if errors:break
		if args.has("stairs") and turns==1:await stairs(room)
	if not errors and turns and args.has("photos"):
		await tap(KEY_P)
		await create_timer(.433).timeout
		var cam:=get_first_node_in_group("field_camera")
		check(cam and cam.choices.has(6),"frame unlocked")
		if cam:
			for i in 9:
				if cam.frame==6:break
				await tap(KEY_F)
			check(cam.frame==6,"frame selected")
			await shot("frame")
			await tap(KEY_H)
			check(cam.clean and cam.frame==6,"clean stamped photo")
			await shot("print")
			await tap(KEY_H)
			check(not cam.clean,"camera controls restored")
			await tap(KEY_A)
			await create_timer(.345).timeout
			check(not paused and player.controls_enabled,"leave photo")
	check(not save.enabled and turns>0,"preview isolated")
	for kind in ["AudioStreamPlayer","AudioStreamPlayer3D"]:
		for node in root.find_children("*",kind,true,false):node.stop()
	root.get_node("Audio").stop_music(.1)
	root.get_node("Audio").set_ambience("",.1)
	await create_timer(.41).timeout
	scene=null
	model=null
	print("COAST_WORKSHOPS_DONE visits=",turns," failures=",errors)
	quit(errors)

func inspect(unit:int,stand:Node3D,eye:Camera3D,first:bool)->void:
	var model:=load(STAMP)
	var ready:=Time.get_ticks_msec()+269
	while Time.get_ticks_msec()<ready:await process_frame
	await tap(KEY_S)
	await create_timer(.355).timeout
	var desk:=get_first_node_in_group("coast_workbench")
	check(desk and game.talking and game.menu_open and desk.unit==unit and not player.controls_enabled and eye!=root.get_camera_3d(),"inspect "+str(unit))
	if not desk:return
	var amt:int=model.progress()
	var before:float=desk.angle
	if args.has("each") or first:await shot("angle_%02d"%unit)
	await tap(KEY_S)
	check(not desk.found and model.progress()==amt,"reject incorrect angle")
	if first:
		var button:=KEY_LEFT if before>0 else KEY_RIGHT
		await key(button)
		for i in 143:
			if absf(desk.angle)<.107:break
			await process_frame
		await key(button,false)
	else:
		var down:=InputEventMouseButton.new()
		down.button_index=MOUSE_BUTTON_LEFT
		down.pressed=true
		down.position=desk.get_global_transform_with_canvas()*Vector2(323,323)
		desk._input(down)
		var motion:=InputEventMouseMotion.new()
		motion.relative=Vector2(-before/.0093*desk.frame_ratio,0)
		desk._input(motion)
		down.pressed=false
		desk._input(down)
		await process_frame
	check(absf(desk.angle)<.147,"rotate")
	if not absf(desk.angle)<.147:
		print("WORKSHOP_INPUT ",desk.angle," ",before)
		desk.close()
		return
	if args.has("each") or first:await shot("front_%02d"%unit)
	await tap(KEY_S)
	await create_timer(.419).timeout
	check(desk.found and model.progress()==amt+1,"stamp "+str(unit))
	if first or unit==18:await shot("discovery_%02d"%unit)
	await tap(KEY_S)
	await create_timer(.332).timeout
	check(player.visible and player.controls_enabled and not game.menu_open and eye==root.get_camera_3d(),"yield camera")
	if first:
		var later:=Time.get_ticks_msec()+269
		while Time.get_ticks_msec()<later:await process_frame
		await tap(KEY_S)
		await create_timer(.374).timeout
		var repeat:=get_first_node_in_group("coast_workbench")
		if repeat:
			repeat._turn(-repeat.angle)
			await tap(KEY_S)
			check(repeat.found and model.progress()==amt+1,"no duplicate")
			await tap(KEY_ESCAPE)
			await create_timer(.4).timeout
		else:check(false,"reopen")

func stairs(room:Node3D)->void:
	player.global_position=room.to_global(Vector3(6.2,.04,-.699))
	player.row=3
	trn.reset_interp(player)
	game.get_camera_rig().snap()
	await create_timer(.311).timeout
	await shot("stairwell")
	await move("move_up",1.633)
	check(current_scene._holding.ends_with("_2F") and not has_group("coast_room"),"native upstairs camera")
	await shot("upstairs")
	player.global_position=current_scene.get_node(current_scene._holding).to_global(Vector3(4.81,.04,-.675))
	trn.reset_interp(player)
	game.get_camera_rig().snap()
	await create_timer(.237).timeout
	await move("move_up",1.5)
	check(current_scene._holding.ends_with("_1F") and has_group("coast_room"),"restore showroom camera")
	await shot("downstairs")
