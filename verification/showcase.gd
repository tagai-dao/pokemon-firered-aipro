extends SceneTree
## Native game capture. Use --audio-driver Dummy --fixed-fps 24 and pass
## -- <directory> <shot> --no-analytics --sound-test. Capture is local only.
## Input and camera paths are scripted. All movement, poses, prompts,
## collision and timing come from the game. Never write into a player's save.
const Route:=preload("res://scripts/coast/regatta.gd")
var Guide
var Tour
var Save
var frame:=0
var out:=""
var take:=""
var draft:=false
var game:Node
var avatar:Node3D
var cam:Node
var preview:Node
var mixer:Node
var shots:=[]
var seen:={}
var ended:=false
var errors:=0
var release:Array[int]=[]
var start_clock:=0
var silent_hud:=false
var frame_size:=Vector2i.ZERO
var first:=-1
var last:=-1

func _initialize()->void:call_deferred("_run")

func check(yes:bool,why:String)->void:
	if yes:return
	errors+=1
	print("SHOW_ERROR ",frame," ",why)

func cue(key:String)->void:
	shots.append([frame,key])
	print("SHOW_MARK ",frame," ",key)

func _press(code:int,held:bool)->void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.physical_keycode=code
	event.pressed=held
	Input.parse_input_event(event)

func tap(code:int)->void:
	_press(code,true)
	release.append(code)

func _next()->void:
	if silent_hud:clean()
	await RenderingServer.frame_post_draw
	for caption in get_nodes_in_group("guide_caption"):
		if not caption.visible or not caption._played:continue
		var iid:=caption.get_instance_id()
		if not seen.has(iid):
			seen[iid]=true
			cue("say_"+String(caption.key))
	var keep:=(first<0 or frame>=first) and (last<0 or frame<last)
	if keep and (not draft or frame%12==0):
		var image:=root.get_texture().get_image()
		if frame_size==Vector2i.ZERO:
			frame_size=image.get_size()
			print("SHOW_SIZE ",frame_size)
		check(frame_size==image.get_size(),"window resized")
		check(image.save_jpg(out.path_join("%06d.jpg"%frame),.965)==OK,"write frame")
	if frame%96==0:print("SHOW_FRAME ",take," ",frame," t=",(Time.get_ticks_msec()-start_clock)/1000.)
	frame+=1
	await process_frame
	for code:int in release:_press(code,false)
	release.clear()

func hold(count:int)->void:
	for i in count:await _next()

func rest(seconds:float)->void:
	for i in roundi(seconds*24.):await process_frame

func _run()->void:
	var a:=OS.get_cmdline_user_args()
	out=a[0]
	take=a[1]
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_size=Vector2i(1920,1080)
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	draft=a.has("--draft")
	for arg in a:
		if arg.begins_with("--start="):first=int(arg.get_slice("=",1))
		if arg.begins_with("--end="):last=int(arg.get_slice("=",1))
	DirAccess.make_dir_recursive_absolute(out)
	TranslationServer.set_locale("zh_CN")
	Guide=load("res://scripts/coast/guide_voice.gd")
	Tour=load("res://scripts/coast/itinerary.gd")
	Save=load("res://scripts/state/save_game.gd")
	Save.enabled=false
	game=root.get_node("Game")
	var debug:=root.get_node("Debug")
	debug.no_trainers=true
	debug.no_encounters=true
	debug.fps_on=false
	debug.recording=true
	mixer=root.get_node("Audio")
	mixer.cfg_path=out.path_join("mix_preview.cfg")
	mixer._cfg=ConfigFile.new()
	mixer.set_volume("Guide",.758)
	seed(1703)
	preview=load("res://scripts/aipro_preview.gd").new()
	root.add_child(preview)
	await preview._run("coast")
	avatar=game.get_player()
	cam=game.get_camera_rig()
	start_clock=Time.get_ticks_msec()
	print("SHOW_TAKE ",take," ",avatar.global_position," ",TranslationServer.get_locale())
	check(not Save.enabled,"save safety")
	match take:
		"relay":await relay()
		_:await scenery()
	var record:=FileAccess.open(out.path_join("marks.json"),FileAccess.WRITE)
	record.store_string(JSON.stringify({"fps":24,"frames":frame,"shot":take,"marks":shots,"width":frame_size.x,"height":frame_size.y}))
	record.close()
	check(not Save.enabled,"save safety on exit")
	var book:=get_first_node_in_group("travel_book")
	if book:await book.finish_preview()
	print("COAST_SHOW_DONE shot=",take," frames=",frame," failures=",errors)
	quit(int(errors!=0))

func relay()->void:
	for i in 160:
		if get_first_node_in_group("coast_race"):break
		await process_frame
	var race:=get_first_node_in_group("coast_race")
	check(is_instance_valid(race),"launch with --coast-relay")
	if not race:return
	await rest(.325)
	var prev:=""
	var turbo:=-6
	var gems:=0
	var gates:=0
	var result_at:=-1
	for i in 1008:
		if i in [22,49,77]:tap(KEY_RIGHT)
		if i==109:tap(KEY_ENTER)
		var r=race.track
		if r.gates>gates:cue("ring")
		elif r.collected>gems:cue("gem")
		gates=r.gates
		gems=r.collected
		var state:="%d/%d/%d/%d"%[race.mode,r.team,r.stage,r.form]
		if state!=prev:
			cue("race_"+state)
			prev=state
		if race.mode==race.Mode.RUN:
			# Steer the same analogue input used by a gamepad. Never set
			# distance, score, location, speed or track time directly.
			var target:=.0
			for k in range(r._next,r.markers.size()):
				if r.markers[k].kind!=Route.Kind.REEF:
					target=r.markers[k].x
					break
			var direction:=clampf((target-r.across-r.velocity*.061)*1.48,-1.,1.)
			Input.action_release("move_left")
			Input.action_release("move_right")
			if absf(direction)>.01:Input.action_press("move_right" if direction>.0 else "move_left",absf(direction))
			if r.charge>=Route.PRICE and r.turbo<.049 and i-turbo>4:
				turbo=i
				tap(KEY_SPACE)
				cue("surge")
		elif race.mode==race.Mode.FINISH and result_at<0:
			result_at=i
			cue("finish")
			Input.action_release("move_right")
			Input.action_release("move_left")
		await _next()
	var run=race.track
	print("SHOW_FINISH ",result_at," time=",run.time," gates=",run.gates," collected=",run.collected," knocks=",run.knocks," team=",run.team," phase=",run.form)
	check(run.done and run.stage==2 and run.form==2 and run.gates==9 and run.knocks==0,"clean coast-to-flight run")
	check(result_at>0 and result_at<955,"score in frame")

func scenery()->void:
	if take!="windward":await rest(3.17)
	match take:
		"village":await village()
		"companions":await companions()
		"streets":await streets()
		"port":await port()
		"windward":await windward()
		_:check(false,"unknown scene")

const HOUSE:="res://scenes/interiors/pallet_town_interiors.tscn"

func clean()->void:
	var hud:Node=game.get_hud()
	if hud and hud.visible:
		hud.set_overworld_hud_visible(false)
		hud.hide()
	for card in get_nodes_in_group("place_name_card"):
		if card.visible:
			card.elapsed=-1.
			card.pending_id=""
			card.hide()

func refresh()->void:
	avatar=game.get_player()
	cam=game.get_camera_rig()

func view(p:Vector3)->void:
	cam._user_yaw=p.x
	cam._user_pitch=p.y
	cam._user_zoom=p.z

func pan(dest:Vector3,count:int,walk:=0,begin:=0,running:=false)->void:
	var from:=Vector3(cam._user_yaw,cam._user_pitch,cam._user_zoom)
	for i in count:
		if walk>0 and i==begin:
			cue("running" if running else "walk")
			Input.action_press("move_up")
			if running:Input.action_press("run")
		var t:=float(i+1)/count
		view(from.lerp(dest,lerpf(t,smoothstep(.0,1.,t),.79)))
		await _next()
		if walk>0 and i+1==mini(begin+walk,count):
			Input.action_release("move_up")
			Input.action_release("run")
			cue("stop")
	check(avatar.global_position.y>-.1,"track on ground")
	print("SHOW_POSITION ",frame," ",avatar.global_position)

func spot(p:Vector3,angles:Vector3,row:=3,side:=Vector3(-1.1,.025,.49))->void:
	avatar.global_position=p
	avatar.velocity=Vector3.ZERO
	avatar.row=row
	root.get_node("Transitions").reset_interp(avatar)
	var friend:Node3D=game.companions.get(0)
	if is_instance_valid(friend):
		friend.global_position=p+side
		root.get_node("Transitions").reset_interp(friend)
	view(angles)
	cam.snap()
	await rest(1.2)

func room(key:String)->void:
	var trn:=root.get_node("Transitions")
	while trn.busy():await process_frame
	await trn.go_to(HOUSE,key,true,.14)
	refresh()
	await rest(.91)
	check(has_group("coast_room"),key)

func village()->void:
	silent_hud=true
	await spot(Vector3(-.72,.02,5.35),Vector3(22.,-11.1,1.7))
	cue("start")
	await pan(Vector3(-11.,-1.7,-.24),96,40,54)
	await spot(Vector3(-6.94,.02,-1.28),Vector3(-19.,-11.8,1.73))
	cue("house")
	await pan(Vector3(11.,-6.8,.35),56,11,44)
	await spot(Vector3(7.21,.023,13.224),Vector3(5.,-6.63,1.32))
	cue("arch")
	await pan(Vector3(-1.,-3.5,.0),82,55,26)
	check(current_scene.scene_file_path==Tour.WORLD,"enter on cut")
	await room("player_house")
	await spot(Vector3(37.58,.023,2.74),Vector3(9.,-2.7,.8))
	cue("study")
	await pan(Vector3(-23.,-.69,.11),68,12,17)
	await room("lab")
	cue("lab")
	view(Vector3(-11.,-6.14,.29))
	cam.snap()
	await rest(.88)
	await pan(Vector3(7.,-4.76,.48),70,34,7)
	await spot(Vector3(114.55,.024,4.14),Vector3(-4.,.42,.22))
	cue("stairs")
	await pan(Vector3(-2.,-3.,.11),60,57,1)
	check(frame==432,"length village")

func companions()->void:
	view(Vector3(-13.,-4.6,.0))
	cam.snap()
	await rest(.23)
	cue("touch")
	await hold(7)
	tap(KEY_S)
	await hold(59)
	cue("watch")
	tap(KEY_I)
	await hold(42)
	tap(KEY_RIGHT)
	await hold(14)
	tap(KEY_RIGHT)
	await hold(14)
	tap(KEY_RIGHT)
	await hold(26)
	tap(KEY_Z)
	await hold(62)
	check(frame==224 and game.menu_open,"dial")

func arrive(index:int,hour:int,angle:=Vector3.INF)->void:
	var stop:Array=Tour.STOPS[index]
	await root.get_node("Transitions").go_to(Tour.WORLD,stop[4],true,.14)
	await Tour.stage(index,hour)
	refresh()
	if angle.is_finite():
		view(angle)
		cam.snap()
	await rest(2.36)
	check(game.companions.size()>0,"follower in "+stop[0])

func streets()->void:
	silent_hud=true
	await arrive(5,0,Vector3(16.,-5.1,.9))
	cue("market")
	await pan(Vector3(-19.,-4.2,-.36),50,32,8)
	await arrive(11,1,Vector3(-49.,-11.,.63))
	cue("lane")
	await pan(Vector3(-14.,-3.1,-.49),56)
	await arrive(9,1,Vector3(18.,-17.,.85))
	cue("spire")
	await pan(Vector3(41.,-23.,.54),50)
	check(frame==156,"street cut")

func port()->void:
	await arrive(8,0,Vector3(154.,-19.5,.67))
	for banner in get_nodes_in_group("place_name_card"):
		banner.elapsed=-1.
		banner.pending_id=""
		banner.hide()
	cue("dark")
	Tour.set_hour(2)
	await rest(.24)
	await pan(Vector3(184.,-21.7,.1),98,17,37)
	check(frame==98,"port cut")

func windward()->void:
	await Tour.stage(1,0)
	refresh()
	var cape:=get_first_node_in_group("coast_cape")
	for k in 625:
		if k%100==0:print("SHOW_LOAD ",k," ",cape," ",avatar.global_position)
		if cape and cape.is_decorated:break
		await process_frame
		cape=get_first_node_in_group("coast_cape")
	print("SHOW_GATE_READY ",Engine.get_process_frames()," frames since start, t=",Time.get_ticks_msec()-start_clock)
	check(cape and cape.is_decorated,"cape")
	if not cape:return
	await rest(.36)
	cue("path")
	await pan(Vector3(-90.,-1.2,.02),86,63,13)
	var sites:=get_nodes_in_group("coast_seals")
	sites.sort_custom(func(a,b):return a.slot<b.slot)
	var site:Node3D=sites[0]
	var pos:=site.global_position
	await spot(cape.point(pos.x,pos.z+1.06,.065),Vector3(.0,-2.,.0))
	avatar.face_toward(pos)
	await rest(.56)
	check(avatar._focus_npc==site,"stamp station")
	root.get_node("Debug").auto_dialog=true
	cue("token")
	await hold(3)
	tap(KEY_S)
	var pressed:=false
	while frame<136:
		if not pressed and site._done():
			cue("stamp")
			pressed=true
		await _next()
	check(pressed,"stamp")
	await spot(cape.road(65.11,.0,.072),Vector3(-86.,-1.,.18),2,Vector3(-.867,.18,-.88))
	cue("hill")
	await pan(Vector3(-73.,1.4,.59),40,34,0,true)
	await spot(cape.road(87.3,.0,.073),Vector3(-69.,-1.1,.21),2,Vector3(-.867,.12,-.88))
	cue("pavilion")
	await pan(Vector3(-45.,-.3,-.12),41)
	var cart:=get_first_node_in_group("coast_cart") as Node3D
	var point:=cart.to_global(Vector3(.12,0.,1.582))
	await spot(cape.point(point.x,point.z,.071),Vector3(rad_to_deg(cart.rotation.y),.0,.0),2,Vector3(.122,.055,1.1))
	avatar.face_toward(cart.global_position)
	await rest(.62)
	check(avatar._focus_npc==cart,"juice")
	cue("truck")
	await hold(7)
	tap(KEY_S)
	await hold(17)
	var bar:=get_first_node_in_group("coast_press")
	check(bar!=null,"press")
	if not bar:return
	tap(KEY_S)
	for k in 3:
		for test in 80:
			if bar.phase==1 and bar._timer>.142 and absf(bar._needle-bar._target)<bar._window*.59:break
			await _next()
		cue("crush")
		tap(KEY_S)
		await hold(18)
	await hold(3)
	check(bar.phase==3 and bar.count==3 and bar.score==3,"3 precise hits")
	print("SHOW_SERVE ",frame," ",bar.score)
	cue("offered")
	await hold(maxi(26,400-frame))
	tap(KEY_S)
	await rest(.79)
	_press(KEY_S,false)
	release.clear()
	check(avatar.controls_enabled,"juice complete")
	await spot(cape.point(112.09,1.92,.042),Vector3(-56.,-.1,.0),2,Vector3(-.83,.076,-.868))
	cue("album")
	tap(KEY_P)
	await hold(13)
	var finder:=get_first_node_in_group("field_camera")
	check(finder!=null,"camera")
	if not finder:return
	finder.album=out.path_join("album")
	tap(KEY_X)
	await hold(9)
	tap(KEY_V)
	await hold(9)
	tap(KEY_F)
	await hold(10)
	tap(KEY_F)
	await hold(8)
	check(finder.frame==3,"orange card")
	tap(KEY_H)
	await hold(maxi(6,475-frame))
	cue("click")
	tap(KEY_S)
	await hold(maxi(14,498-frame))
	check(frame==498 and FileAccess.file_exists(finder.last_path),"souvenir")
	tap(KEY_A)
	await rest(.65)
