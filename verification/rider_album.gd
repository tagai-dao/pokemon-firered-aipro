extends "book.gd"
## Open the actual camera on land, in the sea and on a flying mount.
## All test exports are redirected to the scratch directory.
func _run()->void:
	var args:=OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	TranslationServer.set_locale("zh_CN")
	game=root.get_node("Game")
	load("res://scripts/state/save_game.gd").enabled=false
	var guide:=load("res://scripts/coast/itinerary.gd")
	var debug:=root.get_node("Debug")
	debug.no_trainers=true
	debug.no_encounters=true
	debug.fps_on=false
	seed(1703)
	var keep:=load(guide.WORLD)
	var transit:=root.get_node("Transitions")
	for name:String in ["Lapras","Arcanine","Dragonite"]:
		if args.has("land") and name!="Arcanine":continue
		if args.has("quick") and name!="Lapras":continue
		if args.has("flight") and name!="Dragonite":continue
		var sea:=name=="Lapras"
		var spawn:="r19_start" if sea else ("r3_fork" if name=="Arcanine" else "r21_isle")
		var spec:Dictionary=game.CHECKPOINTS.route19_surf.duplicate(true)
		spec.party=[[name,54],["Squirtle",36]]
		spec.flags.append("volcano_badge")
		game._apply_checkpoint(spec)
		var avatar:=3 if sea else 1
		for choice in range(4):
			if args.has(guide.AVATARS[choice]):avatar=choice
		guide.select_avatar(avatar)
		await transit.go_to(guide.WORLD,spawn,true,.071,true)
		guide.set_hour(0)
		await create_timer(.93).timeout
		var hero:Node3D=game.get_player()
		var rig:Node3D=game.get_camera_rig()
		rig._user_yaw=163. if sea else -37.
		rig._user_pitch=-4.
		rig.snap()
		check(hero.mount_up(0) and hero.mount.uses_model(),name+" mounted")
		if not hero.mount:break
		if sea or name=="Arcanine":
			hero.debug_move=Vector2.DOWN if sea else Vector2.RIGHT
			for j in 132:
				await create_timer(.05).timeout
				if (sea and hero.global_position.z>170.) or (not sea and j>14):break
			if sea:check(hero.mount.water_contact(),"sea contact")
		else:
			await create_timer(1.35).timeout
			check(hero.mount.air,"takeoff")
			check(is_instance_valid(hero.mount._coast_flight),"detailed flight")
		hero.debug_move=Vector2.ZERO
		await create_timer(.35).timeout
		if not args.has("quick"):await _wheel(hero,rig,name)
		var before:=hero.global_position
		var mask:int=hero.collision_mask
		var old_fov:float=rig.camera.fov
		var slot:int=hero.riding_slot()
		var mount:Node3D=hero.mount
		var anchor:Vector3=hero._model_visual.global_position
		var original:=Transform3D(hero._model_visual.global_transform)
		var angle:float=mount.rider_facing().y
		_contacts(hero,mount,name)
		if args.has("metrics"):_measure(hero,mount,name)
		var watch:=get_first_node_in_group("wrist_launcher")
		var test:=InputEventKey.new()
		test.keycode=KEY_P
		test.physical_keycode=KEY_P
		test.pressed=true
		print("ELIGIBLE ",name," photo=",test.is_action_pressed("photo")," launcher=",watch,
			" can=",watch._ride_portrait()," available=",watch._available(true)," busy=",game.is_busy(),
			" hud=",watch._field._ow_hud_hidden," pause=",watch._field.pause_menu.can_open(),
			" scene=",game.night_prologue_active()," controls=",hero.controls_enabled," dlg=",watch._field._dlg_hidden)
		if name=="Arcanine":await pad(JOY_BUTTON_LEFT_STICK)
		else:await key(KEY_P)
		var shot:=get_first_node_in_group("field_camera")
		if not shot:
			check(false,name+" portrait opened")
			break
		shot.album=out.path_join("export")
		check(shot._mounted and shot._pet==mount and shot.focus==0 and paused,"seated subject")
		check(mount.find_child("TravellingPad",true,false)!=null,"fitted gear")
		await snap(name+"-compose")
		if args.has("fit"):
			shot.clean=true
			var heading:Vector3=mount.rider_facing()
			var face:=atan2(heading.x,heading.z)
			shot._distance=2.4
			shot.looking=false
			shot._center=actor_hips(hero)
			for j in 5:
				shot._yaw=face+[PI*.5,-PI*.5,0.,PI,.747][j]
				shot._rise=[.132,.227,.22,.18,1.154][j]
				shot._dirty=true
				await process_frame
				await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(out.path_join("%s-fit-%d.png"%[name,j]))
			shot.clean=false
			shot._reset()
		print("SADDLE ",name," origin=",before," body=",anchor," framing=",shot._subjects," height=",shot._height," dist=",shot._distance)
		await key(KEY_V)
		await key(KEY_V)
		await key(KEY_H)
		await snap(name+"-wave")
		if name=="Dragonite" and args.has("angles") and mount._coast_flight:
			shot._flying=null
			await _angles(shot,mount._coast_flight)
			shot._flying=mount._coast_flight
			shot.looking=true
			shot.pose=2
		await key(KEY_SPACE)
		await key(KEY_SPACE)
		check(shot.focus==2 and shot.pose==2 and shot.looking,"focus and wave")
		await key(KEY_R)
		await key(KEY_X)
		check(not shot.looking and shot.focus==0 and shot.pose==0,"reset and turn")
		await key(KEY_X)
		await key(KEY_F)
		await key(KEY_ENTER)
		for f in 36:
			await process_frame
			if not shot.exposing:break
		check(preload("compact.gd").exported(self,shot.last_path,out,"rider"+str(slot)),name+" png")
		check(hero._model_visual.global_position.distance_to(anchor)<.001 and absf(angle-mount.rider_facing().y)<.001,"seat remains anchored")
		shot.close()
		check(hero._model_visual.global_transform.is_equal_approx(original),"rider restored")
		check(not paused and not game.menu_open and is_equal_approx(old_fov,rig.camera.fov),"camera restored")
		check(mask==hero.collision_mask and hero.mount==mount and hero.riding_slot()==slot and before.distance_to(hero.global_position)<.001,name+" ride intact")
		hero.debug_move=Vector2.DOWN if sea else Vector2.RIGHT
		await create_timer(.67).timeout
		hero.debug_move=Vector2.ZERO
		check(hero.global_position.distance_to(before)>.83 and hero.controls_enabled,name+" resume")
		hero.stow_mount()
		await create_timer(.16).timeout
	for kind in ["AudioStreamPlayer","AudioStreamPlayer2D","AudioStreamPlayer3D"]:
		for node in root.find_children("*",kind,true,false):node.stop()
	root.get_node("Audio").stop_music(.05)
	root.get_node("Audio").set_ambience("",.05)
	await create_timer(.5).timeout
	keep=null
	print("COAST_SADDLE_DONE failures=",errors)
	await preload("compact.gd").settle(self)
	quit(errors)

func _wheel(hero:Node3D,rig:Node3D,label:String)->void:
	var old:=Vector3(rig._user_yaw,rig._user_pitch,rig._user_zoom)
	for direction in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		rig._user_zoom=0.
		var wheel:=InputEventMouseButton.new()
		wheel.pressed=true
		wheel.button_index=direction
		wheel.factor=2.
		rig._unhandled_input(wheel)
		rig._user_pitch=-23. if direction==MOUSE_BUTTON_WHEEL_UP else 8.
		await create_timer(.723).timeout
		var range_m:float=rig.camera.global_position.distance_to(hero.global_position)
		var clearance:float=rig.camera.global_position.y-hero.global_position.y
		print("MOUNT LENS ",label," yaw=",rig._user_yaw," zoom=",rig._user_zoom," range=",range_m," clear=",clearance)
		if direction==MOUSE_BUTTON_WHEEL_UP:
			check(rig._user_zoom < -1. and range_m<6. and (clearance>.15 or hero.is_flying()),label+" close shot")
		else:
			check(rig._user_zoom > 1. and range_m>6.,label+" wide shot")
	rig._user_yaw=old.x
	rig._user_pitch=old.y
	rig._user_zoom=old.z
	rig.snap()
	await create_timer(.63).timeout

func _contacts(hero:Node3D,mount:Node3D,label:String)->void:
	var skeleton:=hero._model_visual.find_child("Skeleton3D",true,false) as Skeleton3D
	var pad:Node3D=mount.gear
	if not is_instance_valid(skeleton) or not is_instance_valid(pad):
		check(false,label+" fit")
		return
	var worst:=0.
	for side in ["L","R"]:
		var axis:=Vector3(1. if side=="L" else -1.,1.,1.)
		for hand in [true,false]:
			var id:=skeleton.find_bone(side+("Hand" if hand else "Foot"))
			var world:=skeleton.global_transform*skeleton.get_bone_global_pose(id).origin
			var target:Vector3=(mount.grip+Vector3(0.,.041,-.057)) if hand else (mount.rest+Vector3(.016,.022,-.023))
			worst=maxf(worst,world.distance_to(pad.to_global(axis*target)))
	print("BRACE ",label," limb endpoint error=",worst)
	check(worst<.055,label+" aligned wrists and ankles")


func actor_hips(hero:Node3D)->Vector3:
	var rig:=hero._model_visual.find_child("Skeleton3D",true,false) as Skeleton3D
	return rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Hips")).origin

func _angles(shot:Control,rig:Node3D)->void:
	var original:float=shot._yaw
	shot.pose=0
	shot._set_expression()
	shot._distance=6.12
	shot.clean=true
	shot.looking=false
	var center:Vector3=shot._hero.global_position+Vector3.UP*1.041-Vector3.BACK*.22
	for i in 4:
		var phase:=TAU*.25*i
		rig.fly(.98+phase/TAU,phase,.0,.0)
		if i==1:
			for n in [rig.WAIST,rig.HEAD,rig.NECK]+rig.LEFT+rig.RIGHT+rig.TAIL:
				print("RIG ",n," ",rig.point(rig.idx[n]))
		for j in 4:
			shot._yaw=[.153,PI*.5,PI,.433][j]
			shot._rise=[.118,.0,1.273,-.399][j]
			shot._center=center
			shot._dirty=true
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("test-%d-%d.png"%[i,j]))
	shot._yaw=original
	shot._dirty=true

func _measure(actor:Node3D,mount:Node3D,label:String)->void:
	var s:=actor._model_visual.find_child("Skeleton3D",true,false) as Skeleton3D
	var frame:Node3D=mount._dragon if mount._dragon else mount._model_visual
	var unit:=frame.global_transform.orthonormalized().affine_inverse()
	if not s:return
	print("SEAT ",label," frame=",frame.global_position," scale=",frame.scale)
	for j in ["Hips","Spine2","Head","LHand","LThigh","LLeg","LFoot","RHand","RFoot"]:
		var bone:=s.find_bone(j)
		if bone<0:continue
		var vec:=unit*(s.global_transform*s.get_bone_global_pose(bone).origin)
		print("CONTACT ",label," ",j," ",vec.snapped(Vector3.ONE*.001))
	if not OS.get_cmdline_user_args().has("shell"):return
	var records:=[]
	for part:MeshInstance3D in frame.find_children("*","MeshInstance3D",true,false):
		if not part.skin or not part.is_visible_in_tree():continue
		var pose:=part.bake_mesh_from_current_skeleton_pose()
		if not pose:continue
		for sid in pose.get_surface_count():
			var arrays:=pose.surface_get_arrays(sid)
			var points:=PackedFloat32Array()
			var xf:=unit*part.global_transform
			for point:Vector3 in arrays[Mesh.ARRAY_VERTEX]:
				var hit:=xf*point
				points.append_array(PackedFloat32Array([hit.x,hit.y,hit.z]))
			var ids:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
			records.append([part.name,points,ids])
	var file:=FileAccess.open(out.path_join(label+"-surface.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(records))
	file.close()
