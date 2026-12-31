extends RefCounted
## Run only in the standalone verification process. Do not instantiate any
## catalog model here. Look for the renderer's existing drawables instead.
const PREFIX:="res://assets/coast/"
const MIN_PIXELS:=68
var output:String
var tree:SceneTree
var desired:Dictionary={}
var made:Dictionary={}
var touches:Dictionary={}
var counts:Dictionary={}
var traces:Dictionary={}
var include_only:PackedStringArray=[]
var cap:=0
var read_only:=false
var detail:=false
var pose:Dictionary={}
# Optional lens placement for inspecting small, already mounted pieces.
var inspection:Dictionary={}

func setup(owner:SceneTree,folder:String)->void:
	tree=owner
	output=folder
	DirAccess.make_dir_recursive_absolute(output)
	# The exported PCK lists .glb.import sidecars; editor runs see the
	# source files too. Deduplicate by original name in either layout.
	for entry in DirAccess.get_files_at(PREFIX):
		var filename:=entry.trim_suffix(".import").trim_suffix(".remap")
		if filename.ends_with(".glb"):desired[filename.get_basename()]=true
	print("CATALOG ",desired.size()," scene models")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("only="):include_only=arg.get_slice("=",1).split(",")
		if arg.begins_with("skip="):
			for key in FileAccess.get_file_as_string(arg.substr(5)).strip_edges().split("\n"):
				desired.erase(key)
		if arg.begins_with("limit="):cap=int(arg.substr(6))
		if arg=="list":read_only=true
		if arg=="detail":detail=true

func _resolve(mesh:Mesh,node:GeometryInstance3D)->String:
	var path:=mesh.resource_path.get_slice("::",0)
	if path.begins_with(PREFIX) and path.ends_with(".glb"):
		return path.get_file().get_basename()
	# Copies of the hydrangea mesh retain their imported name. In courtyard.gd
	# each has its own duplicate to support cutout and distance materials.
	if mesh.resource_name.begins_with("ajisai_near_Mesh_"):return "ajisai_near"
	if mesh.resource_name.begins_with("ajisai_Mesh_"):return "ajisai"
	if path.is_empty():
		var parent:Node=node
		while parent:
			var owner_path:=parent.scene_file_path
			if owner_path.begins_with(PREFIX) and owner_path.ends_with(".glb") and mesh.resource_name.begins_with(owner_path.get_file().get_basename()+"_"):
				return owner_path.get_file().get_basename()
			if not owner_path.is_empty():break
			parent=parent.get_parent()
	return ""

func _bounds(node:GeometryInstance3D,mesh:Mesh,eye:Vector3)->AABB:
	if node is MultiMeshInstance3D:
		var batch:MultiMesh=node.multimesh
		var n:=batch.instance_count if batch.visible_instance_count<0 else batch.visible_instance_count
		if n<1:return AABB()
		var dist:=INF
		var chosen:=Transform3D.IDENTITY
		for i in n:
			var loc:Transform3D=node.global_transform*batch.get_instance_transform(i)
			var score:=loc.origin.distance_squared_to(eye)
			if score<dist:
				dist=score
				chosen=loc
		return chosen*mesh.get_aabb()
	return node.global_transform*mesh.get_aabb()

func scan(place:String,scope:Node=null,frame_only:=false,allow:=PackedStringArray())->void:
	if not scope:scope=tree.root
	if cap and made.size()>=cap:return
	var sets:Dictionary={}
	var cameras:Dictionary={}
	for node:GeometryInstance3D in scope.find_children("*","GeometryInstance3D",true,false):
		if not (node is MeshInstance3D or node is MultiMeshInstance3D and node.multimesh):continue
		var mesh:Mesh=node.mesh if node is MeshInstance3D else node.multimesh.mesh
		if not mesh:continue
		var key:=_resolve(mesh,node)
		if key.is_empty() or not desired.has(key) or made.has(key):continue
		if not allow.is_empty() and not key in allow:continue
		if not include_only.is_empty() and not key in include_only:continue
		if not touches.has(key):touches[key]=[]
		if not place in touches[key]:touches[key].append(place)
		var viewport:=node.get_viewport()
		var cam:=viewport.get_camera_3d()
		if not cam or not node.is_visible_in_tree() or not (node.layers & cam.cull_mask):continue
		if node.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:continue
		var box:=_bounds(node,mesh,cam.global_position)
		if box.size.length_squared()<.000001:continue
		if not sets.has(key):
			sets[key]=[]
			cameras[key]=cam
		if cam!=cameras[key]:continue
		sets[key].append([node,box,mesh.resource_path if not mesh.resource_path.is_empty() else "copy:"+mesh.resource_name])
		if not counts.has(key):counts[key]=[]
		if not place in counts[key]:counts[key].append(place)
	print("VISIBLE ",place," ",sets.keys())
	if not read_only:
		for key:String in sets:
			if cap and made.size()>=cap:break
			if sets[key].is_empty():continue
			_check(key,sets[key],cameras[key],place,frame_only)
	_write()

func _write()->void:
	var file:=FileAccess.open(output.path_join("evidence.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"visible":counts,"nodes":touches,"rendered":made,"attempts":traces},"\t")+"\n")
	file.close()

func _check(key:String,nodes:Array,cam:Camera3D,place:String,frame_only:bool)->void:
	var vp:=cam.get_viewport()
	var original:=cam.global_transform
	var initial_lens:=cam.get_camera_transform()
	var fov:=cam.fov
	var near:=cam.near
	var orig_mode:=0
	if vp is SubViewport:
		orig_mode=vp.render_target_update_mode
		vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	var mark:int=0
	var focus:AABB=nodes[0][1]
	var score:=INF
	for i in nodes.size():
		var part:AABB=nodes[i][1]
		var d:=original.origin.distance_to(part.get_center())
		var size:=maxf(part.size.length(),.001)
		var rank:=d/maxf(.03,pow(size,.49))
		if rank<score:
			score=rank
			focus=part
			mark=i
	var anchor:GeometryInstance3D=nodes[mark][0]
	var source:=anchor as Node
	while source.get_parent() and source.scene_file_path.is_empty():source=source.get_parent()
	if source.scene_file_path==PREFIX+key+".glb":
		for row:Array in nodes:
			if source.is_ancestor_of(row[0]):focus=focus.merge(row[1])
	var center:=focus.get_center()
	var size:=focus.size
	var goal:=maxf(.031,maxf(size.y,maxf(size.z,size.x)*.684))
	var positions:=[Vector2(.367,.284),Vector2(-.736,.514),Vector2(2.921,.304),Vector2(1.753,.663)]
	var take:=0
	var best:=0
	var framing:Dictionary={} if frame_only else inspection.get(key,{})
	var projection:=cam.projection
	var attempts:=1 if frame_only else positions.size()
	if not traces.has(key):traces[key]=[]
	for j in attempts:
		var stage:=frame_only
		if not stage:
			var offset:Vector2=positions[j]
			var yaw:=offset.x
			var tilt:=offset.y
			var dist:=goal*1.702+.26*size.length()
			var dir:=Vector3(sin(yaw)*cos(tilt),sin(tilt),cos(yaw)*cos(tilt))
			if not framing.is_empty():
				cam.projection=Camera3D.PROJECTION_PERSPECTIVE
				if j==0:
					dir=framing.direction
					dist=framing.distance
					center=focus.get_center()+framing.offset
				else:
					center=focus.get_center()
			cam.fov=42.
			cam.near=minf(near,dist*.037)
			dist=maxf(dist,anchor.visibility_range_begin+1.)
			if anchor.visibility_range_end>.0:dist=minf(dist,anchor.visibility_range_end*.85)
			cam.look_at_from_position(center+dir*dist,center)
			cam.force_update_transform()
			RenderingServer.camera_set_transform(cam.get_camera_rid(),cam.get_camera_transform())
		RenderingServer.force_draw(false,.00001)
		var sample:=_step(vp,nodes)
		var pixels:int=sample.count
		best=maxi(best,pixels)
		if detail:print("TRY ",place," ",key," ",j," changed ",pixels," / ",vp.get_visible_rect().size," focus ",center," size ",size)
		if pixels>=MIN_PIXELS:
			var scan_path:=output.path_join(key)
			var a:Image=sample.normal
			var b:Image=sample.missing
			if a.save_webp(scan_path+".webp",true,.925)!=OK or b.save_webp(scan_path+"-hidden.webp",true,.925)!=OK:push_error("Write failed "+key)
			made[key]={"place":place,"node":String(anchor.get_path()),"drawables":nodes.size(),"src":nodes[mark][2],
				"eye":str(cam.global_position),"center":str(center),"kind":"game" if stage else "inspection",
				"pixels":pixels,"bounds":sample.bounds,"width":a.get_width(),"height":a.get_height()}
			if not pose.is_empty():made[key]["pose"]=pose.duplicate()
			take=pixels
			break
	traces[key].append([place,best])
	if cam.projection!=projection:cam.projection=projection
	cam.fov=fov
	cam.near=near
	cam.global_transform=original
	cam.force_update_transform()
	RenderingServer.camera_set_transform(cam.get_camera_rid(),initial_lens)
	if vp is SubViewport:vp.render_target_update_mode=orig_mode
	print("PROOF " if take else "COVERED_OR_SMALL ",key," ",place," ",best)

func _take(vp:Viewport)->Image:
	RenderingServer.force_draw(false,.00001)
	var image:=vp.get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	return image

func _step(vp:Viewport,nodes:Array,originals:Array=[])->Dictionary:
	# Keep all transforms, animations and time-of-day fixed. Re-enable the same
	# instance after the hidden frame. Preserve shadow casting on lit props.
	var before:=_take(vp)
	var states:=[]
	for row:Array in nodes:
		var node:GeometryInstance3D=row[0]
		states.append(node.cast_shadow)
		if node.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:node.visible=false
		else:node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	for old:GeometryInstance3D in originals:old.show()
	var absent:=_take(vp)
	for old:GeometryInstance3D in originals:old.hide()
	for i in nodes.size():
		var node:GeometryInstance3D=nodes[i][0]
		if states[i]==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:node.visible=true
		else:node.cast_shadow=states[i]
	var after:=_take(vp)
	var a:=before.get_data()
	var b:=absent.get_data()
	var c:=after.get_data()
	var changed:=0
	var width:=before.get_width()
	var left:=width
	var right:=0
	var top:=before.get_height()
	var bottom:=0
	# Detect a real, reversible channel difference. Reject unrelated animation,
	# TAA noise, and pixels that stay transparent throughout the test.
	for i in range(0,a.size(),4):
		if a[i]==b[i] and a[i+1]==b[i+1] and a[i+2]==b[i+2] and a[i+3]==b[i+3]:continue
		if a[i+3]<6 and b[i+3]<6:continue
		if absi(a[i]-b[i])+absi(a[i+1]-b[i+1])+absi(a[i+2]-b[i+2])+absi(a[i+3]-b[i+3])<44:continue
		if absi(a[i]-c[i])+absi(a[i+1]-c[i+1])+absi(a[i+2]-c[i+2])+absi(a[i+3]-c[i+3])>10:continue
		changed+=1
		var x:=(i>>2)%width
		@warning_ignore("integer_division")
		var y:=(i>>2)/width
		if left>x:left=x
		if right<x:right=x
		if top>y:top=y
		if bottom<y:bottom=y
	return {"normal":before,"missing":absent,"count":changed,"bounds":[left,top,right,bottom]}
