extends "showcase.gd"
## A continuous native camera recording in four editable takes.
## No replacement pixels, image animation, project uploads or saved progress.
const BLOCKS:="res://scenes/interiors/celadon_blocks_interiors.tscn"
const TRAVEL:="res://scenes/interiors/viridian_city_interiors.tscn"
var trn:Node
var album:Control
var service:Node3D

func _initialize()->void:
	# The fixed-step movie capture needs exactly one draw per simulated
	# frame, even when macOS has covered the window and stopped swapping.
	root.unfocusable=true
	preload("compact.gd").offscreen(self)
	super()

func _next()->void:
	# The paper screen doesn't redraw on its own when the picture is still.
	if is_instance_valid(album) and album.visible:album.queue_redraw()
	await super()

func scenery()->void:
	root.unfocusable=true
	trn=root.get_node("Transitions")
	album=get_first_node_in_group("travel_book")
	Tour.set_hour(0)
	await rest(1.76)
	match take:
		"arrival":await _arrival()
		"collection":await _collection()
		"recovery":await _recovery()
		"park":await _park()
		_:check(false,"take")
	silent_hud=false

func _open_at(place:String,marker:String,hour:=0)->void:
	while trn.busy():await process_frame
	silent_hud=false
	await trn.go_to(place,marker,true,.133)
	refresh()
	Tour.set_hour(hour)
	await rest(1.)
	service=get_first_node_in_group("coast_room")
	check(is_instance_valid(service),"stream "+marker)
	cam._user_zoom=0.
	cam._user_yaw=0.
	cam._user_pitch=-4.
	cam.snap()
	if game.get_hud():
		game.get_hud().show()
		game.get_hud().set_overworld_hud_visible(true)

func _speak(target:Node3D)->void:
	var ready:=Time.get_ticks_msec()+271
	while Time.get_ticks_msec()<ready:await process_frame
	avatar.face_toward(target.global_position)
	await rest(.425)
	print("REEL_INTERACTION ",avatar.global_position," ",avatar._focus_npc," busy=",game.is_busy())
	check(avatar._focus_npc==target,"talk to "+str(target.name))
	_press(KEY_S,true)
	await process_frame
	_press(KEY_S,false)
	await process_frame

func _work()->Node:
	silent_hud=false
	game.get_hud().show()
	var stand:=service.get_node("Workshop") as Node3D
	await spot(stand.global_position+Vector3(1.592,.047,.011),Vector3(0.,-2.,0.),1,Vector3(.658,.01,1.227))
	await _speak(stand)
	var panel:=get_first_node_in_group("coast_workbench")
	check(panel!=null,"in workshop")
	return panel

func _inspect(t:Node,count:int,choice:int,angle:=0.,tilt:=.21)->void:
	if not t:return
	var start:float=t.angle
	for i in count:
		var x:=float(i+1)/count
		var u:=smoothstep(0.,1.,x)
		t._tilt=lerpf(0.,tilt,sin(PI*u))
		t._zoom=sin(PI*u)*.662
		var step:=lerpf(start,angle,u)
		t._turn(step-t.angle)
		cam._user_zoom=0.
		await _next()
	check(t.unit==choice,"correct product")
	print("REEL_MUSIC ",root.get_node("Audio").current_music)

func _seal(t:Node,frames:int)->void:
	if not t:return
	cue("stamp")
	tap(KEY_S)
	await hold(frames)
	check(t.found,"earned seal")
	tap(KEY_S)
	await process_frame
	for code in release:_press(code,false)
	release.clear()
	await rest(.43)
	check(not game.menu_open and avatar.controls_enabled,"released")

func _arrival()->void:
	album._open()
	album._select(Tour.ARCADE)
	album._item=1
	await rest(.541)
	cue("album")
	await hold(22)
	for i in [2,3,2,1]:
		album._item=i
		cue("turn")
		await hold(8 if i!=1 else 26)
	check(frame==72,"select")
	await album._travel()
	refresh()
	silent_hud=true
	var at:=avatar.global_position
	await spot(at,Vector3(12.,-14.,1.123),3,Vector3(-.987,0.,.524))
	cue("door")
	await pan(Vector3(.0,-.75,-.106),72,8,64)
	# Finish the unrecorded fade at the real door.
	Input.action_press("move_up")
	for j in 164:
		if trn.busy():break
		await physics_frame
	Input.action_release("move_up")
	while trn.busy():await process_frame
	await rest(1.)
	refresh()
	service=get_first_node_in_group("coast_room")
	check(is_instance_valid(service) and service.get("unit")==1,"walk through main door")
	if not service:return
	await spot(avatar.global_position,Vector3(-11.,-7.,.74),3,Vector3(.776,.04,.054))
	cue("boats")
	await pan(Vector3(24.,-5.,-.36),90,12,11)
	var panel:=await _work()
	if not panel:return
	cue("turntable")
	await hold(9)
	await _inspect(panel,57,1,.0,.22)
	await _seal(panel,36)
	check(frame==336,"first seal")
	await _open_at(BLOCKS,"b10_1f_in",1)
	silent_hud=true
	await spot(avatar.global_position,Vector3(18.,-6.,.787),3,Vector3(.88,.01,-.31))
	cue("tea")
	await pan(Vector3(-7.,-5.,-.3),40)
	panel=await _work()
	cue("pot")
	await _inspect(panel,40,10,.0,.562)
	await _seal(panel,16)
	check(frame==432,"arrival duration")

func _collection()->void:
	# Replay the two earlier impressions in this fresh, unsaved process.
	# The counters in the next shot must carry on from 2, without editing flags.
	for i in [1,10]:
		await _open_at(BLOCKS,"b%02d_1f_in"%i)
		var item:=await _work()
		if not item:return
		await rest(.42)
		item._turn(-item.angle)
		item._align()
		await rest(.56)
		check(item.found and item._total==(1 if i==1 else 2),"previous impression")
		item.close()
		await rest(.43)
	for i in [5,11,12,15,18]:
		await _open_at(BLOCKS,"b%02d_1f_in"%i)
		var panel:=await _work()
		if not panel:return
		cue("piece_%02d"%i)
		panel.angle=[0.,-1.033,1.082][1+i%2]
		await _inspect(panel,38,i,.0,-.355 if i not in [5,18] else .404)
		await _seal(panel,10)
	check(frame==240,"all five")
	cue("looms")
	silent_hud=true
	await spot(service.to_global(Vector3(-2.06,.02,-.21)),Vector3(-21.,-3.,.65),0,Vector3(.616,.0,.724))
	await pan(Vector3(2.,-6.,-.31),48)
	silent_hud=false
	game.get_hud().show()
	game.get_hud().set_overworld_hud_visible(true)
	album._open()
	album._select(10)
	album._item=18
	await rest(.57)
	cue("paper")
	await hold(42)
	album._close()
	await rest(.476)
	tap(KEY_P)
	await process_frame
	for code in release:_press(code,false)
	release.clear()
	await rest(.616)
	var lens:=get_first_node_in_group("field_camera")
	check(is_instance_valid(lens) and lens.choices.has(6),"frame")
	if not lens:return
	lens.frame=6
	lens.clean=true
	lens.queue_redraw()
	cue("photo")
	for j in 54:
		lens._yaw=(-.061+.241*smoothstep(0.,1.,j/53.))
		lens._dirty=true
		await _next()
	lens.close()
	await rest(.445)
	check(frame==384,"collection duration")

func _recovery()->void:
	root.get_node("Debug").auto_dialog=true
	game.flags["has_parcel"]=true
	await _open_at(TRAVEL,"vc_center_in")
	silent_hud=true
	await spot(avatar.global_position,Vector3(19.,-3.,.523),3,Vector3(1.,0.,.47))
	cue("clinic")
	await pan(Vector3(-7.,-5.,-.14),60,10,31)
	avatar.global_position=service.to_global(Vector3(0.,.039,-1.17))
	avatar.face_toward(service.get_node("NPC_Nurse").global_position)
	trn.reset_interp(avatar)
	cam.snap()
	game.party[0].hp=1
	game.get_hud().show()
	game.get_hud().set_overworld_hud_visible(true)
	silent_hud=false
	await _speak(service.get_node("NPC_Nurse"))
	for j in 211:
		if service._healer.playing:break
		await process_frame
	check(service._healer.playing,"nurse")
	cue("health")
	silent_hud=true
	await hold(84)
	await rest(2.32)
	check(game.party[0].hp==game.party[0].max_hp,"actual heal")
	await _open_at(TRAVEL,"vc_mart_in",1)
	silent_hud=true
	cue("mart")
	await spot(avatar.global_position,Vector3(-14.,-3.6,.525),3,Vector3(1.11,0.,-.31))
	await pan(Vector3(14.,-3.,-.28),68)
	game.get_hud().show()
	game.get_hud().set_overworld_hud_visible(true)
	silent_hud=false
	var scale_unit:float=service._scale
	avatar.global_position=service.to_global(Vector3(-4.*scale_unit,.034,-.422*scale_unit+.443))
	avatar.velocity=Vector3.ZERO
	avatar.face_toward(service.get_node("NPC_Clerk").global_position)
	trn.reset_interp(avatar)
	view(Vector3(.0,-1.,0.))
	cam.snap()
	await rest(.61)
	await _speak(service.get_node("NPC_Clerk"))
	for j in 188:
		if game.get_hud()._shop and game.get_hud()._shop.visible:break
		await process_frame
	check(is_instance_valid(game.get_hud()._shop) and game.get_hud()._shop.visible,"counter")
	await rest(.74)
	check(cam._dialog_shot>.78,"hold counter framing")
	cue("checkout")
	await hold(52)
	if game.get_hud()._shop:game.get_hud()._shop._close()
	check(frame==264,"health duration")

func _park()->void:
	await _open_at("res://scenes/interiors/fuchsia_interiors.tscn","fc_safari_in")
	silent_hud=true
	cue("green")
	await spot(avatar.global_position,Vector3(12.,-4.,.91),3,Vector3(.742,.01,.68))
	await pan(Vector3(-16.,-6.4,-.595),108,11,46)
	silent_hud=false
	await trn.go_to(Tour.WORLD,"cn_volcano",true,.14)
	refresh()
	Tour.set_hour(1)
	await rest(1.38)
	var city:Node3D=get_first_node_in_group("zone_streamer").loaded.get("cinnabar_island")
	var mouth:=city.get_node("Doors/Door_volcano") as Area3D
	silent_hud=true
	await spot(mouth.global_position+Vector3(.078,.116,6.468),Vector3(-18.,-11.1,.892),3,Vector3(-1.038,.022,.26))
	cue("rim")
	await pan(Vector3(4.,-7.,-.612),108,23,48)
	silent_hud=false
	await trn.go_to(Tour.WORLD,"vm_north",true,.144)
	await Tour.stage(8,2)
	refresh()
	await rest(1.207)
	silent_hud=true
	await spot(avatar.global_position,Vector3(164.,-23.,1.36),0,Vector3(1.16,.026,.342))
	cue("homecoming")
	await pan(Vector3(189.,-20.6,.431),144)
	check(frame==360,"park duration")
