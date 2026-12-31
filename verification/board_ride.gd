extends "book.gd"
## Exercise the actual preview and public ride, menu and photo commands.
## Use the preview team, including the pre-existing Dragonite, only.
var crew:Array

func _run()->void:
	var opts:=OS.get_cmdline_user_args()
	out=opts[0]
	DirAccess.make_dir_recursive_absolute(out)
	game=root.get_node("Game")
	seed(1703)
	load("res://scripts/aipro_preview.gd").open(root,"coast")
	for i in 130:
		book=get_first_node_in_group("travel_book")
		if book:break
		await process_frame
	if not book:
		check(false,"open book")
		quit(1)
		return
	await key(KEY_E)
	await key(KEY_E)
	await key(KEY_E)
	await key(KEY_S)
	if not await wait_for_field("town"):
		quit(1)
		return
	crew=game.party.duplicate()
	var medal:=_badges()
	var box:Array=game.state.box.duplicate()
	await key(KEY_M)
	await key(KEY_N)
	await key(KEY_X)
	check(book._rental==1,"air choice")
	await snap("sky-ticket")
	await key(KEY_S)
	if await wait_for_field("sky"):
		var p:=game.get_player() as Node3D
		await create_timer(1.31).timeout
		if p.mount and p.mount.air:
			check(game.party[0]==crew[5] and game.party[5]==crew[0],"same flyer, switched places")
			var launch:=p.global_position
			check(is_instance_valid(p.mount._coast_flight) and p.global_position.y>1.5,"airborne")
			var sound:=root.get_node("Audio")
			check(sound._target()==book.JOURNEY_THEME and sound.stream(book.JOURNEY_THEME).loop,"looping journey theme")
			await snap("fly")
			var rig:Node3D=p.mount._coast_flight
			var span:=.0
			var flex:=.0
			var gap:=0.
			var flap:=.0
			var coast:=.0
			# One full flap/glide envelope exceeds five seconds.
			for f in 354:
				await physics_frame
				var l:Vector3=rig.point(rig._wings[0][4])
				var r:Vector3=rig.point(rig._wings[1][4])
				span=maxf(span,l.distance_to(r))
				flex=maxf(flex,l.y)
				var seat:Vector3=p.mount.rider_anchor()
				var hips:Vector3=p.sprite.position+Vector3.UP*.68
				gap=maxf(gap,hips.distance_to(seat))
				coast=maxf(coast,rig._phase.z)
				flap=maxf(flap,1.-rig._phase.z)
			print("AIR wing ",span," peak ",flex," lift ",launch," error ",gap," glide ",coast," flap ",flap)
			check(span>2.7 and flex>1.7 and coast>.96 and flap>.96,"full wing cycle")
			check(gap<.005,"seat gap "+str(gap))
			await key(KEY_P)
			var shot:=get_first_node_in_group("field_camera")
			if shot:
				check(shot._flying==rig and shot.looking,"sky photo")
				await key(KEY_V)
				await key(KEY_H)
				await snap("sky-smile")
				await key(KEY_P)
				check(not paused and p.controls_enabled and p.mount.air,"photo returns to flight")
			else:check(false,"photo opened")
			# Land on the original dry island before leaving it.
			await _alight(p)
			check(sound._target()!=book.JOURNEY_THEME,"area score after landing")
			if p.riding_slot()<0:
				p.debug_move=Vector2.DOWN
				await create_timer(.21).timeout
				p.debug_move=Vector2.ZERO
				check(p.global_position.distance_to(launch)>2.,"walking")
				if game.is_out(0):
					p.face_toward(game.companions[0].global_position)
				if p.mount_up(0):
					await create_timer(.75).timeout
			await key(KEY_M)
			check(book.visible,"open book while flying")
		else:check(false,"start air")
	if not book.visible:
		quit(1)
		return
	for n in 12:await key(KEY_DOWN)
	await point(Vector2(875,73),true)
	check(book._rental==2,"touch to land")
	await snap("ground-ticket")
	await key(KEY_S)
	if await wait_for_field("road"):
		var p:=game.get_player() as Node3D
		check(game.party[0].species=="Arcanine" and p.riding_slot()==0 and game.party[5]==crew[5] and medal==_badges(),"land party")
		if p.mount:
			var loc:=p.global_position
			p.debug_move=Vector2.RIGHT
			await create_timer(.76).timeout
			p.debug_move=Vector2.ZERO
			check(p.global_position.distance_to(loc)>2.,"stride")
			await snap("stride")
		await key(KEY_M)
	await pad(JOY_BUTTON_X)
	for n in 9:await key(KEY_UP)
	check(book._rental==0,"pad returns to local option")
	await key(KEY_S)
	if await wait_for_field("tide"):
		check(game.party[0].species=="Lapras" and game.party[5]==crew[5],"sea party")
		await snap("shore")
		await key(KEY_M)
	await key(KEY_N)
	await key(KEY_S)
	if await wait_for_field("town again"):
		check(root.get_node("Audio")._target()!=book.JOURNEY_THEME,"town score")
		check(crew==game.party and box==game.state.box and medal==_badges() and game.get_player().riding_slot()<0,"original party and permits")
	crew.clear()
	box.clear()
	for i in 6:await process_frame
	print("COAST_BOARD_RIDE_DONE failures=",errors)
	await book.finish_preview()
	var until:=Time.get_ticks_msec()+273
	while Time.get_ticks_msec()<until:
		OS.delay_msec(7)
		await process_frame
	quit(errors)

func _alight(p:Node3D)->void:
	Input.action_press("ride")
	for i in 2:await physics_frame
	Input.action_release("ride")
	await create_timer(.92).timeout
	check(p.riding_slot()==-1 and absf(p.global_position.y)<.25,"grounded")

func _badges()->Array:
	return [game.flags.get("volcano_badge"),game.flags.get("soul_badge")]
