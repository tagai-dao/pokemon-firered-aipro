extends "close_check.gd"
## World-space skinned geometry in a running viewport, before the actor's
## world translation. Feet measured in fractions of standing display height.
var frames:=4
var selected:=PackedStringArray()
var contacts_by_species:={}
var fitting:=false
func _run()->void:
	out=opts[0]
	fitting=opts.has("fitting")
	load("res://scripts/state/save_game.gd").enabled=false
	actor=load("res://scripts/aipro_model_visual.gd")
	var dex:=load("res://scripts/dex.gd")
	var names:={}
	for species in dex.all_species():
		var n:=int(dex.species(species).get("dex_no",0))
		if n>=1 and n<=151:names[n]=String(species)
	take=true
	_build()
	stage.size=Vector2i(304,304)
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.size=1.59
	lens.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	lens.look_at_from_position(Vector3(.086,.727,4.42),Vector3(0.,.478,0.))
	if opts.has("side"):lens.look_at_from_position(Vector3(4.42,.846,.13),Vector3(0.,.378,0.))
	for arg in opts:
		if arg.begins_with("only="):selected=arg.substr(5).split(",")
		if arg.begins_with("frames="):frames=clampi(arg.substr(7).to_int(),1,60)
	for n in range(1,152):
		if selected.size() and not str(n) in selected:continue
		if not check(names.has(n),str(n),"species"):continue
		await _measure(n,names[n])
	if fitting:
		var path:=out.path_join("support.res")
		var book:=Resource.new()
		book.set_meta("points",contacts_by_species)
		check(ResourceSaver.save(book,path,ResourceSaver.FLAG_COMPRESS)==OK,"support","output")
	var log:=FileAccess.open(out.path_join("stance.json"),FileAccess.WRITE)
	log.store_string(JSON.stringify(results,"\t")+"\n")
	log.close()
	print("COMPLETE sampled=",results.size()," failures=",failures)
	await preload("compact.gd").settle(self)
	quit(failures)

func _measure(n:int,label:String)->void:
	var pawn:=CharacterBody3D.new()
	pawn.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	stage.add_child(pawn)
	if opts.has("follow"):pawn.add_to_group("companion")
	var sprite:=Sprite3D.new()
	pawn.add_child(sprite)
	var rig:Node3D=actor.attach(sprite,label,1.,false,true)
	if not check(is_instance_valid(rig) and rig._model_ready,str(n),"attach "+label):
		pawn.free()
		return
	rig.set_process(false)
	if rig._close_mesh and not opts.has("coarse"):rig._close_mesh.choose(true)
	var kin:Node3D=rig._motion
	if fitting and "_support" in kin:kin._support=null
	if "support" in opts:
		check(kin._support!=null,str(n),"missing support probes")
	kin._phase=0.
	kin._idle_time=0.
	kin._fidget_timer=50.
	if label=="Pikachu":kin.follows_trainer=true
	var sample:={}
	var points:={}
	var detailed:bool=rig._close_mesh and rig._close_mesh.fine
	for kind in (["Idle"] if opts.has("rest") else ["Idle","Walk","Run"] if opts.has("run") else ["Idle","Walk"]):
		var h:=[]
		var top:=[]
		var contacts:=[]
		for j in 9:
			if kind!="Idle":
				var travel:=.28 if kind=="Run" else .108
				pawn.position.z+=travel
				lens.position.z+=travel
			rig.pose(Vector3.BACK,kind,.06)
		for i in frames:
			for j in (1 if frames>9 else 2):
				if kind!="Idle":
					var travel:=.168 if kind=="Run" else .066
					pawn.position.z+=travel
					lens.position.z+=travel
				rig.pose(Vector3.BACK,kind,.038)
			await process_frame
			RenderingServer.force_draw(false,.001)
			var contact:={}
			var support:={}
			var low:=INF
			var high:=-INF
			for part:MeshInstance3D in kin.find_children("*","MeshInstance3D",true,false):
				if not part.mesh or not part.is_visible_in_tree():continue
				var mesh:Mesh=part.bake_mesh_from_current_skeleton_pose() if part.skin!=null else part.mesh
				if mesh==null:continue
				var binding:=part.global_transform
				var row:=Vector3(binding.basis.x.y,binding.basis.y.y,binding.basis.z.y)
				for surface in mesh.get_surface_count():
					var vertices:PackedVector3Array=mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
					var minimum:=-1
					for j in vertices.size():
						var y:=row.dot(vertices[j])+binding.origin.y
						if y<low:
							low=y
							minimum=j
						high=maxf(high,y)
					if minimum>=0 and fitting:
						support=_probe(kin,part,surface,minimum,vertices[minimum])
					if minimum>=0 and opts.has("trace"):
						var loc:=binding*vertices[minimum]-pawn.global_position
						contact={"obj":part.name,"x":snappedf(loc.x,.001),"z":snappedf(loc.z,.001),"phase":snappedf(kin._phase,.01)}
						var rows:=part.mesh.surface_get_arrays(surface)
						if rows[Mesh.ARRAY_BONES]!=null and part.skin!=null:
							var skeleton:=part.get_node_or_null(part.skeleton) as Skeleton3D
							var count:=int(rows[Mesh.ARRAY_BONES].size()/vertices.size())
							var influence:={}
							for slot in count:
								var wi:float=rows[Mesh.ARRAY_WEIGHTS][minimum*count+slot]
								if wi<.09:continue
								var k:int=rows[Mesh.ARRAY_BONES][minimum*count+slot]
								var name:String=part.skin.get_bind_name(k)
								if not name and skeleton:name=skeleton.get_bone_name(part.skin.get_bind_bone(k))
								influence[name]=snappedf(wi,.01)
							contact["joints"]=influence
			if fitting and low<.003 and support.has("key"):
				points[support.key]=support
			if opts.has("trace"):contacts.append(contact)
			h.append(snappedf(low,.0001))
			top.append(snappedf(high,.0001))
			if i==0 and opts.has("views"):
				snap().save_webp(out.path_join("%d-%s.webp"%[n,kind]),true,.954)
		check(h.min()!=INF,str(n),"skinned bounds")
		sample[kind]={"low":h,"top":top}
		if contacts:sample[kind]["contact"]=contacts
	if fitting:
		var records:=[]
		for vertex in points.values():
			if absf(vertex.error)>.003:
				print("MISMATCH ",n," ",vertex.key," ",vertex.error)
				continue
			records.append([vertex.mesh,vertex.bones])
		contacts_by_species[n]=records
		print("FITTED ",n," ",label," ",records.size()," points")
	print("STANCE ",n," ",label," ",sample)
	var meta:Dictionary=load("res://scripts/dex.gd").species(label)
	results.append({"key":n,"label":label,"view":sample,"detail":detailed,"type":meta.get("types",[]),"fish":meta.get("fish",false)})
	lens.position.z-=pawn.position.z
	pawn.free()

# Store the sparse set of vertices actually reaching the floor. Each skin
# influence is a bind-space coordinate plus a weight, never a rest-height
# guess. Cross-check with Godot's full mesh deformation before exporting.
func _probe(kin:Node3D,part:MeshInstance3D,surface:int,vert:int,posed:Vector3)->Dictionary:
	if not part.skin or part.get_node_or_null(part.skeleton)!=kin._skeleton:return {}
	var skin:=part.skin
	var rows:=part.mesh.surface_get_arrays(surface)
	if rows[Mesh.ARRAY_BONES]==null:return {}
	var bones:=[]
	var p:Vector3=rows[Mesh.ARRAY_VERTEX][vert]
	var total:=Vector3.ZERO
	var count:=int(rows[Mesh.ARRAY_BONES].size()/rows[Mesh.ARRAY_VERTEX].size())
	for k in count:
		var weight:float=rows[Mesh.ARRAY_WEIGHTS][vert*count+k]
		if weight<.00001:continue
		var idx:int=rows[Mesh.ARRAY_BONES][vert*count+k]
		var joint:String=skin.get_bind_name(idx)
		var bone:int=kin._skeleton.find_bone(joint) if joint else skin.get_bind_bone(idx)
		if bone<0:return {}
		var point:Vector3=skin.get_bind_pose(idx)*p
		total+=(kin._skeleton.get_bone_global_pose(bone)*point)*weight
		bones.append([kin._skeleton.get_bone_name(bone),point,weight])
	return {"key":"%s_%s_%s"%[part.name,surface,vert],"mesh":str(part.name),
		"bones":bones,"error":(part.global_basis*(total-posed)).length()}
