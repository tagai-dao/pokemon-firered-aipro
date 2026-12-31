extends SceneTree
## Native integration and terrain tests for the east passage. Starts in a
## throwaway session. No clock or inventory changes are saved.
var out: String
var game: Node
var player: Node3D
var rig: Node3D
var cape: Node
var clock_node: Node
var failed := 0
var args: PackedStringArray

func _initialize() -> void:
	preload("compact.gd").configure(root)
	call_deferred("_run")

func _expect(ok:bool,info:String)->void:
	if not ok:failed+=1
	print("COAST_CAPE ", "PASS " if ok else "FAIL ",info)


func _run()->void:
	args=OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	game=root.get_node("Game")
	clock_node=root.get_node("Clock")
	root.get_node("Debug").no_encounters=true
	var preview:Node=load("res://scripts/aipro_preview.gd").new()
	root.add_child(preview)
	seed(1703)
	await preview._run("coast")
	await create_timer(2.43).timeout
	player=game.get_player()
	rig=game.get_camera_rig()
	player.global_position=Vector3(14.17,.065,-2.)
	player.row=2
	rig._user_yaw=-90.
	rig.snap()
	for attempt in 400:
		cape=get_first_node_in_group("coast_cape")
		if cape and cape.is_decorated:break
		await process_frame
	if not cape or not cape.is_decorated:
		_expect(false,"timeout")
		quit(2)
		return
	if args.has("walk"):
		var pal:Node3D=game.companions.get(0)
		if is_instance_valid(pal):
			pal.global_position=player.global_position+Vector3(-.877,.076,-.924)
			pal.reset_physics_interpolation()
	_expect(cape._surf.stream.loop and cape._leaves.stream.loop,"ambient loops loaded")
	_expect(get_nodes_in_group("coast_seals").size()==3,"3 seal stations")
	await create_timer(1.256).timeout
	await _shot("entrance")
	var after:=false
	Input.action_press("move_up")
	for n in 277:
		if player.global_position.x>31.:
			after=true
			break
		await process_frame
	Input.action_release("move_up")
	print("COAST_CROSS ",player.global_position," ",game.event_zone(player))
	_expect(after and game.event_zone(player)=="windward_cape","walk through moon gate")
	await _shot("elm")
	if args.has("walk"):await _walk()
	if args.has("stamps"):await _press()
	if args.has("photo"):await _camera()
	if args.has("juice"):await _bar()
	if args.has("views"):
		var angles:Dictionary={
			"gate":[18.3,-90.,0.],"glade":[36.7,-88.,-5.],"glimpse":[52.7,-84.,-3.],
			"crest":[65.11,-82.,1.],"edge":[72.73,-90.,2.8],"blossom":[83.23,-70.,2.82],
			"pavilion":[87.3,-53.,.1],"canopy":[93.,-36.,-6.2],"jetty":[111.,-86.,.0],"pier":[116.,-69.,.0],"return":[49.83,94.,2.7]}
		for label in angles:
			var pt:Array=angles[label]
			await _jump(cape.road(pt[0],.0,.062),pt[1],pt[2])
			await _shot(label)
		clock_node.set_time(0,18,16)
		await _jump(cape.road(68.,.0,.039),-87.,.0)
		await _shot("sunset")
	_expect(not load("res://scripts/state/save_game.gd").enabled,"no save writes")
	print("COAST_CAPE_DONE failures=",failed)
	# Stop ongoing loops before tearing down the test process. The dummy
	# mixer needs time to release playback handles on its own thread.
	var audio:=root.get_node("Audio")
	audio.stop_music(.09)
	audio.set_ambience("",.09)
	await create_timer(.977).timeout
	quit(int(failed>0))


func _jump(at: Vector3,angle:float,pitch:float=.0)->void:
	player.global_position=at
	player.reset_physics_interpolation()
	player.row=2 if angle<0. else 1
	rig._user_yaw=angle
	rig._user_pitch=pitch
	var friend:Node3D=game.companions.get(0)
	if friend:
		var loc:=at+Vector3(-.83,1.,-.868)
		loc.y=cape.surface(loc.x,loc.z)+.03
		friend.global_position=loc
		friend.reset_physics_interpolation()
	rig.snap()
	await create_timer(.736).timeout

func _shot(label:String)->void:
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	_expect(image.save_png(out.path_join(label+".png"))==OK,label+"   "+str(player.global_position)+" primitives="+str(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))+" calls="+str(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))))

func _walk()->void:
	var peak:=0.
	var max_gap:=.0
	var worst:=.0
	var bad:=Vector3.ZERO
	var distant:=Vector3.ZERO
	var owner_pos:=Vector3.ZERO
	var far_act:=-1
	Input.action_press("run")
	for dir in [1.,-1.]:
		rig._user_yaw=-90.*dir
		for frame in 1680:
			var p:=player.global_position
			peak=maxf(peak,p.y)
			if (dir>0 and p.x>=115.) or (dir<0 and p.x<=14.):break
			var lateral:float=(cape.middle(p.x+dir*1.34)-p.z)*dir
			var target:=Vector2(clampf(lateral*.91,-1.,1.),-1.).normalized()
			Input.action_press("move_up",-target.y)
			Input.action_release("move_left")
			Input.action_release("move_right")
			Input.action_press("move_right" if target.x>0 else "move_left",absf(target.x))
			if args.has("moving") and frame in [31,98,152,247]:
				await _shot("pace"+str(dir)+"_"+str(frame))
			if p.x>24.:
				if absf(p.y-cape.surface(p.x,p.z))>worst:
					worst=absf(p.y-cape.surface(p.x,p.z))
					bad=p
			if is_instance_valid(game.companions.get(0)):
				if (frame%26==0 or (dir<0 and p.x<42. and frame%6==0)) and args.has("trace"):
					var buddy:Node=game.companions[0]
					print("BUDDY ",p.snapped(Vector3.ONE*.1)," ",buddy.global_position.snapped(Vector3.ONE*.1)," ",buddy.velocity.snapped(Vector3.ONE*.1)," ",buddy.is_on_wall()," ",buddy.is_on_floor()," ",buddy._trail_lead()," mode=",buddy.mode," act=",buddy.act," hop=",buddy.hopping," c=",buddy.get_slide_collision_count()," pf=",player.trail_point(buddy._trail_lead()).snapped(Vector3.ONE*.1))
				if p.distance_to(game.companions[0].global_position)>max_gap:
					max_gap=p.distance_to(game.companions[0].global_position)
					distant=game.companions[0].global_position
					owner_pos=p
					far_act=int(game.companions[0].act)
			await process_frame
		for act in ["move_up","move_left","move_right"]:Input.action_release(act)
		_expect((player.global_position.x>=114.92 if dir>0 else player.global_position.x<=14.1),"round trip "+str(player.global_position))
		if dir>0:
			_expect(cape._surf.playing and cape._surf.volume_linear>.36,"surf audible at point")
			await _shot("arrived")
	Input.action_release("run")
	print("COAST_PATH top=",peak," worst=",worst," at ",bad," follower=",max_gap," at ",distant," from ",owner_pos," act=",far_act)
	_expect(max_gap<4.4,"partner keeps pace")
	_expect(peak>6.96 and worst<.346,"terrain follows slopes")
	_expect(game.event_zone(player)=="pallet_town","returned to town")

func _key(code:Key)->void:
	for held in [true,false]:
		var e:=InputEventKey.new()
		e.keycode=code
		e.physical_keycode=code
		e.pressed=held
		Input.parse_input_event(e)
		await process_frame

func _press()->void:
	root.get_node("Debug").auto_dialog=true
	var sites:=get_nodes_in_group("coast_seals")
	sites.sort_custom(func(a,b):return a.slot<b.slot)
	for n in [0,0,1,2]:
		var site:Node3D=sites[n]
		var pos:=site.global_position
		await _jump(cape.point(pos.x,pos.z+1.06,.065),0.)
		player.face_toward(pos)
		await create_timer(.664).timeout
		_expect(player._focus_npc==site,"focus "+site.name)
		if player._focus_npc!=site:
			await _shot("misfocus"+str(n))
			continue
		await _key(KEY_S)
		await create_timer(.268).timeout
		_expect(game.talking,"read seal "+site.name)
		if not FileAccess.file_exists(out.path_join("inscription"+str(n)+".png")):await _shot("inscription"+str(n))
		for wait in 168:
			if not game.talking:break
			await process_frame
		_expect(site.progress()==n+1 and site._done(),"imprint %s = %d"%[site.name,site.progress()])
		_expect(not game.talking and player.controls_enabled,"back to trail")
		await create_timer(.751).timeout
		if args.has("guide") and not args.has("en"):
			var active:=get_first_node_in_group("guide_caption")
			if n>0:
				_expect(active and active.key==("pavilion" if n==1 else "finish"),"spoken clue "+str(n))
			_expect(get_nodes_in_group("guide_caption").size()<=1,"no overlapping instructions")
		await _shot("mark"+str(n))
	await _jump(Vector3(13.,.037,-2.),-90.)
	await _jump(cape.road(35.,0.,.06),-90.)
	_expect(game.event_zone(player)=="windward_cape" and sites[0].progress()==3,"return, marks retained")

func _tap(at:Vector2)->void:
	for held in [true,false]:
		var ev:=InputEventScreenTouch.new()
		ev.index=1
		ev.pressed=held
		ev.position=at
		root.push_input(ev,true)
		await process_frame


func _camera()->void:
	var launcher:=get_first_node_in_group("wrist_launcher")
	await _jump(cape.road(71.,0.,.04),-88.,.0)
	await create_timer(.624).timeout
	if args.has("guide"):
		# The final seal is downhill. The companion can still be returning
		# from it after the test's jump back up to the camera mark. Use
		# the normal call action before asking for a two-subject portrait.
		var pal:Node3D=game.companions.get(0)
		if not is_instance_valid(pal) or pal.global_position.distance_to(player.global_position)>2.7:
			await _key(KEY_Z)
		var gap:=INF
		for tick in 200:
			pal=game.companions.get(0)
			if is_instance_valid(pal) and pal.is_visible_in_tree():
				gap=pal.global_position.distance_to(player.global_position)
				if gap<1.55 and not pal.hopping:break
			await process_frame
		print("PHOTO_DISTANCE ",gap)
		_expect(gap<2.7,"partner reached camera mark")
		# The exploration rig eases into a two-shot when the buddy comes
		# within reach. Take the reference once that motion has settled.
		await create_timer(1.35).timeout
		var lens:=root.get_camera_3d()
		var last:=lens.global_position
		var steady:=0
		for sample in 120:
			await process_frame
			steady=steady+1 if lens.global_position.distance_to(last)<.003 else 0
			last=lens.global_position
			if steady>=8:break
		_expect(steady>=8,"stationary exploration lens")
	if args.has("en"):
		TranslationServer.set_locale("en")
	var eye:=root.get_camera_3d()
	var before:Transform3D=eye.global_transform
	var hero_at:=player.global_position
	var impressions:int=get_nodes_in_group("coast_seals")[0].progress()
	await _key(KEY_P)
	await create_timer(.465).timeout
	var finder:=get_first_node_in_group("field_camera")
	_expect(is_instance_valid(finder) and paused and game.menu_open and not player.controls_enabled,"P opens camera")
	if not is_instance_valid(finder):return
	finder.album=out.path_join("album")
	_expect(finder.unlocked==(impressions==3) and finder.frame==(2 if impressions==3 else 0),"third frame needs all three seals")
	if args.has("guide"):
		_expect(is_instance_valid(finder._pet),"photo includes companion")
	await _shot("camera")
	if args.has("guide"):
		var narr:=get_first_node_in_group("guide_caption")
		if args.has("en"):_expect(not narr,"Mandarin only for Chinese")
		else:
			_expect(narr and narr.key=="frame" and narr._talk.playing,"frame narration")
			await _key(KEY_S)
			await RenderingServer.frame_post_draw
			_expect(not narr or not narr.visible,"caption masked for shutter")
			for frame in 24:
				if not finder.exposing:break
				await process_frame
			_expect(preload("compact.gd").exported(self,finder.last_path,out,"narration"),"photo during narration")
	await _key(KEY_X)
	_expect(finder.looking,"look at lens")
	if args.has("guide") and is_instance_valid(finder._pet):
		await RenderingServer.frame_post_draw
		var faces:PackedVector2Array=[]
		for subject in [1,2]:
			var point:Vector3=finder._subjects[subject]
			var pixel:=eye.unproject_position(point)
			faces.append(pixel)
			_expect(not eye.is_position_behind(point) and root.get_visible_rect().has_point(pixel),"face in picture "+str(subject))
		print("PHOTO_HEADS ",faces)
		_expect(absf(faces[0].x-faces[1].x)>root.get_visible_rect().size.x*.08,"separate portrait subjects")
	if args.has("expression"):
		var hero:Node3D=player._model_visual
		var mon:Node3D=game.companions[0]._model_visual
		_expect(hero.expression._eyes.size()>=1 and mon.expression._eyes.size()>=1,"eye calibration "+hero.expression._subject+" "+mon.expression._subject)
		print("LIDS ",hero.expression._eyes.size()," ",hero.expression._pupils.size()," ",mon.expression._eyes.size())
		await _key(KEY_H)
		if args.has("portrait"):
			await _key(KEY_SPACE)
			finder._angle=21.5
			finder._distance=2.61
			finder._vertical=.388
			finder._rise=.025
			finder._dirty=true
		for slot in [1,2,0]:
			await _key(KEY_V)
			await create_timer(.422).timeout
			_expect(finder.pose==slot,"pose "+str(slot))
			await _shot("pose"+str(slot))
		if args.has("portrait"):
			await _key(KEY_R)
			await _key(KEY_X)
		await _key(KEY_H)
	await _key(KEY_G)
	await _key(KEY_B)
	await _key(KEY_E)
	await _key(KEY_LEFT)
	await _shot("grid")
	await _key(KEY_H)
	_expect(finder.clean and finder.show_grid,"clean preview")
	await _shot("still")
	await _key(KEY_H)
	var frames:=[]
	for i in (3 if impressions==3 else 2):
		if finder._shallow:await _key(KEY_B)
		frames.append(finder.frame)
		await create_timer(.51).timeout
		finder.last_path=""
		if i==1:await _tap(Vector2(640,642))
		else:await _key(KEY_S)
		for n in 29:
			if not finder.exposing:break
			await process_frame
		_expect(preload("compact.gd").exported(self,finder.last_path,out+"/album/","frame"+str(finder.frame)),"verified shutter frame "+str(finder.frame))
		if not OS.has_feature("web") and not finder.last_path.is_empty():
			var snap:=Image.load_from_file(finder.last_path)
			if snap:
				_expect(snap.get_size()==Vector2i(root.get_texture().get_size()),"stored resolution "+str(snap.get_size()))
				snap.save_png(out.path_join("frame"+str(finder.frame)+".png"))
		await _key(KEY_F)
		_expect(finder.frame!=2 or impressions==3,"frame lock")
	_expect(frames.size()==(3 if impressions==3 else 2) and finder.frame==frames[0],"cycle")
	# Also sample in the leave signal, before the running camera has a
	# chance to follow a moving subject again.
	var saved:Dictionary=finder._original.duplicate()
	var restored:=[]
	finder.leave.connect(func():
		restored.append(eye.transform.is_equal_approx(saved.lens) and rig.transform.is_equal_approx(saved.body) and
				is_equal_approx(eye.fov,saved.fov) and is_equal_approx(eye.near,saved.near) and eye.keep_aspect==saved.keep),
		CONNECT_ONE_SHOT)
	await _key(KEY_A)
	_expect(restored==[true],"camera body and optics restored on close")
	await create_timer(.27).timeout
	_expect(not paused and not game.menu_open and player.controls_enabled and game.get_hud().visible,"restored input and HUD")
	print("PHOTO_RESTORED same=",root.get_camera_3d()==eye," camera_delta=",eye.global_position.distance_to(before.origin)," player_delta=",player.global_position.distance_to(hero_at))
	_expect(root.get_camera_3d()==eye and eye.global_position.distance_to(before.origin)<.075 and player.global_position.distance_to(hero_at)<.005,"field lens restored")
	await _shot("closed")
	await _key(KEY_I)
	await create_timer(.67).timeout
	_expect(is_instance_valid(launcher.dial),"watch launch")
	if not is_instance_valid(launcher.dial):return
	await _shot("wrist")
	await _key(KEY_P)
	await create_timer(.427).timeout
	finder=get_first_node_in_group("field_camera")
	_expect(is_instance_valid(finder),"camera from wrist")
	if not is_instance_valid(finder):return
	finder.album=out.path_join("album")
	await _tap(Vector2(987,631))
	await _shot("fromwatch")
	await _key(KEY_ESCAPE)
	await create_timer(.696).timeout
	_expect(not paused and is_instance_valid(launcher.dial) and not is_instance_valid(finder),"restore wrist")
	await _key(KEY_I)
	await create_timer(.349).timeout
	_expect(not game.menu_open and player.controls_enabled and get_nodes_in_group("field_camera").is_empty(),"walking after closing watch")

func _bar()->void:
	var cart:=get_first_node_in_group("coast_cart") as Node3D
	_expect(cart!=null,"cart loaded")
	if not cart:return
	await _jump(cape.point(109.83,1.42,.074),-57.,-2.)
	await _shot("stroll")
	var point:=cart.to_global(Vector3(.12,0.,1.582))
	await _jump(cape.point(point.x,point.z,.071),rad_to_deg(cart.rotation.y),.0)
	player.face_toward(cart.global_position)
	await create_timer(.627).timeout
	await _shot("approach")
	_expect(player._focus_npc==cart,"focus bar")
	if player._focus_npc!=cart:return
	var main:=root.get_camera_3d()
	var wallet:int=game.money if "money" in game else 0
	for slot in [-1,0,2,1]:
		# The dialogue guard uses wall time, even when the test runs faster
		# than real time under --fixed-fps.
		if slot>=0:
			var ready_at:=Time.get_ticks_msec()+277
			while Time.get_ticks_msec()<ready_at:await process_frame
		print("CART_FOCUS ",player._focus_npc," ",game.is_busy())
		await _key(KEY_S)
		await create_timer(.573).timeout
		var bar:=get_first_node_in_group("coast_press")
		_expect(bar and game.talking and game.menu_open and not player.controls_enabled,"open juice cart "+str(slot))
		if not bar:return
		if slot==-1:
			await _shot("menu")
			await _key(KEY_A)
			await create_timer(.58).timeout
			_expect(player.controls_enabled and not game.menu_open and root.get_camera_3d()==main and player.visible,"cancel, camera restored")
			_expect(not game.flags.get("coast_juice_0",false),"nothing on cancel")
			continue
		if slot==2:await _key(KEY_LEFT)
		elif slot==1:await _tap(Vector2(1134,310))
		_expect(bar.flavour==slot,"choose flavor "+str(slot))
		for i in 3:
			_expect(cart._emblems[i].visible==(slot==i) and not cart._leaves[i].visible,"choice badge "+str(i))
		await _key(KEY_S)
		for j in 3:
			for wait in 160:
				if bar.phase==1 and bar._timer>.142 and (slot==2 or absf(bar._needle-bar._target)<bar._window*.62):break
				await process_frame
			if slot==0 and j==0:await _shot("sweet_spot")
			if slot==1:await _tap(Vector2(993,542))
			else:await _key(KEY_S)
			await create_timer(.19).timeout
			_expect(bar.phase==2 and cart.stream.visible and cart.spindle.position.y<-.06,"press "+str(j))
			_expect(cart._splash.visible and cart._half.scale.y<.6 and cart._ice.visible,"splash and ice")
			if slot==0 and j==1:await _shot("flow")
			await create_timer(.553).timeout
		await create_timer(.95).timeout
		_expect(bar.phase==3 and bar.count==3 and game.flags.get("coast_juice_"+str(slot),false),"drink served "+str(slot))
		_expect(bar.score==(0 if slot==2 else 3),"rating "+str(bar.score))
		_expect(cart._leaves[slot].visible and cart.garnish.visible,"served garnish")
		_expect(cart.tumbler.position.distance_to(cart.TILE)<.0001 and not cart.stream.visible,"glass rests on tray")
		_expect(cart._ice.visible and cart._foam.visible and not cart._splash.visible,"chilled drink")
		await _shot("served"+str(slot))
		if slot==1:await _tap(bar.INSPECT)
		else:await _key(KEY_H)
		await create_timer(.559).timeout
		_expect(bar.inspecting and bar._landed and bar._poured,"close-up and tray")
		if slot==1:
			var screen:=InputEventScreenTouch.new()
			screen.index=2
			screen.position=Vector2(392,302)
			screen.pressed=true
			root.push_input(screen,true)
			var drag:=InputEventScreenDrag.new()
			drag.index=2
			drag.position=Vector2(589,174)
			root.push_input(drag,true)
			var up:=screen.duplicate() as InputEventScreenTouch
			up.pressed=false
			up.position=drag.position
			root.push_input(up,true)
			await create_timer(.336).timeout
			_expect(bar.inspecting and bar._look.x<.0 and bar._look.y>.73,"iced drink orbit")
		await _shot("admire"+str(slot))
		if slot==1:await _tap(Vector2(519,507))
		else:await _key(KEY_H)
		_expect(not bar.inspecting,"back to rating")
		await _key(KEY_S)
		await create_timer(.531).timeout
		_expect(player.controls_enabled and not game.menu_open and player.visible and root.get_camera_3d()==main,"return to town")
		_expect(cart.tumbler.position.length()<.0001 and not cart._leaves[slot].visible and not cart.garnish.visible and not cart._foam.visible and not cart.liquid.visible,"empty cup")
	_expect(not "money" in game or game.money==wallet,"no purchase")
	await _jump(cape.point(110.13,1.49,.042),-56.,-.1)
	await _key(KEY_P)
	await create_timer(.537).timeout
	var finder:=get_first_node_in_group("field_camera")
	_expect(is_instance_valid(finder),"juice album")
	if not finder:return
	finder.album=out.path_join("album")
	await _key(KEY_X)
	await _key(KEY_V)
	for j in finder.choices.size():
		if finder.frame>=3:
			await _key(KEY_S)
			for k in 41:
				if not finder.exposing:break
				await process_frame
			var label:="reward"+str(finder.frame)
			_expect(preload("compact.gd").exported(self,finder.last_path,out,label),"saved fruit frame "+str(finder.frame))
			if not OS.has_feature("web"):
				var snap:=Image.load_from_file(finder.last_path)
				_expect(snap!=null,"read fruit frame "+str(finder.frame))
				if snap:snap.save_png(out.path_join(label+".png"))
		await _key(KEY_F)
		await create_timer(.322).timeout
	_expect(finder.choices.size()==(6 if finder.unlocked else 5),"fruit frames coexist with seal locks")
	await _key(KEY_A)
	await create_timer(.45).timeout
