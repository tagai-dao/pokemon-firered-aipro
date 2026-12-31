extends "companions_reel.gd"
## Main story staging at an unlocked travel checkpoint. Ordinary mount,
## navigation and harbour interactions, no preview party or scenery.
var rig:Node3D
var _air_check:=false
var _watch_ticks:=0
var _closest:=INF
var _highest:=0.
var _jump:=0.
var _max_turn:=0.
var _last_camera:=Vector3.ZERO
var _last_pitch:=0.
var _occluded:=0
var _tested:=0
var _last_hit:=""

func _run()->void:
	_boot()
	root.get_node("Debug").recording=false
	process_frame.connect(_look_ahead)
	RenderingServer.frame_post_draw.connect(_take)
	for option in ["flight","ferry","port"]:
		if not option in args:continue
		var spec:Dictionary=game.CHECKPOINTS.route19_surf.duplicate(true)
		spec.party=[["Dragonite" if option=="flight" else "Lapras",54],["Squirtle",37]]
		spec.flags.append("volcano_badge")
		game._apply_checkpoint(spec)
		game.state.player_gender="green"
		game.flags[load("res://scripts/coast/travel_style.gd").FLAG]="elaine"
		var spawn:String={"flight":"r21_isle","ferry":"r19_start","port":"vm_north"}[option]
		await motion.go_to(WORLD,spawn,true,.13,true)
		visitor=game.get_player()
		rig=game.get_camera_rig()
		_time(13 if option=="flight" else (17 if option=="ferry" else 21))
		var sundial:=get_first_node_in_group("time_of_day")
		if is_instance_valid(sundial):
			var phase:String=root.get_node("Clock").period()
			sundial.apply_period(phase,0.)
			print("SUN ",option," ",phase)
		await create_timer(1.583).timeout
		await _arrival(spawn)
		if option=="port":await _port()
		else:await _ride(option)
		_recording=false
		_cue(option+"-end")
	process_frame.disconnect(_look_ahead)
	RenderingServer.frame_post_draw.disconnect(_take)
	var record:=FileAccess.open(out.path_join("moments.json"),FileAccess.WRITE)
	record.store_string(JSON.stringify(moments,"\t")+"\n")
	record.close()
	await _end()

func _orbit(start:Vector3,end:Vector3,n:int)->void:
	for i in n:
		var t:=smoothstep(0.,1.,float(i+1)/n)
		var view:=start.lerp(end,t)
		rig._user_yaw=view.x
		rig._user_pitch=view.y
		rig._user_zoom=view.z
		await process_frame

func _ride(mode:String)->void:
	var boat:=mode=="ferry"
	var view:=Vector3(163.,-4.,-.43) if boat else Vector3(-37.,-4.,-.49)
	rig._user_yaw=view.x
	rig._user_pitch=view.y
	rig._user_zoom=view.z
	rig.snap()
	await create_timer(.73).timeout
	_cue(mode)
	_recording=true
	await create_timer(.36).timeout
	if not check(visitor.mount_up(0) and visitor.mount.uses_model(),"mounted model "+mode):return
	if boat:
		visitor.debug_move=Vector2.DOWN
		await _orbit(view,Vector3(104.,-7.,-.86),96)
		visitor.debug_move=Vector2.ZERO
		await create_timer(.34).timeout
		check(visitor.mount.water_contact(),"sea contact")
	else:
		await create_timer(1.38).timeout
		if not check(visitor.mount.air,"airborne"):return
		check(is_instance_valid(visitor.mount._coast_flight),"wing detail")
		_cue("airborne")
		_air_check=true
		visitor.debug_move=Vector2.UP
		await _orbit(view,Vector3(49.,-11.,-.82),92)
		visitor.debug_move=Vector2.ZERO
		await create_timer(.59).timeout
		_air_check=false
		check(visitor.mount.air,"still airborne")
		print("WING_CHECK frames=",_watch_ticks," closest=",_closest," peak=",_highest," jump=",_jump," pitch_delta=",_max_turn," clipped=",_occluded," samples=",_tested)
		if args.has("stable"):
			check(_watch_ticks>90 and _closest>3.58,"keep the seat in view")
			check(_jump<.74 and _max_turn<6.5,"smooth turn")
			if _tested>0:check(_occluded==0,"rider silhouette within frame")

func _port()->void:
	visitor.global_position=Vector3(458.5,.06,-67.3)
	visitor.row=0
	motion.reset_interp(visitor)
	rig._user_yaw=161.
	rig._user_pitch=-20.
	rig._user_zoom=.83
	rig.snap()
	await create_timer(2.64).timeout
	var station:=get_first_node_in_group("coast_station")
	if not check(is_instance_valid(station),"pilot on pier"):return
	_recording=true
	_cue("port")
	await _orbit(Vector3(161.,-20.,.83),Vector3(180.,-20.,.07),44)
	_cue("walk")
	Input.action_press("move_up")
	for n in 273:
		if visitor._focus_npc==station:break
		await physics_frame
	Input.action_release("move_up")
	if not check(visitor._focus_npc==station,"approach telescope"):return
	await create_timer(.58).timeout
	_cue("telescope")
	await key(KEY_S)
	await create_timer(3.38).timeout
	check(is_instance_valid(get_first_node_in_group("coast_guiding")),"coast guiding")
	_recording=false
	await key(KEY_ESCAPE)
	await create_timer(1.23).timeout
	check(not game.menu_open and visitor.controls_enabled,"restore pilot controls")

func _look_ahead()->void:
	if not _air_check or not is_instance_valid(rig) or not is_instance_valid(visitor):return
	var lens:Camera3D=rig.camera
	var pitch:float=-lens.rotation_degrees.x
	var at:=rig.global_position+Vector3.UP*1.264
	var distance:=lens.global_position.distance_to(at)
	if _watch_ticks>2:
		_jump=maxf(_jump,_last_camera.distance_to(lens.global_position))
		_max_turn=maxf(_max_turn,absf(_last_pitch-pitch))
	_last_camera=lens.global_position
	_last_pitch=pitch
	_closest=minf(_closest,distance)
	_highest=maxf(_highest,pitch)
	_watch_ticks+=1
	if args.has("geometry"):
		var a:=deg_to_rad(14.7+float(rig._user_pitch))
		var back:=rig.global_basis.z*cos(a)+Vector3.UP*sin(a)
		var q:=PhysicsRayQueryParameters3D.create(at,at+back*6.438,5,[visitor.get_rid()])
		var hit:=rig.get_world_3d().direct_space_state.intersect_ray(q)
		var label:="" if hit.is_empty() else str(hit.collider.get_path())
		if label!=_last_hit:
			_last_hit=label
			var where:Vector3=Vector3.ZERO if hit.is_empty() else hit.position
			if not hit.is_empty():
				print("OCCLUDER ",_watch_ticks," ",label," pt=",where.snapped(Vector3.ONE*.01)," body=",hit.collider.global_position," layer=",hit.collider.collision_layer)
				for sub in hit.collider.get_children():
					if sub is CollisionShape3D:print("SHAPE ",sub.shape," ",sub.shape.get_debug_mesh().get_aabb()," center=",sub.global_position)
			else:print("CLEAR ",_watch_ticks)
		if _watch_ticks%8==0 or distance<3.8:
			print("TRACK ",_watch_ticks," ",at.snapped(Vector3.ONE*.01)," click=",snappedf(rig._user_yaw,.1)," reach=",snappedf(distance,.01)," pitch=",snappedf(pitch,.1)," actor=",visitor.global_position.snapped(Vector3.ONE*.01)," seat=",visitor._model_visual.global_position.snapped(Vector3.ONE*.01))
	if "bounds" in args and _watch_ticks%4==0:
		var parts:=[]
		for body:MeshInstance3D in visitor._model_visual._motion.find_children("*","MeshInstance3D",true,false):
			if body.is_visible_in_tree() and lens.cull_mask&body.layers:parts.append([body])
		if parts.is_empty():return
		var delta:Dictionary=audit._step(root,parts)
		_tested+=1
		var b:Array=Array(delta.bounds)
		var sz:=root.get_visible_rect().size
		if delta.count<124 or b.size()!=4 or b[0]<3 or b[1]<3 or b[2]>=sz.x-4 or b[3]>=sz.y-4:
			_occluded+=1
			print("RIDER_CLIP ",_watch_ticks," ",delta.count," ",delta.bounds)
