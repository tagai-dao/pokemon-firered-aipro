extends "album_reel.gd"
## Capture the seasonal drink and night watch in two continuous in-engine takes.
## Feed mouse positions through the viewport, including the ship identifiers.

func scenery()->void:
	trn=root.get_node("Transitions")
	match take:
		"pilot":await _pilot()
		"fruit":await _fruit()
		_:check(false,"unknown scene")
	silent_hud=false

func _landscape()->void:
	for card in get_nodes_in_group("place_name_card"):
		card.elapsed=-1.
		card.pending_id=""
		card.hide()
	var hud:Node=game.get_hud()
	hud.show()
	hud.set_overworld_hud_visible(false)

func _pilot()->void:
	await arrive(8,2,Vector3(173.,-20.,.893))
	var station:=get_first_node_in_group("coast_station") as Node3D
	check(station!=null,"missing station")
	if not station:return
	_landscape()
	silent_hud=true
	cue("pier")
	await pan(Vector3(180.,-20.,.08),40)
	cue("walk")
	Input.action_press("move_up")
	for j in 131:
		if avatar._focus_npc==station:break
		await _next()
	Input.action_release("move_up")
	cue("stop")
	check(avatar._focus_npc==station,"walk to telescope")
	await hold(13)
	silent_hud=false
	_landscape()
	cue("instrument")
	tap(KEY_S)
	await hold(9)
	var dial:=get_first_node_in_group("coast_guiding")
	check(dial!=null,"mount instrument")
	if not dial:return
	await hold(64)
	cue("survey")
	await hold(21)
	for i in 3:
		var at:Vector2=dial._name_position(i) if i==1 else dial._point_on_screen(dial._boats[i].position+Vector3.UP*.91)
		cue("aim"+str(i))
		for down in [true,false]:
			var click:=InputEventMouseButton.new()
			click.button_index=MOUSE_BUTTON_LEFT
			click.pressed=down
			click.position=dial.position+dial.frame_ratio*at
			root.push_input(click,true)
			await _next()
		await hold(22)
		check(dial.selected==i,"target "+str(i))
		cue("lock"+str(i))
		await hold(10)
		cue("send"+str(i))
		tap(KEY_S)
		await hold(11)
		cue("sound"+str(i))
		await hold(81)
		check(dial.trips==i+1,"returned "+str(i))
		cue("return"+str(i))
		if i!=2:await hold(10)
	await hold(74)
	tap(KEY_H)
	await hold(36)
	check(game.flags.get("coast_pilot",false),"return stamp")
	cue("leave")
	tap(KEY_S)
	await hold(14)
	cue("lens")
	tap(KEY_P)
	await hold(11)
	var lens:=get_first_node_in_group("field_camera")
	check(is_instance_valid(lens),"camera")
	if lens:
		tap(KEY_X)
		await hold(7)
		for i in 8:
			if lens.frame==7:break
			tap(KEY_F)
			await hold(6)
		tap(KEY_V)
		await hold(8)
		tap(KEY_H)
		await hold(2)
		check(lens.clean and lens.frame==7,"souvenir frame")
		cue("souvenir")
		check(frame<794,"time for portrait")
		var yaw:float=lens._yaw
		var rise:float=lens._rise
		for k in maxi(816-frame,1):
			var t:=smoothstep(.0,1.,k/56.)
			lens._yaw=yaw+lerpf(.0,.17,t)
			lens._rise=rise+.047*t
			lens._dirty=true
			await _next()
		lens.close()
	check(frame==816,"nighttime duration")
	await rest(.401)

func _fruit()->void:
	await arrive(2,1,Vector3(-72.,-3.57,.54))
	var cape:=get_first_node_in_group("coast_cape")
	for i in 480:
		if cape and cape.is_decorated:break
		await process_frame
		cape=get_first_node_in_group("coast_cape")
	check(cape and cape.is_decorated,"shop district")
	if not cape:return
	var cart:=get_first_node_in_group("coast_cart") as Node3D
	check(cart!=null,"shop")
	if not cart:return
	_landscape()
	silent_hud=true
	cue("cart")
	await pan(Vector3(-58.,-3.33,-.63),68)
	var point:=cart.to_global(Vector3(.12,0.,1.582))
	await spot(cape.point(point.x,point.z,.071),Vector3(rad_to_deg(cart.rotation.y),.0,.0),2,Vector3(.122,.055,1.1))
	avatar.face_toward(cart.global_position)
	await rest(.545)
	check(avatar._focus_npc==cart,"operate juice press")
	silent_hud=false
	_landscape()
	cue("open")
	tap(KEY_S)
	await hold(22)
	var bar:=get_first_node_in_group("coast_press")
	check(bar!=null,"fruit menu")
	if not bar:return
	for k in 2:
		cue("taste")
		tap(KEY_RIGHT)
		await hold(19)
	check(bar.flavour==2,"peach")
	cue("make")
	tap(KEY_S)
	await hold(1)
	for k in 3:
		for test in 84:
			if bar.phase==1 and bar._timer>.14 and absf(bar._needle-bar._target)<bar._window*.48:break
			await _next()
		cue("crush")
		tap(KEY_S)
		await hold(20)
	for i in 43:
		if bar.phase==3:break
		await _next()
	check(bar.phase==3 and bar.count==3 and bar.score==3,"three ripe peaches")
	cue("served")
	check(frame<303,"time to serve")
	await hold(maxi(305-frame,1))
	tap(KEY_H)
	await hold(13)
	check(bar.inspecting,"inspect the drink")
	cue("chilled")
	var finger:=InputEventMouseButton.new()
	finger.button_index=MOUSE_BUTTON_LEFT
	finger.position=bar.position+Vector2(419,395)*bar.frame_ratio
	finger.pressed=true
	root.push_input(finger,true)
	for j in 56:
		var u:=smoothstep(.0,1.,j/55.)
		var drag:=InputEventMouseMotion.new()
		drag.button_mask=MOUSE_BUTTON_MASK_LEFT
		drag.position=finger.position+Vector2(224.*u,-119.*sin(u*PI*.866))*bar.frame_ratio
		root.push_input(drag,true)
		await _next()
	finger.pressed=false
	root.push_input(finger,true)
	check(bar.inspecting and bar._look.x<-.315,"orbit the tumbler")
	await hold(maxi(384-frame,1))
	check(frame==384,"juice duration")
	tap(KEY_S)
	await rest(.517)
	_press(KEY_S,false)
