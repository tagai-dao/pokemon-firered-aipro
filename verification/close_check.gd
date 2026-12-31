extends SceneTree
## Check both tiers on the full shipped cast using the real material/skin loader.
var out:String
var failures:=0
var stage:SubViewport
var lens:Camera3D
var actor:Script
var opts:=OS.get_cmdline_user_args()
var results:=[]
var take:=false

func _initialize()->void:
	preload("compact.gd").configure(root)
	call_deferred("_run")

func _run()->void:
	out=opts[0]
	load("res://scripts/state/save_game.gd").enabled=false
	take=not opts.has("quick")
	actor=load("res://scripts/aipro_model_visual.gd")
	var dex:=load("res://scripts/dex.gd")
	var names:={}
	for species in dex.all_species():
		var n:=int(dex.species(species).get("dex_no",0))
		if n>=1 and n<=151:names[n]=String(species)
	_build()
	var list:=[]
	for file in DirAccess.get_files_at("res://assets/coast/detail/"):
		if file.ends_with(".res"):list.append(file.get_basename())
	list.sort()
	var sample:=PackedStringArray()
	for arg in opts:
		if arg.begins_with("only="):sample=arg.substr(5).split(",")
	for id:String in list:
		if not sample.is_empty() and not id in sample:continue
		var kind:String=names[int(id)] if id.is_valid_int() else ({"pikachu":"Pikachu","partner_eevee":"Eevee"}.get(id,"lets_go_"+id))
		await _one(id,kind)
	var log:=FileAccess.open(out.path_join("detail.json"),FileAccess.WRITE)
	log.store_string(JSON.stringify(results,"\t")+"\n")
	log.close()
	print("COMPLETE actors=",results.size()," / ",list.size()," failures=",failures)
	await preload("compact.gd").settle(self)
	quit(failures)

func _build()->void:
	stage=SubViewport.new()
	stage.size=Vector2i(512,512) if opts.has("large") else Vector2i(320,320)
	stage.own_world_3d=true
	stage.render_target_update_mode=SubViewport.UPDATE_ALWAYS if take else SubViewport.UPDATE_DISABLED
	stage.transparent_bg=true
	stage.msaa_3d=Viewport.MSAA_4X
	root.add_child(stage)
	lens=Camera3D.new()
	lens.near=.02
	lens.far=70.
	lens.fov=26.
	stage.add_child(lens)
	lens.look_at_from_position(Vector3(.03,1.041,4.31),Vector3(0,.788,0))
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("fff3e4")
	env.ambient_light_energy=.45
	lens.environment=env
	for info in [[Vector3(-44.,34.,0.),.91,Color("ffe8cc")],[Vector3(-26.,-112.,3.),.76,Color("a2e8ff")]]:
		var sun:=DirectionalLight3D.new()
		sun.rotation_degrees=info[0]
		sun.light_energy=info[1]
		sun.light_color=info[2]
		stage.add_child(sun)

func check(ok:bool,id:String,why:String)->bool:
	if not ok:
		failures+=1
		print("FAIL ",id," ",why)
	return ok

func _one(id:String,kind:String)->void:
	var pawn:=Node3D.new()
	stage.add_child(pawn)
	var sprite:=Sprite3D.new()
	pawn.add_child(sprite)
	var rig:Node3D=actor.attach(sprite,kind,1.60,false,true)
	if not check(is_instance_valid(rig) and rig._model_ready and is_instance_valid(rig._close_mesh),id,"unavailable "+kind):
		pawn.free()
		return
	if id in ["chase","green","red","elaine"]:
		var kit:=load("res://scripts/coast/field_kit.gd").new() as Node
		kit.equip(sprite,rig)
		kit.set_process(false)
	pawn.rotation.y=-.381
	rig._motion.in_portrait=true
	rig.pose(Vector3.BACK,&"Idle",.55)
	rig.set_process(false)
	if take:await process_frame
	var close:RefCounted=rig._close_mesh
	var source_counts:=[]
	var initial:={}
	for part:MeshInstance3D in rig.find_children("*","MeshInstance3D",true,false):
		if not part.mesh:continue
		var mats:=[]
		for i in part.mesh.get_surface_count():mats.append(part.get_active_material(i))
		initial[part]=[part.mesh,part.skin,mats]
	var a:Image
	if take:
		if opts.has("sheet"):_compose()
		a=snap()
	close.tick(rig,1.6,1.)
	if not check(close.fine,id,"screen size or signature mismatch"):
		pawn.free()
		return
	var base:=0
	for node:MeshInstance3D in close._parts:
		var prior:Array=initial[node]
		check(prior[0]!=node.mesh and prior[1]==node.skin,id,"mesh and skin")
		for i in node.mesh.get_surface_count():
			check(node.get_active_material(i)==prior[2][i],id,"material")
			base+=prior[0].surface_get_array_index_len(i)
	source_counts=[int(base/3.),close.triangles]
	check(base*4==close.triangles*3,id,"face count")
	var delta:=-1
	if take:
		var b:=snap()
		if opts.has("both"):a.save_webp(out.path_join(id+"-base.webp"),true,.97)
		b.save_webp(out.path_join(id+".webp"),true,.97)
		delta=compare(a,b)
		check(delta>=1,id,"draw result")
	var pos:=lens.position
	var saved:=lens.size
	lens.position=Vector3(0.,1.,62.)
	lens.size=37.
	close.tick(rig,1.6,1.)
	lens.size=saved
	lens.position=pos
	check(not close.fine,id,"switch back on distance")
	for node:MeshInstance3D in close._parts:
		var prior:Array=initial[node]
		check(prior[0]==node.mesh and prior[1]==node.skin,id,"restored original mesh and skin")
		for i in node.mesh.get_surface_count():
			check(node.get_active_material(i)==prior[2][i],id,"restored animated materials")
	results.append({"key":id,"subject":kind,"surfaces":close._parts.size(),"triangles":source_counts,"pixel_change":delta,"resource_md5":FileAccess.get_md5(close._file),"source_md5":FileAccess.get_md5(close._model.scene_file_path),"source":close._model.scene_file_path,"side":stage.size.x})
	print("RIG ",id," ",source_counts," delta=",delta)
	pawn.free()

# Measure the posed silhouette including wings, tails, equipment and
# contact shade. Keep exactly this transform for both mesh renders.
func _compose()->void:
	lens.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.size=6.8
	lens.look_at_from_position(Vector3(0.,2.05,9.), Vector3(0,1.26,0))
	for attempt in 2:
		lens.reset_physics_interpolation()
		lens.force_update_transform()
		var frame:=snap()
		var used:=frame.get_used_rect()
		if opts.has("trace"):print("bounds ",used," at ",lens.position," size ",lens.size)
		if not used.has_area():break
		var w:=float(frame.get_width())
		var diff:=Vector2(used.get_center())-Vector2(w,w)*.5
		var amount:=lens.size/w
		lens.position+=(lens.basis.x*diff.x-lens.basis.y*diff.y)*amount
		lens.size=clampf(amount*float(maxi(used.size.x,used.size.y))/.86,.91,7.0)
	lens.reset_physics_interpolation()
	lens.force_update_transform()


func snap()->Image:
	RenderingServer.force_draw(false,.00001)
	RenderingServer.force_draw(false,.00001)
	var shot:=stage.get_texture().get_image()
	shot.convert(Image.FORMAT_RGBA8)
	return shot

func compare(a:Image,b:Image)->int:
	var left:=a.get_data()
	var right:=b.get_data()
	var n:=0
	for k in range(0,left.size(),4):
		if left[k+3]==0 and right[k+3]==0:continue
		if absi(left[k]-right[k])+absi(left[k+1]-right[k+1])+absi(left[k+2]-right[k+2])+absi(left[k+3]-right[k+3])>=19:n+=1
	return n
