extends "book.gd"
## Open through the raised wrist, catch two returns, switch party members,
## save a clean framed picture into this test's temporary album, and leave.
## No read or write access to a save slot and no writes to Pictures.
var court:Node3D
var v:Control
var args:PackedStringArray
var launcher:Node
var mixer:Node
var player:Node3D
var preview:Node
var stamp:String
var tour
var start_position:=Vector3.ZERO


func _run()->void:
	args=OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	game=root.get_node("Game")
	mixer=root.get_node("Audio")
	tour=load("res://scripts/coast/itinerary.gd")
	load("res://scripts/state/save_game.gd").enabled=false
	TranslationServer.set_locale("en" if args.has("en") else "zh_CN")
	var dbg:=root.get_node("Debug")
	dbg.no_encounters=true
	dbg.no_trainers=true
	dbg.fps_on=false
	seed(1010)
	if args.has("quick"):
		game._apply_checkpoint(game.CHECKPOINTS.pallet)
		tour.prepare_party()
		v=load("res://scripts/coast/play_garden.gd").new()
		v.slot=3
		root.add_child(v)
	else:
		preview=load("res://scripts/aipro_preview.gd").new()
		root.add_child(preview)
		await preview._run("coast")
		player=game.get_player()
		await create_timer(2.85).timeout
		launcher=get_first_node_in_group("wrist_launcher")
		stamp=mixer.current_music
		start_position=player.global_position
		check(not game.is_busy() and game.party.size()==6,"field active")
		await key(KEY_I)
		await create_timer(.78).timeout
		check(is_instance_valid(launcher.dial),"wrist raised")
		if not is_instance_valid(launcher.dial):
			quit(1)
			return
		book=launcher.dial
		for k in 3:await key(KEY_RIGHT)
		await snap("dial")
		await key(KEY_C)
		for f in 80:
			v=get_first_node_in_group("coast_garden")
			if is_instance_valid(v):break
			await process_frame
	if not is_instance_valid(v):
		check(false,"opened court from watch")
		quit(1)
		return
	book=v
	v.album=out.path_join("prints")
	var sensor:=root.get_node("Clock")
	var original:float=sensor.minutes
	court=v.court
	court.change_period(0)
	check(v.present and court.slot==3 and paused and court.ready_for_play,"selected companion in independent world")
	check(v._world.own_world_3d and v._world.world_3d!=root.world_3d,"isolated physics and lighting")
	check(mixer.current_music==v.THEME and mixer.stream(v.THEME).loop,"looped music")
	await create_timer(.56).timeout
	await snap("open")
	await key(KEY_Z)
	await snap("greet")
	check(court.state==court.State.GREET and v._burst>.0,"physical greeting")
	await create_timer(.8).timeout
	await key(KEY_S)
	check(court.state==court.State.FLIGHT,"keyboard cast")
	for j in 3:
		if j==0:
			await create_timer(.269).timeout
			await photo("wind")
		for i in 226:
			if court.state==court.State.PASS and court.window()>.661:break
			await process_frame
		if j==0:await photo("volley")
		check(court.window()>.624 and court.window()<1.2,"can volley "+str(j))
		if j==0:await pad(JOY_BUTTON_A)
		if j==1:await point(Vector2(327,362),true)
	await create_timer(.668).timeout
	await photo("prize")
	check(court.streak==2 and court.score==3 and court.best>=2 and game.flags.get("coast_garden",false),"score, two instant returns and stamp")
	await create_timer(2.946).timeout
	await point(Vector2(939.,336.))
	check(court.state==court.State.FLIGHT and court.landmark.x>.25,"perspective picking")
	await create_timer(4.6).timeout
	check(court.score==4 and court.state==court.State.READY,"automatic return")
	await key(KEY_E)
	await snap("swap")
	check(court.slot==4,"next")
	await key(KEY_T)
	await create_timer(.381).timeout
	await snap("amber")
	await point(v.SPOTS[v.TIME],true)
	await create_timer(.4).timeout
	await snap("evening")
	check(court.period==2,"local night")
	check(sensor.minutes==original,"clock unchanged %.7f = %.7f"%[original,sensor.minutes])
	await key(KEY_P)
	await snap("portrait")
	await key(KEY_V)
	await key(KEY_F)
	await create_timer(.041).timeout
	check(court.portrait and v.framed and v._pose==0,"frame and expression control")
	await drag(Vector2(665,330),Vector2(544,351))
	check(absf(court.yaw)>.3,"orbit with drag")
	await key(KEY_EQUAL)
	check(court.zoom<.99,"manual lens")
	await key(KEY_Z)
	await create_timer(.33).timeout
	await photo("photo")
	await key(KEY_S)
	for j in 12:
		if v.last_path!="":break
		await process_frame
	check(preload("compact.gd").exported(self,v.last_path,out,"garden"),"photo in test album")
	if not OS.has_feature("web") and not v.last_path.is_empty():
		var shot:=Image.load_from_file(v.last_path)
		check(shot.get_size()==Vector2i(root.get_texture().get_size()),"full screen resolution")
	await snap("receipt")
	await key(KEY_H)
	check(v.clean,"hide controls")
	await point(Vector2(530,464),true)
	check(not v.clean,"tap restores controls")
	await key(KEY_A)
	check(not court.portrait and not v.framed and court.orb.visible,"exit portrait")
	await key(KEY_A)
	await create_timer(.907).timeout
	check(not paused and not has_group("coast_garden") and mixer.current_music==stamp,"resume map and music")
	if is_instance_valid(launcher):
		await after()
	for kind in ["AudioStreamPlayer","AudioStreamPlayer3D"]:
		for node in root.find_children("*",kind,true,false):node.stop()
	mixer.stop_music(.068)
	mixer.set_ambience("",.068)
	await create_timer(.534).timeout
	# Once the independent viewport is gone, an empty fast-forward test
	# can render hundreds of frames before the audio mixer ticks once.
	# Let the dummy driver process its queued stops in wall-clock time.
	var settle:=Time.get_ticks_msec()+273
	while Time.get_ticks_msec()<settle:
		OS.delay_msec(6)
		await process_frame
	print("COAST_GARDEN_DONE failures=",errors)
	quit(1 if errors else 0)


func after()->void:
	check(is_instance_valid(launcher.dial) and launcher.dial.selected==4,"chosen slot retained")
	if not is_instance_valid(launcher.dial):return
	book=launcher.dial
	await point(Vector2(152,538),true)
	await create_timer(.735).timeout
	check(has_group("coast_garden"),"touch opens wrist garden")
	if not has_group("coast_garden"):return
	await key(KEY_ESCAPE)
	await create_timer(.752).timeout
	await pad(JOY_BUTTON_RIGHT_STICK)
	await create_timer(.793).timeout
	check(has_group("coast_garden"),"gamepad opens wrist garden")
	if not has_group("coast_garden"):return
	await pad(JOY_BUTTON_B)
	await create_timer(.756).timeout
	await key(KEY_P)
	await create_timer(1.024).timeout
	book=get_first_node_in_group("field_camera")
	check(book!=null and book.choices.has(8),"frame available outdoors")
	if book:
		for k in 10:
			if book.frame==8:break
			await key(KEY_F)
		await snap("reward")
		await key(KEY_A)
		await create_timer(.752).timeout
	await key(KEY_ESCAPE)
	await create_timer(.617).timeout
	check(not game.menu_open and player.controls_enabled and is_instance_valid(player) and player.global_position.distance_to(start_position)<.046,"exploration restored")
	check(not load("res://scripts/state/save_game.gd").enabled,"preview saves disabled")
	await snap("field")


func drag(a:Vector2,b:Vector2)->void:
	var press:=InputEventMouseButton.new()
	press.position=v.position+v.frame_ratio*a
	press.button_index=MOUSE_BUTTON_LEFT
	press.pressed=true
	root.push_input(press,true)
	await process_frame
	for j in 8:
		var event:=InputEventMouseMotion.new()
		event.position=v.position+v.frame_ratio*a.lerp(b,(j+1)/8.)
		event.relative=(b-a)/8.
		root.push_input(event,true)
		await process_frame
	press.position=v.position+v.frame_ratio*b
	press.pressed=false
	root.push_input(press,true)
	await process_frame


func photo(label:String)->void:
	await RenderingServer.frame_post_draw
	var shot:=root.get_texture().get_image()
	check(shot.save_png(out.path_join(label+".png"))==OK,"capture "+label)
