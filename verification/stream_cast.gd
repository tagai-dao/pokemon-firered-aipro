extends "live_world.gd"
## An isolated inspection stage. Start from the Studio boot + world pack.
## The exported actor loader must fetch its own dependencies. Never call
## WebRegion.ensure(), force a tier, or manually enable a pending model.
const MODELS:="res://assets/aipro_3d/"
const SPECIAL:={25:"pikachu",133:"partner_eevee"}
var frame:SubViewport
var camera:Camera3D
var actor:Script
var manifest:={}

func _stage()->void:
	frame=SubViewport.new()
	frame.size=Vector2i(360,360)
	frame.own_world_3d=true
	frame.transparent_bg=true
	frame.render_target_update_mode=SubViewport.UPDATE_DISABLED
	root.add_child(frame)
	camera=Camera3D.new()
	camera.fov=29.
	camera.near=.012
	camera.far=220.
	var environment:=Environment.new()
	environment.background_mode=Environment.BG_COLOR
	environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color=Color("fff5e5")
	environment.ambient_light_energy=.5
	camera.environment=environment
	frame.add_child(camera)
	camera.make_current()
	for info in [[Vector3(-40.,32.,.0),1.1,Color("ffe0bd")],[Vector3(-25.,-120.,.0),.73,Color("bddeff")]]:
		var light:=DirectionalLight3D.new()
		light.rotation_degrees=info[0]
		light.light_energy=info[1]
		light.light_color=info[2]
		frame.add_child(light)

func _position(span:float)->void:
	camera.position=Vector3(.0,1.60*.51,1.60/(2.*span*tan(deg_to_rad(camera.fov*.5))))
	camera.force_update_transform()

func _record(id:String,name:String,edition:String)->void:
	var numeric:=id.is_valid_int()
	var path:=MODELS+("kanto/" if numeric else "lets_go_")+id+".glb"
	var pack:=("dex-" if numeric else "actor-lets_go_")+id
	var cold:=not ResourceLoader.exists(path)
	var streaming:=WebRegion.available(pack)
	var pawn:=Node3D.new()
	frame.add_child(pawn)
	var sprite:=Sprite3D.new()
	pawn.add_child(sprite)
	_position(.063)
	var rig:Node3D=actor.attach(sprite,name,1.60,false,true,edition)
	if not check(is_instance_valid(rig),"unavailable "+id):
		pawn.free()
		return
	var waited:=0
	while not rig._model_ready and waited<1200:
		await process_frame
		waited+=1
	if not check(rig._model_ready and rig.visible and sprite.layers==0 and rig.is_processing(),"load "+id):
		pawn.free()
		return
	if streaming:check(WebRegion.mounted.get(pack,false),"mount "+pack)
	check(not cold or streaming,"cold without pack "+pack)
	check(not rig.is_in_group("pending_web_model"),"still pending "+id)
	var original:Node3D
	for obj:Node in rig._motion.get_children():
		if obj.scene_file_path==path:
			original=obj
			break
	if not check(is_instance_valid(original),"unmatched source "+id):
		pawn.free()
		return
	var before:={}
	for part:MeshInstance3D in original.find_children("*","MeshInstance3D",true,false):
		if part.mesh:before[part]=[part.mesh,part.skin]
	pawn.rotation.y=-.32
	rig._motion.in_portrait=true
	rig.pose(Vector3.BACK,&"Idle",.44)
	var closest:RefCounted=rig._close_mesh
	var signature:=""
	var photo:={}
	var bindings:=0
	for near:bool in [false,true,false]:
		_position(.672 if near else .063)
		for tick in 5:await process_frame
		var fine:bool=is_instance_valid(closest) and closest.fine
		signature+="1" if fine else "0"
		check(fine==(near and is_instance_valid(closest)),"tier "+id+" "+signature)
		var bound:=0
		if is_instance_valid(closest):
			for part:MeshInstance3D in closest._parts:
				check(before.has(part) and (part.mesh!=before[part][0])==fine and part.skin==before[part][1],"skin "+id)
				bound+=1
		if not near:continue
		bindings=bound
		var parts:=[]
		for part:MeshInstance3D in before:
			if part.is_visible_in_tree() and part.mesh and part.layers:parts.append([part])
		check(not parts.is_empty(),"visible parts "+id)
		frame.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		# Keep the full tail and wings in the optional preview. The lowest
		# setting still exceeds the high-quality activation threshold.
		var pair:Dictionary
		var margin:=-1
		var fitted:=.672
		for size:float in [.672,.528,.396,.302,.226,.164]:
			_position(size)
			await RenderingServer.frame_post_draw
			pair=audit._step(frame,parts)
			var b:Array=pair.bounds
			margin=mini(mini(b[0],b[1]),mini(359-b[2],359-b[3]))
			fitted=size
			if margin>=9 and int(pair.count)>100:break
		frame.render_target_update_mode=SubViewport.UPDATE_DISABLED
		check(pair.count>100 and margin>=5,"framing "+id+" "+str(pair.bounds))
		if is_instance_valid(closest):check(closest.fine,"preview mesh "+id)
		photo={"changed":pair.count,"box":pair.bounds,"framing":fitted,"margin":margin}
		check(pair.normal.save_webp(out.path_join(id+".webp"),true,.939)==OK,"shot "+id)
		check(pair.missing.save_webp(out.path_join(id+"-hidden.webp"),true,.939)==OK,"mask "+id)
	manifest[id]={"path":path.trim_prefix("res://"),"name":name,"edition":edition,"cold":cold,"frames":waited,
			"pack":pack if streaming else "","tiers":signature,"bindings":bindings,"meshes":before.size(),"photo":photo}
	print("STUDIO_RIG ",id," ",signature," ",photo.changed," wait=",waited," cold=",cold)
	pawn.free()

func _run()->void:
	_boot()
	actor=load("res://scripts/aipro_model_visual.gd")
	_stage()
	var quality:int=root.get_node("Settings").quality
	root.get_node("Settings").quality=1
	var species:={}
	var dex:=load("res://scripts/dex.gd")
	for tag in dex.all_species():
		var number:=int(dex.species(tag).get("dex_no",0))
		if number>0 and number<=151:species[number]=String(tag)
	for flag in args:
		if flag.begins_with("dex="):
			var span:=flag.substr(4).split("-")
			for number in range(int(span[0]),int(span[-1])+1):
				await _record(SPECIAL.get(number,str(number)),species[number],"")
		elif flag.begins_with("roles="):
			for id in flag.substr(6).split(",",false):
				if id=="collector_articuno":await _record(id,"Articuno","fossil")
				elif id=="collector_pikachu":await _record(id,"Pikachu","tea")
				else:await _record(id,"lets_go_"+id,"")
	root.get_node("Settings").quality=quality
	frame.free()
	check(not manifest.is_empty(),"empty roster")
	var output:=FileAccess.open(out.path_join("cast.json"),FileAccess.WRITE)
	output.store_string(JSON.stringify(manifest,"\t")+"\n")
	output.close()
	print("STUDIO_CAST ",manifest.size()," errors=",errors)
	await _end()
