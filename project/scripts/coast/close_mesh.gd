extends RefCounted
## A second silhouette for the existing rig, chosen by its size on screen.
## A complete signature match is required before changing any mesh. Keep all
## live surface overrides, including animated eyes, shiny palettes and flashes.
const STORE:="res://assets/coast/detail/"
var _model:Node3D
var _file:String
var _source:Array[Mesh]=[]
var _parts:Array[MeshInstance3D]=[]
var _high:Array=[]
var _refined:Resource
var _wait:=.0
var _checked:=false
var fine:=false
var triangles:=0

func bind(model:Node3D)->bool:
	_model=model
	var file:=model.scene_file_path.get_file().get_basename()
	if not (file.begins_with("lets_go_") or model.scene_file_path.contains("/kanto/")):return false
	_file=STORE+file.trim_prefix("lets_go_")+".res"
	return ResourceLoader.exists(_file)

func _prepare()->bool:
	_checked=true
	var surface:=load(_file) as Resource
	if not surface:return false
	var signature:Array=surface.get_meta("signature",[])
	var meshes:Array=surface.get_meta("meshes",[])
	var nodes:=_model.find_children("*","MeshInstance3D",true,false)
	if nodes.size()<signature.size() or signature.is_empty() or meshes.size()!=signature.size():return false
	var selected:Array[MeshInstance3D]=[]
	var originals:Array[Mesh]=[]
	var position:=0
	for i in signature.size():
		var tag:Array=signature[i]
		# A watch, saddle or bag on a BoneAttachment may precede the body.
		while position<nodes.size() and String(nodes[position].name)!=tag[0]:position+=1
		if position>=nodes.size():return false
		var node:=nodes[position] as MeshInstance3D
		var src:=node.mesh as ArrayMesh
		var high:=meshes[i] as ArrayMesh
		if not src or not high or src.get_surface_count()!=tag.size()-1 or high.get_surface_count()!=src.get_surface_count():return false
		for j in src.get_surface_count():
			var item:Array=tag[j+1]
			var base:=src.surface_get_material(j)
			if not base or base.resource_name!=String(item[2]) or src.surface_get_array_len(j)!=item[0] or src.surface_get_array_index_len(j)!=item[1]:return false
			if high.surface_get_array_index_len(j)!=int(item[1])*4:return false
		selected.append(node)
		originals.append(src)
		position+=1
	# Both levels need the same bind coordinates. Never mutate the shared
	# detail resource or recompute the frame from an animated pose.
	_high=meshes.duplicate()
	for i in selected.size():
		var node:=selected[i]
		if node.has_meta(&"expression_frame"):
			var frame:Transform3D=node.get_meta(&"expression_frame")
			_high[i]=preload("res://scripts/coast/face_marks.gd")._with_coordinates(meshes[i],frame,str(frame))
	_parts=selected
	_source=originals
	_refined=surface
	triangles=int(surface.get_meta("triangles",0))
	return true

func choose(on:bool)->void:
	if on==fine or not is_instance_valid(_model):return
	if not _checked and not _prepare():return
	if not _refined:return
	var targets:Array=_high if on else _source
	for i in _parts.size():
		var part:=_parts[i]
		if not is_instance_valid(part) or not part.mesh or part.mesh.get_surface_count()!=targets[i].get_surface_count():return
	for i in _parts.size():
		var node:=_parts[i]
		var mats:Array[Material]=[]
		for j in node.mesh.get_surface_count():mats.append(node.get_active_material(j))
		node.mesh=targets[i]
		for j in mats.size():
			if node.get_active_material(j)!=mats[j]:node.set_surface_override_material(j,mats[j])
	fine=on

func tick(actor:Node3D,height:float,delta:float)->void:
	if _checked and not _refined:return
	_wait-=delta
	if _wait>0.:return
	_wait=.177+float(actor.get_instance_id()%23)*.002
	if not actor.is_visible_in_tree():return
	var viewport:=actor.get_viewport()
	var cam:=viewport.get_camera_3d()
	if not cam:return
	var focus:=actor.global_position+Vector3.UP*height*.51
	var aperture:=cam.size
	if cam.projection!=Camera3D.PROJECTION_ORTHOGONAL:
		var depth:=-(cam.global_basis.z.dot(focus-cam.global_position))
		if depth<.01:return
		aperture=2.*depth*tan(deg_to_rad(cam.fov*.5))
	var fraction:=height/maxf(.01,aperture)
	var threshold:=.139 if Settings.is_high() else .258
	if not fine and fraction>threshold and cam.is_position_in_frustum(focus):
		choose(true)
	elif fine and fraction<threshold*.774:
		choose(false)
