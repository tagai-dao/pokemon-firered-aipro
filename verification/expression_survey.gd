extends SceneTree
## Fixed-view expression verification. Keep the real wrist lens, materials,
## rig and idle pose. Only change the game's expression selector.
const SIZE:=381
const FIRST:=1
const LAST:=151
var failures:=0

func _initialize()->void:
	preload("compact.gd").configure(root)
	call_deferred("_run")

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	var out:=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	load("res://scripts/state/save_game.gd").enabled=false
	var dex=load("res://scripts/dex.gd")
	var names:={}
	for species in dex.all_species():
		var id:=int(dex.species(species).get("dex_no",0))
		if id>=FIRST and id<=LAST:names[id]=String(species)
	var view=load("res://scripts/coast/projection.gd").new()
	root.add_child(view)
	view.size=Vector2(218,218)
	view.pose_facing=Vector3(.17,0.,1.)
	view.set_process(false)
	var records:=[]
	var controlled:=0
	for id in range(FIRST,LAST+1):
		if not (args.has("all") or args.has(str(id))):continue
		if not names.has(id) or not view.show_model(names[id]):
			failures+=1
			continue
		for i in 180:
			if view.portrait_ready():break
			await process_frame
		if not view.portrait_ready():
			failures+=1
			continue
		view._turn=.0
		view.pose_clip=&"Idle"
		var model:Node3D=view._model
		var ex=model.expression
		for i in 7:
			view._process(1./24.)
			await process_frame
		# Capturing a real blink uses a SkeletonModifier3D on some rigs.
		# Allow its deferred update, but do not advance the walking clip.
		for animator:AnimationPlayer in model.find_children("*","AnimationPlayer",true,false):
			animator.speed_scale=0.
		var vp:SubViewport=view._stage
		vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		var cam:=vp.get_camera_3d()
		var start:=cam.global_transform
		var width:=cam.size
		var meta:={"n":id,"name":names[id],"actor":ex._subject,"eyes":ex._eyes.size(),
			"lids":ex._pupils.size(),"mouth":ex._mouths.size(),"bones":is_instance_valid(ex._facial),
			"lens":width,"rects":[]}
		if not ex._subject.is_empty():controlled+=1
		for mode in [0,2,3,-1]:
			ex.change(mode)
			await process_frame
			await RenderingServer.frame_post_draw
			var frame:=vp.get_texture().get_image()
			var box:=frame.get_used_rect()
			if frame.get_size()!=Vector2i(SIZE,SIZE) or box.size.x<4 or box.size.y<4:
				failures+=1
				print("EXPRESSION_SIZE ",id," ",frame.get_size()," ",box)
			if not cam.global_transform.is_equal_approx(start) or not is_equal_approx(cam.size,width):
				failures+=1
			meta.rects.append([box.position.x,box.position.y,box.end.x-1,box.end.y-1])
			if frame.save_png(out.path_join("face-%03d-%d.png"%[id,4 if mode<0 else mode]))!=OK:failures+=1
		for mat in ex._eyes+ex._mouths:
			if mat.get_shader_parameter("eye_tile")!=Vector2.ZERO:failures+=1
		for mat in ex._pupils:
			if mat.get_shader_parameter("eye_cover"):failures+=1
		records.append(meta)
		print("EXPRESSIONS ",id," ",names[id]," control=",not ex._subject.is_empty()," bone=",meta.bones)
	view.queue_free()
	if args.has("all") and (records.size()!=LAST or controlled!=LAST):failures+=1
	var file:=FileAccess.open(out.path_join("expressions.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(records)+"\n")
	file.close()
	for i in 4:await process_frame
	print("EXPRESSIONS_DONE subjects=",records.size()," control=",controlled," failures=",failures)
	quit(1 if failures else 0)
