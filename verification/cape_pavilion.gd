extends "live_world.gd"
## Exercise the walkable openings using the player controller and actual field camera.
var hero:CharacterBody3D
var rig:Node3D
var pavilion:MeshInstance3D
var center:Vector3
var samples:=0
var faded:=0
var worst:=0.

func _run()->void:
	_boot()
	DirAccess.make_dir_recursive_absolute(out)
	await motion.go_to(WORLD,"cape_gate",true,.106,true)
	_time(22 if args.has("night") else 12)
	current_scene.get_node("TimeOfDay").apply_period("night" if args.has("night") else "midday",0.)
	await create_timer(2.36).timeout
	var cape:=get_first_node_in_group("coast_cape")
	hero=game.get_player()
	rig=game.get_camera_rig()
	center=cape.point(cape.PAVILION.x,cape.PAVILION.y)
	for mesh:MeshInstance3D in cape.find_children("*","MeshInstance3D",true,false):
		if mesh.mesh==cape.kits.get_mesh("listening_pavilion"):
			pavilion=mesh
			break
	if not check(is_instance_valid(pavilion),"missing pavilion"):
		await _end()
		return
	for side in 4:
		var away:=Vector3.BACK.rotated(Vector3.UP,side*PI*.5)
		var start:=center+away*4.6
		start.y=cape.surface(start.x,start.z)+.08
		hero.global_position=start
		hero.velocity=Vector3.ZERO
		hero.reset_physics_interpolation()
		_set_view(side*90.,0.)
		rig.snap()
		await create_timer(.54).timeout
		if side==0:await _photo("approach")
		Input.action_press("move_up")
		for i in 170:
			await physics_frame
			_sample()
			if (hero.global_position-center).dot(away)<.15:break
		Input.action_release("move_up")
		await create_timer(.42).timeout
		_sample()
		print("PAVILION center ",side," ",hero.global_position-center," faded=",faded)
		check(hero.global_position.distance_to(center)<.65,"enter "+str(side))
		if side==0:
			await _photo("inside")
			for turn in 8:
				_set_view(turn*45.,43.)
				await create_timer(.34).timeout
				_sample()
				var eye:Vector3=rig.camera.global_position-center
				print("PAVILION orbit ",turn," ",eye)
				check(eye.y<2.62 and eye.y>.25,"camera below beams "+str(turn))
				if turn==2:await _photo("orbit")
			_set_view(0.,.0)
			await create_timer(.37).timeout
		Input.action_press("move_up")
		for i in 170:
			await physics_frame
			_sample()
			if (hero.global_position-center).dot(away)<-4.25:break
		Input.action_release("move_up")
		await create_timer(.37).timeout
		print("PAVILION exit ",side," ",hero.global_position-center)
		check((hero.global_position-center).dot(away)<-4.,"exit "+str(side))
		if side==0:
			_set_view(180.,.0)
			await create_timer(.42).timeout
			await _photo("exit")
	check(faded==0,"pavilion faded")
	print("PAVILION samples=",samples," faded=",faded," worst=",worst)
	print("PAVILION_DONE failures=",errors)
	await _end()

func _set_view(yaw:float,pitch:float)->void:
	rig._user_yaw=wrapf(yaw-rig._yaw_off,-180.,180.)
	rig._user_pitch=pitch

func _sample()->void:
	samples+=1
	var amount:=pavilion.transparency
	var mat:=pavilion.material_override as BaseMaterial3D
	if mat:amount=maxf(amount,1.-mat.albedo_color.a)
	if not pavilion.is_visible_in_tree() or pavilion.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:amount=1.
	if amount>.001:faded+=1
	worst=maxf(worst,amount)

func _photo(key:String)->void:
	var cape:=get_first_node_in_group("coast_cape")
	var eye:Vector3=rig.camera.global_position
	var floor_y:float=cape.surface(eye.x,eye.z)
	check(eye.y>floor_y+.45,"camera cleared terrain "+key)
	print("VIEW ",key," eye=",eye," floor=",floor_y," height=",eye.y-floor_y," at=",hero.global_position," axes=",rig.camera.global_rotation_degrees)
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(out.path_join(key+".png"))==OK,"capture "+key)
