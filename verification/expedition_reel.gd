extends "album_reel.gd"
## Four 24 Hz in-engine takes. Every flight, splash, footfall, light and photo
## comes from the normal preview, recorded before the score is mixed.
var shot:Control
var origin:Vector3
var path_points:Array[Vector2]=[]

func scenery()->void:
	trn=root.get_node("Transitions")
	album=get_first_node_in_group("travel_book")
	await rest(1.83)
	match take:
		"atlas":await _atlas()
		"air":await _air()
		"pass":await _pass()
		"sea":await _sea()
		_:check(false,"take")
	silent_hud=false
	check(frame==int({"atlas":240,"air":456,"pass":456,"sea":384}.get(take,-2)),"duration")

func _turn(key:int,count:int,name:String="flip")->void:
	cue(name)
	tap(key)
	await hold(count)

func _glide(viewpoint:Vector3,end:int,move:=Vector2.ZERO,ramp:=0.,ease:=.774)->void:
	var angle:=Vector3(cam._user_yaw,cam._user_pitch,cam._user_zoom)
	var span:=end-frame
	check(span>0,"span ending "+str(end))
	var start:=avatar.global_position
	for i in span:
		var t:=(i+1.)/span
		var path:=lerpf(t,smoothstep(0.,1.,t),ease)
		view(angle.lerp(viewpoint,path))
		if path_points.size():
			var here:=Vector2(avatar.global_position.x,avatar.global_position.z)
			if here.distance_to(path_points.front())<.831:path_points.pop_front()
			avatar.debug_move=here.direction_to(path_points.front()) if path_points.size() else Vector2.ZERO
		else:avatar.debug_move=move.rotated(ramp*t)
		await _next()
		if frame%24==0:print("TRACK ",take," ",frame," ",avatar.global_position)
	avatar.debug_move=Vector2.ZERO
	print("RUN ",take," ",end," start=",start," end=",avatar.global_position," dist=",start.distance_to(avatar.global_position))

func _depart(offset:int,mode:int,light:int,person:int,viewpoint:Vector3)->void:
	_with_hud()
	if not album.visible:album._open()
	album._select(Tour.FIELD_START+offset)
	album._rental=mode
	album.actor=person
	album.hour=light
	await album._travel()
	refresh()
	check(not album.visible and album.here==Tour.FIELD_START+offset and avatar.controls_enabled,"travel")
	view(viewpoint)
	cam.snap()
	await rest(.43)
	silent_hud=true
	origin=avatar.global_position
	if mode==1:cue("say_air")
	print("ARRIVAL ",offset," ",avatar.global_position," facing=",avatar.facing_vector())

func _with_hud()->void:
	silent_hud=false
	game.get_hud().show()
	game.get_hud().set_overworld_hud_visible(true)

func _compose()->void:
	# Match the camera tip's one-minute cooldown across separate takes.
	if take!="air":Guide._last["frame"]=Time.get_ticks_msec()*.001
	_with_hud()
	cue("camera")
	tap(KEY_P)
	await hold(4)
	shot=get_first_node_in_group("field_camera")
	check(is_instance_valid(shot) and shot._mounted,"mounted camera")
	if not is_instance_valid(shot):return
	shot.album=out.path_join("prints")

func _orbit(yaw:float,rise:float,zoom:float,end:int)->void:
	var start:=Vector3(shot._yaw,shot._rise,shot._distance)
	var span:=end-frame
	for i in span:
		var t:=(i+1.)/span
		var q:=start.lerp(Vector3(start.x+yaw,rise,zoom),lerpf(t,smoothstep(0.,1.,t),.827))
		shot._yaw=q.x
		shot._rise=q.y
		shot._distance=q.z
		shot._dirty=true
		await _next()

func _close_shot()->void:
	shot.close()
	await rest(.3)
	check(not paused and avatar.controls_enabled and avatar.mount,"resume")

func _atlas()->void:
	cue("morning")
	view(Vector3(-33.,-6.,1.47))
	cam.snap()
	await rest(.79)
	await _glide(Vector3(-9.,-3.,.921),42)
	await _turn(KEY_M,21,"book")
	await _turn(KEY_N,27)
	check(album.index==14 and album.actor==3,"21 channel")
	await _turn(KEY_G,15,"map")
	var page:Control=album._atlas
	check(is_instance_valid(page) and page._wild,"atlas")
	if not page:return
	for i in 45:
		page.board.turn(Vector2(.014,-.0024))
		await _next()
	cue("detail")
	tap(KEY_F)
	for i in 42:
		page.board.turn(Vector2(.013,.0013))
		await _next()
	await _turn(KEY_G,10)
	await _turn(KEY_X,38,"ticket")
	check(album.index==14 and album._rental==1,"air ticket")

func _air()->void:
	await _depart(0,1,0,3,Vector3(71.,-9.62,-.91))
	check(avatar.mount and avatar.mount.air,"preflight")
	if not avatar.mount:return
	cue("first_glide")
	await _glide(Vector3(146.,-5.,.45),59)
	cue("flap")
	path_points=[Vector2(28.,125.),Vector2(31.,137.),Vector2(39.,154.),Vector2(41.,165.),Vector2(48.,178.),Vector2(50.,187.),Vector2(56.,194.)]
	await _glide(Vector3(192.,.67,1.47),145)
	await _glide(Vector3(237.,-12.14,-.85),199)
	await _glide(Vector3(303.,-12.,-.945),255)
	await _glide(Vector3(343.,-3.23,.247),305)
	path_points.clear()
	await _glide(Vector3(358.,-6.12,.231),329)
	check(avatar.global_position.distance_to(origin)>70.,"coast crossing")
	await _compose()
	if not shot:return
	await _orbit(-.179,.327,4.89,359)
	await _turn(KEY_V,13,"smile")
	await _turn(KEY_V,13,"smile")
	await _turn(KEY_H,1,"clean")
	await _orbit(.582,.157,4.018,456)
	await _close_shot()

func _pass()->void:
	album._open()
	album._select(Tour.FIELD_START+12)
	album._rental=1
	album.actor=1
	album.hour=0
	await rest(.42)
	await _turn(KEY_X,39,"ticket")
	await _depart(12,2,0,1,Vector3(-75.,-3.,.312))
	check(avatar.mount and not avatar.mount.air,"road")
	if not avatar.mount:return
	cue("road")
	path_points=[Vector2(68.,-428.),Vector2(68.,-437.9),Vector2(91.91,-437.9),Vector2(92.,-426.54),Vector2(108.,-426.54)]
	await _glide(Vector3(-18.,-5.1,-.539),94)
	await _glide(Vector3(18.,-9.1,-.82),152)
	await _glide(Vector3(77.,-7.92,-.518),198)
	path_points.clear()
	await _glide(Vector3(97.,-7.12,.112),212)
	check(avatar.global_position.distance_to(origin)>29.,"gallop")
	await _compose()
	if not shot:return
	await _turn(KEY_H,1,"clean")
	await _orbit(-.522,.11,3.699,266)
	await _turn(KEY_V,11,"smile")
	await _orbit(.384,.272,3.887,312)
	await _close_shot()
	cue("pass")
	await _depart(18,0,1,2,Vector3(177.,-6.,1.35))
	await spot(Vector3(-146.26,.03,-428.119),Vector3(76.,-4.62,1.126),1,Vector3(1.335,.034,.22))
	await _glide(Vector3(39.,-7.68,1.711),398,Vector2.LEFT)
	await _glide(Vector3(-5.,-10.6,1.52),456)

func _sea()->void:
	await _depart(3,0,0,3,Vector3(182.,-2.,1.96))
	check(game.party[0].species=="Lapras","sea crew")
	await _glide(Vector3(207.,-6.,1.77),29)
	cue("board")
	check(avatar.mount_up(0),"surf")
	if not avatar.mount:return
	await _glide(Vector3(190.,-6.87,.91),60)
	cue("wake")
	await _glide(Vector3(225.,11.6,1.145),138,Vector2.DOWN)
	await _glide(Vector3(243.,-6.,.718),173,Vector2.DOWN,-.07)
	var spray:=avatar.mount.get_node("SurfWake") as MultiMeshInstance3D
	check(spray.multimesh.visible_instance_count>=3,"wake")
	await _glide(Vector3(256.,-4.4,.693),185)
	check(avatar.mount.water_contact(),"in sea")
	await _compose()
	if not shot:return
	await _orbit(.34,.287,5.72,210)
	await _turn(KEY_V,13,"smile")
	await _turn(KEY_H,1,"clean")
	await _orbit(-.438,.149,4.358,262)
	await _turn(KEY_ENTER,26,"shutter")
	check(FileAccess.file_exists(shot.last_path),"developed")
	await _close_shot()
	silent_hud=true
	Tour.set_hour(2)
	view(Vector3(193.,-7.5,.632))
	cam.snap()
	await rest(.82)
	cue("moon")
	await _glide(Vector3(242.,-5.1,.075),384,Vector2.DOWN,.36)
