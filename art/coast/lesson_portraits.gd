extends "../../verification/close_check.gd"
## Render the teacher and the opposing trainer HUD portraits from game rigs.
## Pass "cast" to render every supporting human in the near-mesh library.
## Four playable outfit portraits have their own bake in style_portraits.gd.
func _run()->void:
	out=opts[0]
	load("res://scripts/state/save_game.gd").enabled=false
	take=true
	actor=load("res://scripts/aipro_model_visual.gd")
	_build()
	stage.size=Vector2i(524,524)
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	var ids:=["oak","blue"]
	if "cast" in opts:
		ids.clear()
		for file in DirAccess.get_files_at("res://assets/coast/detail"):
			if not file.ends_with(".res"):continue
			var key:=file.get_basename()
			if not key.is_valid_int() and not key in ["pikachu","partner_eevee","chase","elaine","green","red"]:
				ids.append(key)
		ids.sort()
	for id:String in ids:
		var pawn:=Node3D.new()
		stage.add_child(pawn)
		var sprite:=Sprite3D.new()
		pawn.add_child(sprite)
		var rig:Node3D=actor.attach(sprite,"lets_go_"+id,1.6,false,true)
		if not check(is_instance_valid(rig) and rig._model_ready,id,"actor"):
			quit(1)
			return
		pawn.rotation.y=.293 if id=="oak" else -.267
		rig._motion.in_portrait=true
		rig.pose(Vector3.BACK,&"Idle",.55)
		rig.set_process(false)
		await process_frame
		rig._close_mesh.tick(rig,1.6,1.)
		# Tall hats and swept hair are part of the silhouette. Aim at the
		# eyes, keeping the chin inside the circular HUD crop.
		var framing:Vector2={
			"oak":Vector2(.674,1.338),"brock":Vector2(.719,1.285),
			"psychic":Vector2(.773,1.192),"youngster":Vector2(.873,1.244),
			"bug_catcher":Vector2(.917,1.239),"hiker":Vector2(.841,1.286),
			"lt_surge":Vector2(.739,1.298),"juggler":Vector2(.807,1.271),
			"misty":Vector2(.844,1.279),"lance":Vector2(.79,1.292),
			"rocker":Vector2(.739,1.242),"poke_maniac":Vector2(.826,1.269)
		}.get(id,Vector2(.775,1.311))
		lens.size=framing.x
		var at:=Vector3(0.,framing.y,.0)
		lens.look_at_from_position(at+Vector3(0,.21,5.),at)
		lens.reset_physics_interpolation()
		lens.force_update_transform()
		await process_frame
		var face:=snap()
		face.save_png(out.path_join(id+".png"))
		var m:=face.get_width()*.5
		for y in face.get_height():
			for x in face.get_width():
				var c:=face.get_pixel(x,y)
				c.a*=1.-smoothstep(m-4.,m-1.,Vector2(x+.5-m,y+.5-m).length())
				face.set_pixel(x,y,c)
		face.fix_alpha_edges()
		face.resize(180,180,Image.INTERPOLATE_LANCZOS)
		face.fix_alpha_edges()
		check(face.save_webp(out.path_join(id+".webp"),true,.993)==OK and face.get_used_rect().size.y>100,id,"portrait")
		pawn.free()
		await process_frame
	print("COMPLETE faces=",ids.size()," errors=",failures)
	await preload("../../verification/compact.gd").settle(self)
	quit(failures)
