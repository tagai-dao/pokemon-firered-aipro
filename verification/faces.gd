extends SceneTree
## Show local rigs via the actual wrist preview. Inspect the resulting grids
## in neutral / blink / greeting order, and check state on release.
const Tiles := preload("res://scripts/coast/face_tiles.gd")
var errors := 0

func _initialize() -> void:
	preload("compact.gd").configure(root)
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	DirAccess.make_dir_recursive_absolute(out)
	load("res://scripts/state/save_game.gd").enabled = false
	var dex = load("res://scripts/dex.gd")
	var names := {}
	for species in dex.all_species():
		var number := int(dex.species(species).get("dex_no",0))
		if number >= 1 and number <= 151:names[number]=String(species)
	var view = load("res://scripts/coast/projection.gd").new()
	root.add_child(view)
	var sz := 384 if args.has("large") else 176
	var across := 1 if args.has("large") else 3
	var per := 3 if args.has("large") else 12
	view.size=Vector2(sz,sz)
	view.pose_facing=Vector3(.17,0.,1.)
	var index := 0
	var coll:Image
	var animated := 0
	var poses := [0,2,3]
	if args.has("partial"):poses[1]=1
	for id in range(1,152):
		if not (args.has("all") or args.has(str(id))):continue
		if not names.has(id) or not view.show_model(names[id],args.has("shiny")):
			print("MISS ",id)
			errors+=1
			continue
		for i in 120:
			if view.portrait_ready(): break
			await process_frame
		if not view.portrait_ready():
			print("RIG TIMEOUT ", id)
			errors+=1
			continue
		var rig=view._model
		var ex=rig.expression
		var skins := 0
		for key in Tiles.TILES:
			if int(key.get_slice("_",0))==id and Tiles.TILES[key]<=4:skins+=1
		if id not in [25,133] and skins and ex._eyes.size()==0:
			print("NO UV ", id)
			errors+=1
		if not ex._subject.is_empty():animated+=1
		print("FACE ",id," ",names[id]," ",ex._subject," ",ex._eyes.size(),"/",ex._pupils.size(),"/",ex._mouths.size())
		for settle in (18 if args.has("settle") else 3):await process_frame
		if args.has("close"):
			view.manual_lens=true
			var cam:Camera3D=view._stage.get_camera_3d()
			var mid:=Vector3(0.,.745,.23)
			if id==149:mid=Vector3(0.,.798,.436)
			if id==150:mid=Vector3(0.,.798,.552)
			cam.size=.285 if id==150 or id==149 else .58
			cam.look_at_from_position(mid+Vector3(.0,.183,4.),mid)
		if args.has("bones"):
			for sk:Skeleton3D in rig.find_children("*","Skeleton3D",true,false):
				for b in sk.get_bone_count():
					var n:=sk.get_bone_name(b)
					var pos:Vector3=rig.global_transform.affine_inverse()*sk.global_transform*sk.get_bone_global_pose(b).origin
					print("BONE ",id," ",n," ",pos.snapped(Vector3.ONE*.0001)," parent ",sk.get_bone_name(sk.get_bone_parent(b)) if sk.get_bone_parent(b)>=0 else "-")
		if args.has("lists"):
			for mesh:MeshInstance3D in rig.find_children("*","MeshInstance3D",true,false):
				if not mesh.mesh:continue
				for surface in mesh.mesh.get_surface_count():
					var mat=mesh.get_active_material(surface)
					var tex=mat.get_shader_parameter("albedo_tex") if mat is ShaderMaterial else null
					print("MAT ",mesh.name," ",tex.resource_path if tex else "n/a")
		if args.has("only") and ex._subject.is_empty():continue
		if index%per==0:
			coll=Image.create(across*3*sz,per*sz/across,false,Image.FORMAT_RGBA8)
			coll.fill(Color("354857"))
		if args.has("profile"):
			view._turn=.44
		for j in 3:
			if args.has("angles") or args.has("back"):
				view._turn=float(j)*TAU/6.+(PI if args.has("back") else 0.)
				ex.change(0)
			else: ex.change(poses[j])
			await process_frame
			await RenderingServer.frame_post_draw
			var im: Image=view._stage.get_texture().get_image()
			im.convert(Image.FORMAT_RGBA8)
			if im.get_size()!=Vector2i(sz,sz):im.resize(sz,sz,Image.INTERPOLATE_LANCZOS)
			var p := Vector2i((index%across*3+j)*sz,index%per/across*sz)
			if index%2==1:coll.fill_rect(Rect2i(p,Vector2i(sz,sz)), Color("475b65"))
			coll.blend_rect(im,Rect2i(0,0,sz,sz),p)
		ex.change(-1)
		for mat in ex._eyes+ex._mouths:
			if mat.get_shader_parameter("eye_tile")!=Vector2.ZERO:errors+=1
		for mat in ex._pupils:
			if mat.get_shader_parameter("eye_cover"): errors+=1
		index+=1
		if index%per==0:coll.save_png(out+"/rig%02d.png"%((index-1)/per))
	if index%per!=0:coll.save_png(out+"/rig%02d.png"%(index/per))
	view.queue_free()
	for i in 4:await process_frame
	print("COAST_FACES_DONE models=",index," animated=",animated," failures=",errors)
	quit(1 if errors else 0)
