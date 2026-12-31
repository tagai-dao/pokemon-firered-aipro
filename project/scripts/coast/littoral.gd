extends RefCounted
## Only the high, unwalkable mountain margins carry a crown. Retain the
## terrain triangles, grass ledges and collisions used by the route scripts.
const DISTRICTS:=preload("res://scripts/coast/districts.gd")
const GROVE:=preload("res://scripts/coast/grove.gd")
const ROCK:=preload("res://shaders/coast_bedrock.gdshader")
const SHRUB:=preload("res://shaders/coast_camellia.gdshader")
const STONE:="res://assets/coast/strata.png"
const ROOT:="res://assets/coast/"
const SLOPES:=["cerulean_city","cinnabar_island","route_3","route_4","route_10","route_19","route_20","route_23","route_24"]
const ROADS:=["route_4","route_8","route_10","route_12","route_18","route_19","route_20","route_21","route_24"]
const HIGHLANDS:=["r10_massif_se","r10_massif_w","r10_massif_e","r10_massif_ne","r10_massif_nw",
	"ce_cave_massif","ce_east_ridge","ce_east_ridge_n","ce_rock_border_1","ce_rock_border_2",
	"r24_cave_massif","r24_cave_massif_n","r24_north_massif","cn_mountain",
	"r3_mtmoon_face","r4_massif","r4_mt_north_w","r4_mt_north_arch","r4_mt_north_e",
	"r19_cliff_w","r19_cliff_e","r20_formation","r20_crown_w","r20_crown_e","r20_summit","r23_massif_back"]
static var _meshes:={}
static var _stone:={}
static var _leaf:ShaderMaterial


static func surface(zone:String,top:=false,single:=false)->ShaderMaterial:
	var island:=zone=="cinnabar_island"
	var warm:=zone=="route_10"
	var key:=int(island)+2*int(warm)+4*int(top)+8*int(single)
	if _stone.has(key):return _stone[key]
	var mat:=ShaderMaterial.new()
	mat.shader=ROCK
	mat.set_shader_parameter("strata",load(STONE))
	mat.set_shader_parameter("volcano",island)
	mat.set_shader_parameter("freestanding",single)
	mat.set_shader_parameter("ledge",top)
	mat.set_shader_parameter("mineral",Color("777984" if island else ("b28a70" if warm else "c3c4ba")))
	_stone[key]=mat
	return mat


static func meshed(key:String)->ArrayMesh:
	if _meshes.has(key):return _meshes[key]
	var path:=ROOT+key+".glb"
	if not ResourceLoader.exists(path):return null
	var bundle:=(load(path) as PackedScene).instantiate()
	var node:=bundle as MeshInstance3D
	if not node:
		var nodes:=bundle.find_children("*","MeshInstance3D",true,false)
		if nodes.size()>0:node=nodes[0]
	var result:ArrayMesh=node.mesh if node else null
	bundle.free()
	if not result:return null
	if key.begins_with("camellia"):
		if not _leaf:
			_leaf=ShaderMaterial.new()
			_leaf.shader=SHRUB
		result.surface_set_material(0,_leaf)
	else:
		result.surface_set_material(0,surface("cinnabar_island" if key.begins_with("basalt") else "",false,true))
	_meshes[key]=result
	return result


static func restore(visual:MeshInstance3D,zone:String,kind:String,origin:Vector3,w:float,h:float)->bool:
	if not zone in DISTRICTS.TOWNS or kind=="tree":return false
	var index:=posmod(hash(origin),3)
	var shrub:=kind=="shrub"
	var name:=("camellia_" if shrub else ("basalt_" if zone=="cinnabar_island" else "chalk_"))+str(index)
	var source:=meshed(name)
	if not source:return false
	visual.mesh=source
	var bounds:=source.get_aabb()
	var radius:=w/maxf(bounds.size.x,bounds.size.z)
	var size:=Vector3(radius,h/maxf(.1,bounds.end.y),radius)
	visual.basis=Basis(Vector3.UP,origin.x*1.911+origin.z*.441).scaled_local(size)
	visual.set_meta("littoral",name)
	return true


static func crown(host:Node3D,spec:Dictionary,zone:String)->void:
	if not (zone in SLOPES and spec.id in HIGHLANDS):return
	if not spec.get("ramps",[]).is_empty() or not spec.get("ledges",[]).is_empty():return
	var area:Array=spec.rect
	var base:=Vector3(float(area[0]),float(spec.h),float(area[1]))
	var width:=float(area[2])
	var depth:=float(area[3])
	var island:=zone=="cinnabar_island"
	var gen:=RandomNumberGenerator.new()
	gen.seed=hash(String(spec.id))+13571
	var stones:={}
	var chunks:={}
	var broad:=minf(width,depth)>5.1
	# Broken ledges emerge below the crest. The volume stays above head
	# height even on the shortest ridge. No obstacles are added at path level.
	for side in 4:
		var axis:Vector3=Vector3.RIGHT if side%2==0 else Vector3.BACK
		var inset:Vector3=[Vector3.BACK,Vector3.LEFT,Vector3.FORWARD,Vector3.RIGHT][side]
		var length:=width if side%2==0 else depth
		var edge:=base+Vector3(width if side==1 else .0,.0,depth if side==2 else .0)
		var d:=gen.randf_range(.42,1.2)
		while d<length:
			var u:=(.5+.5*sin((d+side*16.)*.58))*gen.randf_range(.64,1.)
			var s:=gen.randf_range(1.411,3.1)*(.771+u*.621) if broad else gen.randf_range(.872,1.81)
			var height:=s*(.627+u*.679)
			var lower:=minf(.49*height,maxf(.0,(base.y-2.16)*.44))
			var at:=edge+axis*d+inset*s*.264-Vector3.UP*lower
			var scale:=Vector3(s,height,s*.834)
			var transform:=Transform3D(Basis(Vector3.UP,gen.randf_range(.0,TAU)).scaled_local(scale),at)
			_bucket(stones,("basalt_" if island else "chalk_")+str(gen.randi_range(0,2)),transform)
			if gen.randf()<(.186 if island else .392):
				var tree:=edge+axis*d+inset*minf(s*.792,minf(width,depth)*.534)
				tree.y-=.093
				var size:=gen.randf_range(1.7,3.51)+u*2.87
				var v:=Vector3(size*.821,size,size*.821)
				var tr:=Transform3D(Basis(Vector3.UP,d*2.314).scaled_local(v),tree)
				_bucket(chunks,"pine" if gen.randf()<.6 else "elm",tr)
			d+=gen.randf_range(.74,1.27)*s
	# The island's volcanic mass also has a broken summit visible from the bay.
	if island:
		for j in 13:
			var v:=base+Vector3(width*.5+cos(j*2.5)*2.18,-.194,depth*.42+sin(j*2.5)*4.61)
			var m:=Vector3(gen.randf_range(3.9,5.86),gen.randf_range(4.8,7.93),gen.randf_range(3.1,6.72))
			_bucket(stones,"basalt_"+str(j%3),Transform3D(Basis(Vector3.UP,j*2.349).scaled_local(m),v))
	for tag in stones:_emit(host,tag,stones[tag],false)
	for tag in chunks:_emit(host,tag,chunks[tag],true)


static func _bucket(lib:Dictionary,key:String,pose:Transform3D)->void:
	if not lib.has(key):lib[key]=[]
	lib[key].append(pose)


static func _emit(host:Node3D,label:String,poses:Array,trees:bool)->void:
	var mesh:=GROVE.mesh_for(label=="pine",1) if trees else meshed(label)
	if not mesh:return
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=mesh
	mm.instance_count=poses.size()
	for i in poses.size():mm.set_instance_transform(i,poses[i])
	var node:=MultiMeshInstance3D.new()
	node.name="Rim_"+label
	node.multimesh=mm
	node.visibility_range_end=158.
	node.visibility_range_end_margin=8.
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(node)

static func cavern(host:Node3D,zone:String,span:float,height:float)->bool:
	if zone not in ["cinnabar_island","route_10","route_20"]:return false
	var file:=ROOT+"sea_cavern.glb"
	if not ResourceLoader.exists(file):return false
	var inside:=(load(file) as PackedScene).instantiate() as Node3D
	var stone:=inside.find_child("CaveRock",true,false) as MeshInstance3D
	var leaves:=inside.find_child("Ferns",true,false) as MeshInstance3D
	var lamp:=inside.find_child("WarmLight",true,false) as MeshInstance3D
	if not (stone and leaves and lamp):
		inside.free()
		return false
	host.add_child(inside)
	inside.name="Rift"
	inside.scale=Vector3(span/3.2,height/2.8,1.)
	stone.material_override=surface(zone,false,true)
	if not _leaf:
		_leaf=ShaderMaterial.new()
		_leaf.shader=SHRUB
	leaves.material_override=_leaf
	var glow:=StandardMaterial3D.new()
	glow.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color=Color("ffe2a1")
	glow.emission_enabled=true
	glow.emission=Color("ffd762")
	glow.emission_energy_multiplier=1.3
	lamp.material_override=glow
	for x in [-1.987,1.987]:
		var bulb:=OmniLight3D.new()
		bulb.position=Vector3(x,1.897,1.058)
		bulb.light_color=Color("ffb051")
		bulb.omni_range=2.77
		bulb.light_energy=1.72
		bulb.distance_fade_enabled=true
		bulb.distance_fade_begin=16.
		bulb.distance_fade_length=6.
		inside.add_child(bulb)
	host.add_to_group("cliff_portal")
	return true
