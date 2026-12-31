extends "roundover.gd"
## Offline close-range geometry for the existing skinned actors. The source
## scenes and clips stay authoritative. A detail resource contains ONLY geometry
## and a signature for each original surface, never textures or materials.
## godot --headless --path project --script ../art/coast/tailor.gd -- all
const STORE:="res://assets/coast/detail/"
const ROOT:="res://assets/aipro_3d/"
const TEST:=["red","green","elaine","chase","mother","oak","blue","nurse_joy","pikachu","partner_eevee","1","4","6","7","9","18","59","68","94"]
var destination:String
var done:=0
var faces:=0
var total_bytes:=0

func _initialize()->void:
	call_deferred("_run")

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	var queue:Array=TEST.duplicate()
	destination=STORE
	for item in args:
		if item.begins_with("to="):destination=item.substr(3).trim_suffix("/")+"/"
		if item.begins_with("ids="):queue=Array(item.substr(4).split(","))
	if args.has("all"):
		queue.clear()
		for i in range(1,152):
			if i not in [25,132,133,149,150]:queue.append(str(i))
		for file in DirAccess.get_files_at(ROOT):
			if file.begins_with("lets_go_") and file.ends_with(".glb") and not file.begins_with("lets_go_collector_"):
				queue.append(file.trim_prefix("lets_go_").get_basename())
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(destination))
	for id:String in queue:
		if args.has("resume") and not id in ["23","46","78"] and FileAccess.file_exists(destination+id+".res"):continue
		var path:=ROOT+("kanto/" if id.is_valid_int() else "lets_go_")+id+".glb"
		if not ResourceLoader.exists(path):
			print("SKIP ",id," no source")
			continue
		var model:Node3D=(load(path) as PackedScene).instantiate()
		if id.is_valid_int():
			root.add_child(model)
			var binder:=load("res://scripts/field_skin.gd")
			binder.prepare(model)
			if model.find_children("*","Skeleton3D",true,false).is_empty():binder.attach(model,int(id))
		_export(id,model)
		model.free()
	print("DETAIL_DONE actors=",done," source_triangles=",faces," bytes=",total_bytes," errors=",errors)
	quit(errors)

func _export(id:String,model:Node3D)->void:
	var meshes:=model.find_children("*","MeshInstance3D",true,false)
	# The flame replaces its own mesh with a UV2 height ramp when it is lit.
	if id=="6":meshes=meshes.filter(func(m):return m.name not in [&"Object_10",&"Object_11"])
	var source:=[]
	var count:=0
	var tags:=[]
	for node:MeshInstance3D in meshes:
		var originals:=[]
		var mesh:=node.mesh as ArrayMesh
		if not mesh or mesh.get_blend_shape_count()!=0:
			print("SKIP ",id," blend shapes")
			return
		var token:=[String(node.name)]
		for j in mesh.get_surface_count():
			var a:=mesh.surface_get_arrays(j)
			var n:int=a[0].size()
			if mesh.surface_get_primitive_type(j)!=Mesh.PRIMITIVE_TRIANGLES or a[Mesh.ARRAY_INDEX]==null or a[Mesh.ARRAY_BONES]==null or a[Mesh.ARRAY_BONES].size()!=n*4 or a[Mesh.ARRAY_NORMAL]==null:
				print("SKIP ",id," different rig")
				return
			if a[Mesh.ARRAY_TEX_UV]==null:
				var plain:=PackedVector2Array()
				plain.resize(n)
				a[Mesh.ARRAY_TEX_UV]=plain
			var mat:=node.get_active_material(j)
			if not mat:
				print("SKIP ",id," no material")
				return
			token.append([n,a[Mesh.ARRAY_INDEX].size(),mat.resource_name])
			count+=int(a[Mesh.ARRAY_INDEX].size()/3.)
			originals.append(a)
		tags.append(token)
		source.append(originals)
	if count<64 or count>25000:
		print("SKIP ",id," face count ",count)
		return
	var detail:=[]
	var peak:=.0
	var new_faces:=0
	for i in source.size():
		var mesh:=ArrayMesh.new()
		var src:Array=source[i]
		var fan:=fans(src)
		var width:=maxf(.00001,meshes[i].mesh.get_aabb().size.length())
		var strength:=.81 if id.is_valid_int() or id in ["pikachu","partner_eevee"] else .76
		var part:=String(meshes[i].name).to_lower()
		if "face" in part or "mouth" in part or "eye" in part or "pupil" in part:strength=.258
		if "hair" in part:strength=.634
		if "headskin" in part:strength=.395
		if "obja" in part or "sketchbook" in part or "reelhandle" in part or "stickskin" in part:strength=.085
		if id in ["135","15"]:strength=.556
		if id in ["81","82"]:strength=.28
		if "cap" in part or "hat" in part:strength=.328
		for j in src.size():
			var a:Array=src[j]
			var result:=_polish(a,fan,strength)
			if result.is_empty():
				print("SKIP ",id," degenerate import")
				return
			var surface:Surface=result.product
			if surface.largest/width>.033:
				print("SKIP ",id," large projection ",part," ",surface.largest/width)
				return
			peak=maxf(peak,surface.largest/width)
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,result.arrays)
			new_faces+=int(surface.triangles.size()/3.)
		mesh.resource_name=id+" / "+String(meshes[i].name)
		detail.append(mesh)
	if new_faces!=count*4:
		errors+=1
		return
	var output:=Resource.new()
	output.set_meta("signature",tags)
	output.set_meta("meshes",detail)
	output.set_meta("triangles",new_faces)
	var file:=destination+id+".res"
	if ResourceSaver.save(output,file,ResourceSaver.FLAG_COMPRESS)!=OK:
		errors+=1
		return
	var amount:=FileAccess.open(file,FileAccess.READ).get_length()
	total_bytes+=amount
	faces+=count
	done+=1
	print("DETAIL ",id," ",count," -> ",new_faces," bytes ",amount," max_ratio ",peak)

func _polish(a:Array,fan:Dictionary,strength:float)->Dictionary:
	var pos:PackedVector3Array=a[0]
	var ns:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
	var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
	var blend:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS]
	var joints:PackedInt32Array=a[Mesh.ARRAY_BONES]
	var indices:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var painted:bool=a[Mesh.ARRAY_COLOR]!=null
	var lightmap:bool=a[Mesh.ARRAY_TEX_UV2]!=null
	var out:=Surface.new()
	var uv2:=PackedVector2Array()
	var colors:=PackedColorArray()
	# Preserve imported seams and IDs even for a duplicated vertex. Merge
	# normals only across like-facing members of the same geometric fan.
	for i in pos.size():
		var n:=ns[i]
		var sum:=Vector3.ZERO
		if fan.has(pos[i]):
			for pair:Array in fan[pos[i]].faces:
				var cosine:=n.dot(pair[0])
				if cosine>.675:sum+=pair[0]*(pair[1]*smoothstep(.675,.963,cosine))
		if sum.length_squared()>.000001:n=n.lerp(sum.normalized(),.58)
		if n.length_squared()<.00001:return {}
		out.points.append(pos[i])
		out.normals.append(n.normalized())
		out.uv.append(uv[i])
		var weight:=0.
		for k in 4:weight+=blend[4*i+k]
		if weight<.96 or weight>1.04:return {}
		for k in 4:
			out.joints.append(joints[4*i+k])
			out.weights.append(blend[4*i+k]/weight)
		if painted:colors.append(a[Mesh.ARRAY_COLOR][i])
		if lightmap:uv2.append(a[Mesh.ARRAY_TEX_UV2][i])
	for tri in range(0,indices.size(),3):
		var p:=indices[tri]
		var q:=indices[tri+1]
		var r:=indices[tri+2]
		var x:=out.midpoint(p,q,fan,strength)
		var y:=out.midpoint(q,r,fan,strength)
		var z:=out.midpoint(r,p,fan,strength)
		out.triangles.append_array(PackedInt32Array([p,x,z, q,y,x, r,z,y, x,y,z]))
	if painted:colors.resize(out.points.size())
	if lightmap:uv2.resize(out.points.size())
	if painted or lightmap:
		for edge:Vector2i in out.edges:
			var midpoint:int=out.edges[edge]
			if painted:colors[midpoint]=colors[edge.x].lerp(colors[edge.y],.5)
			if lightmap:uv2[midpoint]=(uv2[edge.x]+uv2[edge.y])*.5
	for i in out.points.size():
		if not out.points[i].is_finite() or not out.normals[i].is_normalized():return {}
		var weight:=0.
		for k in 4:weight+=out.weights[4*i+k]
		if absf(weight-1.)>.002:return {}
	var data:=[]
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=out.points
	data[Mesh.ARRAY_NORMAL]=out.normals
	data[Mesh.ARRAY_TEX_UV]=out.uv
	if painted:data[Mesh.ARRAY_COLOR]=colors
	if lightmap:data[Mesh.ARRAY_TEX_UV2]=uv2
	data[Mesh.ARRAY_BONES]=out.joints
	data[Mesh.ARRAY_WEIGHTS]=out.weights
	data[Mesh.ARRAY_INDEX]=out.triangles
	return {"product":out,"arrays":data}
