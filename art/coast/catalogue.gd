extends SceneTree
## Render the actual sets to transparent catalogue photographs in the engine.
## godot --path project --resolution 288x162 --script ../art/coast/catalogue.gd -- /tmp/catalogue
func _initialize()->void:call_deferred("_shoot")

func _shoot()->void:
	var output:=OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(output)
	root.unfocusable=true
	var view:=SubViewport.new()
	view.size=Vector2i(448,448)
	view.transparent_bg=true
	view.own_world_3d=true
	view.msaa_3d=Viewport.MSAA_4X
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color.TRANSPARENT
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("ffeede")
	env.ambient_light_energy=.414
	env.tonemap_mode=Environment.TONE_MAPPER_ACES
	env.tonemap_exposure=.76
	var eye:=Camera3D.new()
	eye.projection=Camera3D.PROJECTION_ORTHOGONAL
	eye.environment=env
	view.add_child(eye)
	for dir in [Vector3(-.553,.774,1.),Vector3(1.,.599,-.54)]:
		var lamp:=DirectionalLight3D.new()
		lamp.light_energy=1.529 if dir.x<0. else .803
		lamp.light_color=Color("ffeed6") if dir.x<0. else Color("ffe9c0")
		lamp.shadow_enabled=dir.x<0.
		lamp.directional_shadow_max_distance=11.
		view.add_child(lamp)
		lamp.position=dir*2.51
		lamp.look_at(Vector3.ZERO)
	for n in range(1,19):
		var bundle:PackedScene=load("res://assets/coast/curio_%02d.glb"%n)
		var model:=bundle.instantiate() as Node3D
		view.add_child(model)
		var box:=AABB()
		for part:MeshInstance3D in load("res://scripts/world/props.gd").meshes(model):
			var local:=part.global_transform*part.get_aabb()
			box=box.merge(local)
			var ink:=ShaderMaterial.new()
			ink.shader=load("res://shaders/coast_study.gdshader")
			ink.set_shader_parameter("warmth",.15)
			ink.set_shader_parameter("guide",Vector3.DOWN*50)
			if String(part.name).begins_with("Illustrations"):
				ink.set_shader_parameter("folio",true)
				ink.set_shader_parameter("pages",load("res://assets/coast/folio.png"))
			part.material_override=ink
			part.lod_bias=6.
		var aim:=box.get_center()
		var focus:=Vector3(.413 if n%2 else -.318,.445,1.)
		if n in [2,7,8,10,13,17]:focus.y=.681
		if n==12:focus.x=-.496
		eye.size=maxf(box.size.x+box.size.z*.167,box.size.y+box.size.z*.257)*1.135
		eye.position=aim+focus*3.68
		eye.look_at(aim)
		await process_frame
		await RenderingServer.frame_post_draw
		var plate:=view.get_texture().get_image()
		var area:=plate.get_used_rect()
		if area.size.x<91 or area.size.y<91:
			print("CATALOGUE_EMPTY ",n," ",area)
			quit(2)
			return
		plate.resize(224,224,Image.INTERPOLATE_LANCZOS)
		print("STUDY_ICON ",n," ",area)
		if plate.save_webp(output.path_join("item_%02d.webp"%n),true,.958)!=OK:
			quit(3)
			return
		model.free()
	view.queue_free()
	await process_frame
	print("CATALOGUE_DONE")
	quit()
