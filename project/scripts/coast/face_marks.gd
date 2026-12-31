extends RefCounted
## Facial regions in normalized bind space. The fitted actor is 200 units
## tall. Axes point right, down and towards the observer. Opposite eyes can
## be at different depths, or belong to completely independent heads.
## Each landmark is [x,y,z,half width,half height,yaw,roll,kind].
## 0 eyelid, 1 glint on a compound eye, 2 mouth, 3 faceted core, 4 resting lid.
const PLATES := {
	10: ["8cdb52",[94.7,49,4,14,14,-84,0,0],[159.3,49,4,14,14,84,0,0]],
	12: ["7777a5",[112,117,15.1,12,14,-38,25,1],[142,117,15.1,12,14,38,-25,1]],
	14: ["f8d953",[102,68,41.0,18,13,-35,34,0],[152,68,41.0,18,13,35,-34,0]],
	15: ["f4bd2c",[114,92,26.2,8,11,-46,25,1],[140,92,26.2,8,11,46,-25,1]],
	41: ["375475",[127,82,-12.8,18,11,0,0,2]],
	42: ["38a5d2",[114,119,26.4,8,4,-24,16,0],[140,119,26.4,8,4,24,-16,0]],
	44: ["778da5",[104,117,73.4,20,9,-22,-20,4],[158,117,73.4,20,9,23,20,4]],
	46: ["ec963f",[77,114,110.9,27,25,-14,0,0],[176,112,110.4,27,25,14,0,0]],
	47: ["da7b35",[116,126,85.6,10,10,-16,0,0],[138,126,85.6,10,10,16,0,0]],
	48: ["8a6eac",[102,135,55.4,20,22,-26,30,1],[152,135,55.4,20,22,26,-30,1]],
	49: ["c4bde2",[107,110,54.9,13,14,-34,0,1],[147,110,54.9,13,14,34,0,1]],
	51: ["b3825a",[113,67,1.7,7,13,-16,0,0],[144,67,1.6,7,13,16,0,0],[59,113,100.4,7,13,-15,0,0],[90,113,100.5,7,13,15,0,0],[165,159,92.3,7,13,-16,0,0],[197,159,92.6,7,13,16,0,0]],
	60: ["3879a6",[94,54,164.8,25,18,-29,-44,0],[160,54,164.8,25,18,29,44,0]],
	63: ["f7da41",[111,70,106.1,13,6,-36,35,4],[143,70,106.1,13,6,36,-35,4]],
	72: ["89cef0",[112,102,32.2,8,5,-34,13,0],[142,102,32.2,8,5,34,-13,0]],
	77: ["ffedc4",[115.2,78,98,5,5,-66,40,0],[138.8,78,98,5,5,66,-40,0]],
	81: ["afbdca",[127,141,93.0,47,47,0,0,0]],
	82: ["a5b7c4",[126,92,28.3,14,14,0,0,0],[80,140,16.9,14,14,0,0,0],[173,136,19.4,14,14,0,0,0]],
	83: ["bfaa96",[110,91,38.1,7,12,-28,0,0],[144,91,38.1,7,12,28,0,0]],
	88: ["978acf",[105,63,83.9,11,12,-32,44,0],[149,63,83.4,11,12,32,-44,0]],
	92: ["4c235b",[89,145,30,25,23,-32,28,0],[134,145,40,26,23,30,-28,0]],
	93: ["9838c9",[102,112,38.8,24,14,-6,18,0],[152,112,40.4,24,14,6,-18,0]],
	95: ["85858e",[25.2,89,-72,6,4,-125,22,0],[22.2,89,-44,9,4,-60,-20,0]],
	97: ["f8df42",[90,76,22.1,8,5,-30,20,0],[123,76,22.6,8,5,30,-20,0]],
	100: ["e99181",[88,103,87.9,35,23,-24,16,0],[166,103,89.2,35,23,24,-16,0]],
	103: ["f3e56a",[112,101,47.8,5,4,-27,-22,0],[130,101,48.2,5,4,26,22,0],[77,104,13.5,5,4,-54,0,0],[161,104,22.6,5,4,57,0,0]],
	109: ["8d6998",[115,101,42.0,12,6,-18,-11,0],[150,101,41.9,12,6,18,11,0]],
	110: ["553b6b",[83,132,55.7,16,11,-19,-12,0],[132,132,55.8,16,11,19,12,0],[179,94,28.1,10,6,10,20,0],[207,98,10.4,7,6,52,28,0]],
	120: ["cb4044",[127,136,38.7,18,18,0,0,3]],
	121: ["ca4249",[127,133,49.1,29,29,0,0,3]],
	131: ["4ba8d4",[107.4,58,97,11,7,-77,36,0],[146.6,58,97,11,7,77,-36,0]],
	132: ["d3afeb",[98,81,61.7,12,8,-17,0,4],[156,80,61.1,12,8,17,0,4]],
	140: ["bd7c43",[83,78,126.4,9,9,-22,0,0],[171,78,126.4,9,9,22,0,0]],
	143: ["edc79e",[112,55,31.1,10,4,-23,-7,4],[142,55,31.1,10,4,23,7,4]]
}
const CEL:=preload("res://shaders/aipro_character_cel.gdshader")

static func _frame(part:MeshInstance3D,inv:Transform3D)->Transform3D:
	var basis:=inv*part.global_transform
	var sk:=part.get_node_or_null(part.skeleton) as Skeleton3D
	if sk and part.skin:
		for j in part.skin.get_bind_count():
			var bone:=part.skin.get_bind_bone(j)
			if bone<0:bone=sk.find_bone(part.skin.get_bind_name(j))
			if bone>=0:
				return basis*sk.get_bone_global_rest(bone)*part.skin.get_bind_pose(j)
	return basis

static func _with_coordinates(src:ArrayMesh,frame:Transform3D,key:String)->ArrayMesh:
	var _cache:Dictionary=src.get_meta(&"coast_face_cache",{})
	if _cache.has(key):
		var hit:ArrayMesh=_cache[key].get_ref()
		if hit:return hit
	# Preserve the source, bind weights, indices and diffuse UVs. The cel
	# shader uses the second UV and red vertex channel only on these models.
	var result:=ArrayMesh.new()
	for j in src.get_surface_count():
		var data:=src.surface_get_arrays(j)
		var points:PackedVector3Array=frame*data[Mesh.ARRAY_VERTEX]
		var uv:=PackedVector2Array()
		var depth:=PackedColorArray()
		uv.resize(points.size())
		depth.resize(points.size())
		for k in points.size():
			var p:=points[k]
			uv[k]=Vector2(127.+200.*p.x,227.-200.*p.y)
			depth[k]=Color(.5+p.z*.4,0.,0.,1.)
		data[Mesh.ARRAY_TEX_UV2]=uv
		data[Mesh.ARRAY_COLOR]=depth
		result.add_surface_from_arrays(src.surface_get_primitive_type(j),data,[],{},
			src.surface_get_format(j)&(Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS | (0xfff << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)))
		result.surface_set_material(j,src.surface_get_material(j))
		result.surface_set_name(j,src.surface_get_name(j))
	_cache[key]=weakref(result)
	src.set_meta(&"coast_face_cache",_cache)
	return result

static func attach(model:Node3D,id:int,targets:Array[ShaderMaterial])->void:
	if not PLATES.has(id):return
	var config:Array=PLATES[id]
	var centers:=PackedVector4Array()
	var shapes:=PackedVector4Array()
	centers.resize(6)
	shapes.resize(6)
	for i in range(1,config.size()):
		var p:Array=config[i]
		centers[i-1]=Vector4(p[0],p[1],p[2],deg_to_rad(p[5]))
		shapes[i-1]=Vector4(p[3],p[4],deg_to_rad(p[6]),p[7])
	var inv:Transform3D=model.get_parent_node_3d().global_transform.affine_inverse()
	for part:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		var src:=part.mesh as ArrayMesh
		if not src or src.get_blend_shape_count()>0:continue
		var mats:Array[Material]=[]
		var has_cel:=false
		for j in src.get_surface_count():
			var mat:=part.get_active_material(j)
			mats.append(mat)
			if mat is ShaderMaterial and mat.shader==CEL:
				mat.set_meta("bind_expression",true)
				mat.set_shader_parameter("mark_centers",centers)
				mat.set_shader_parameter("mark_shapes",shapes)
				mat.set_shader_parameter("lid_paint",Color(config[0]))
				mat.set_shader_parameter("mark_count",config.size()-1)
				targets.append(mat)
				has_cel=true
		if not has_cel:continue
		var frame:=_frame(part,inv)
		var key:="%s:%s:%s:%s"%[id,part.name,src.get_instance_id(),frame]
		part.set_meta(&"expression_frame",frame)
		part.mesh=_with_coordinates(src,frame,key)
		for j in mats.size():part.set_surface_override_material(j,mats[j])
