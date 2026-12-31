extends SceneTree
## Compare the actual lighting pass before and after the rotating lens.
var out:=""
var failures:=0

func _initialize() -> void:
	preload("compact.gd").configure(root)
	call_deferred("_run")

func snap(label:String)->Image:
	await process_frame
	await RenderingServer.frame_post_draw
	var photo:=root.get_texture().get_image()
	if photo.save_png(out.path_join(label+".png"))!=OK:failures+=1
	return photo

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	TranslationServer.set_locale("zh_CN")
	var game:=root.get_node("Game")
	var debug:=root.get_node("Debug")
	debug.no_encounters=true
	debug.no_trainers=true
	debug.recording=true
	debug.fps_on=false
	load("res://scripts/state/save_game.gd").enabled=false
	game._apply_checkpoint(game.CHECKPOINTS.pallet)
	seed(1703)
	var route:=load("res://scripts/coast/itinerary.gd")
	await root.get_node("Transitions").go_to(route.WORLD,"vm_north",true,.146)
	await route.stage(8,0)
	await create_timer(3.5).timeout
	game.get_hud().hide()
	for node in get_nodes_in_group("place_name_card"):node.hide()
	var tower:=get_first_node_in_group("harbour_light")
	if not is_instance_valid(tower):quit(2);return
	await snap("day")
	print("BEACON_DAY ",tower._dark," ",tower._pivot.visible)
	if tower._pivot.visible:failures+=1
	route.set_hour(2)
	await create_timer(1.6).timeout
	var eye:=root.get_camera_3d()
	print("BEACON_NIGHT ",tower._dark," ",tower._pivot.visible," ",tower._pivot.global_transform," eye=",eye.global_transform," far=",eye.far)
	if not tower._pivot.is_visible_in_tree() or tower._dark<.4:failures+=1
	tower.set_process(false)
	tower._pivot.rotation.y=PI/2.
	for entry in tower._pivot.get_children():
		if entry is MeshInstance3D:
			print("BEACON_LAMP ",entry.is_visible_in_tree()," ",entry.global_transform," ",entry.get_aabb()," ",entry.get_active_material(0)," ",entry.get_active_material(0).get_shader_parameter("strength")," ",entry.layers)
	paused=true
	var on:=await snap("east")
	tower._pivot.hide()
	var off:=await snap("off")
	var amount:=0.
	var distance:=.0
	var delta:=.0
	var center:=eye.unproject_position(tower._pivot.global_position)
	for row in range(0,on.get_height()/2,2):
		for col in range(0,on.get_width(),2):
			var value:float=(on.get_pixel(col,row)-off.get_pixel(col,row)).r
			if value>.085 and absf(float(col)-center.x)>on.get_width()*.08:
				amount+=1.
				distance=maxf(distance,absf(float(col)-center.x))
				delta=maxf(delta,value)
	print("BEACON_DELTA ",center," count=",amount," reach=",distance," peak=",delta)
	if distance<on.get_width()*.22 or amount<180.:failures+=1
	tower._pivot.show()
	for i in [0.,.22,.47,.72,.917,1.42]:
		tower._pivot.rotation.y=i
		await snap("view_%03d"%int(i*100))
	paused=false
	for kind in ["AudioStreamPlayer","AudioStreamPlayer2D","AudioStreamPlayer3D"]:
		for player in root.find_children("*",kind,true,false):player.stop()
	await create_timer(.214,true,false,true).timeout
	print("COAST_BEACON_DONE ",failures)
	await preload("compact.gd").settle(self)
	quit(int(failures>0))
