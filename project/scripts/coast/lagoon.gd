extends RefCounted
## Replace decorative, non-interactive objects only. The authored shore
## polygons, naval blockers, surf levels, encounters and items are untouched.
const Props:=preload("res://scripts/world/props.gd")
const WATERWAYS:=["route_19","route_20","route_21"]
const BRUSH:=preload("res://shaders/coast_reef.gdshader")
const FOAM:=preload("res://shaders/coast_surf.gdshader")
const ROCK:="res://assets/coast/strata.png"
const ROOT:="res://assets/coast/"
const STONES:=["islet_spray","islet_limestone","islet_reef","islet_rill","islet_bastion","islet_shoal"]
static var cache:={}
static var surfaces:={}
var batches:Dictionary={}
# Maximum rendered height per square metre, before batching. The original
# navigation rails around the shoals extend six metres above sea level.
var caps:Dictionary={}
var _trees:=0
var _lights:=0
var _reefs:=0


static func _material(key:String)->ShaderMaterial:
	var leaves:=key.begins_with("windpalm_") or key.begins_with("beachpea_")
	var kind:="foam" if key=="foam" else ("leaves" if leaves else ("glow" if key=="islet_glow" else "rock"))
	if not surfaces.has(kind):
		var mat:=ShaderMaterial.new()
		mat.shader=FOAM if key=="foam" else BRUSH
		if key!="foam":
			mat.set_shader_parameter("texture_map",load(ROCK))
			mat.set_shader_parameter("fronds",leaves)
			mat.set_shader_parameter("lamp",key=="islet_glow")
		surfaces[kind]=mat
	return surfaces[kind]


static func _mesh(key:String)->Mesh:
	if cache.has(key):return cache[key]
	if key=="foam":
		var plane:=PlaneMesh.new()
		plane.size=Vector2.ONE
		cache[key]=plane
	else:
		var scene:=load(ROOT+key+".glb") as PackedScene
		if not scene:return null
		var node:=scene.instantiate()
		var mi:MeshInstance3D=node as MeshInstance3D
		if not mi:mi=node.find_child("*",true,false) as MeshInstance3D
		var asset:Mesh=mi.mesh
		node.free()
		cache[key]=asset
	return cache[key]


func _put(key:String,pos:Vector3,size:Vector3,rot:float)->void:
	if not batches.has(key):batches[key]=[]
	var basis:=Basis(Vector3.UP,rot)*Basis.from_scale(size)
	batches[key].append(Transform3D(basis,pos))


func place(p:Dictionary,host:Node3D,height:float)->bool:
	if p.has("collide") or p.has("hidden_by_flag") or p.has("decor") or p.has("rest"):return false
	var path:=String(p.get("model",""))
	var rock:bool=p.get("water_decor",false) and (path=="hgss/common/boulder" or path.begins_with("nature/rock_large"))
	var shrub:bool=p.get("model","")=="hgss/common/bush" and p.get("cover",false)
	var palm:=path.begins_with("nature/tree_palm")
	var crag:=not rock and path.begins_with("nature/rock_large")
	var strand_plant:=path=="nature/grass_leafsLarge"
	if not (rock or shrub or palm or crag or strand_plant):return false
	var x:=float(p.pos[0])
	var z:=float(p.pos[1])
	var seed_i:=absi(hash(Vector2(x,z)))
	var rnd:=RandomNumberGenerator.new()
	rnd.seed=seed_i
	var scale_factor:=float(p.get("scale",1.))
	if crag:
		var cove:=x<=330. and z>158.
		var key:="islet_bastion" if scale_factor>4.2 and seed_i%3==0 else ("islet_limestone" if scale_factor>3.6 else "islet_rill")
		var gain:=scale_factor*.366
		var size:=Vector3(gain*rnd.randf_range(.94,1.26),gain*rnd.randf_range(.632,.921),gain)
		var pos:=Vector3(x,height-.122,z)
		if cove:pos.y=-.524
		_put(key,pos,size,deg_to_rad(p.rot))
		return true
	if strand_plant:
		var gain:=scale_factor*.535
		_put("beachpea_"+str(seed_i%2),Vector3(x,height+.011,z),Vector3.ONE*gain,deg_to_rad(p.rot))
		return true
	if rock:
		var kind:=int(seed_i%6)
		var key:String=STONES[kind]
		var textural:=.5+.5*sin(.391*x+.144*z)
		var w:=rnd.randf_range(.592,1.018)+textural*.257
		var d:=rnd.randf_range(.584,1.014)
		var h:=rnd.randf_range(.347,.887)+textural*.253
		var r:=deg_to_rad(p.get("rot",0.))
		if _reefs%37==12:
			key="islet_glow"
			w=1.
			d=1.
			h=rnd.randf_range(.917,1.116)
			_lights+=1
		var pos:=Vector3(x,float(p.foam_y),z)
		_put(key,pos,Vector3(w,h,d),r)
		_put("foam",pos+Vector3.UP*.019,Vector3(w*4.163,1.,d*3.845),r)
		_reefs+=1
	else:
		var key:="windpalm_"+str(seed_i%3)
		var sprig:=MeshInstance3D.new()
		if palm and x<328. and z>158.:
			# These trees are anchored just outside the route. The sloping
			# rock below them meets the offshore water on all sides.
			_put("islet_limestone",Vector3(x,-.538,z),Vector3(2.36,.882,1.946),float(seed_i%6))
			height=.128
		sprig.mesh=_mesh(key)
		if not sprig.mesh:
			sprig.free()
			return false
		sprig.name="BeachPalm_%02d"%_trees
		sprig.material_override=_material(key)
		sprig.position=Vector3(x,float(p.get("y",height))-.038,z)
		sprig.rotation.y=rnd.randf_range(-PI,PI)
		sprig.scale=Vector3.ONE*(clampf(scale_factor*.325,.72,1.247) if palm else rnd.randf_range(.763,1.19))
		sprig.add_to_group("coast_palm")
		host.add_child(sprig)
		# Only cut away the foreground palm when looking through its trunk.
		var base:=sprig.global_position
		var box:=AABB(base-Vector3(.426,.03,.426),Vector3(.852,3.924,.852))
		sprig.set_meta("sight_bounds",box)
		Props.register_fader(sprig,Rect2(box.position.x,box.position.z,box.size.x,box.size.z))
		_trees+=1
	return true


func finish(host:Node3D)->void:
	host.set_meta("coast_tide",Vector3i(_reefs,_trees,_lights))
	if batches.has("islet_glow"):
		var pools:=preload("res://scripts/coast/waylight.gd").new()
		host.add_child(pools)
		pools.islets(batches["islet_glow"])
	for key:String in batches:
		var list:Array=batches[key]
		var cluster:=MultiMesh.new()
		cluster.transform_format=MultiMesh.TRANSFORM_3D
		cluster.mesh=_mesh(key)
		cluster.instance_count=list.size()
		var stone:=key.begins_with("islet_")
		var local:=cluster.mesh.get_aabb()
		for j in list.size():
			var placement:Transform3D=list[j]
			cluster.set_instance_transform(j,placement)
			if stone:
				var box:=placement*local
				for x in range(floori(box.position.x-.14),ceili(box.end.x+.14)):
					for z in range(floori(box.position.z-.14),ceili(box.end.z+.14)):
						var cell:=Vector2i(x,z)
						caps[cell]=maxf(caps.get(cell,-.5),box.end.y)
		var node:=MultiMeshInstance3D.new()
		node.name=key
		node.multimesh=cluster
		node.material_override=_material(key)
		if key=="foam":node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(node)


static func reef_top(rect:Rect2,heights:Dictionary)->float:
	var top:=-.5
	for x in range(floori(rect.position.x),ceili(rect.end.x)):
		for z in range(floori(rect.position.y),ceili(rect.end.y)):
			top=maxf(top,heights.get(Vector2i(x,z),-.5))
	return top

const BEACH:=preload("res://shaders/coast_sand.gdshader")


static func sand_shader(rect:Rect2,y:float,fade:Array,soft:float)->ShaderMaterial:
	var mat:=ShaderMaterial.new()
	mat.shader=BEACH
	mat.set_shader_parameter("region",Vector4(rect.get_center().x,rect.get_center().y,rect.size.x*.5,rect.size.y*.5))
	mat.set_shader_parameter("dry_height",y)
	mat.set_shader_parameter("feather",Vector4(fade[0],fade[1],fade[2],fade[3]))
	mat.set_shader_parameter("softness",soft)
	return mat


static func beach_rim(host:Node3D,r:Rect2,y:float,mat:ShaderMaterial)->void:
	# The waterline meanders outside the safe, flat walking rectangle.
	# Each ring shares the previous ring's outline at a new height.
	var verts:=PackedVector3Array()
	var order:=PackedInt32Array()
	var corners:=[r.position,Vector2(r.end.x,r.position.y),r.end,Vector2(r.position.x,r.end.y)]
	for i in 4:
		var a:Vector2=corners[i]
		var b:Vector2=corners[(i+1)%4]
		var count:=ceili(a.distance_to(b)*4.1)
		var normal:=(b-a).normalized().orthogonal()
		for j in count:
			var at:=a.lerp(b,float(j)/count)
			var edge:=minf(at.distance_to(a),at.distance_to(b))
			var out:=normal.lerp((at-r.get_center()).normalized(),1.-smoothstep(.0,.95,edge)).normalized()
			var wave:=(.21*sin(at.x*2.441+at.y*1.166)+.19*cos(at.y*2.847-at.x*.562)+
					.087*sin(5.078*at.x-4.611*at.y))
			var spread:=1.071+wave
			var base:=Vector3(at.x,y,at.y)
			var across:=Vector3(out.x,0.,out.y)
			verts.append(base-across*.008-Vector3.UP*.002)
			verts.append(base+across*.096+Vector3.UP*.009)
			verts.append(base+across*(.182+.234*spread)+Vector3.DOWN*.034)
			verts.append(base+across*(.168+.632*spread)+Vector3.DOWN*.322)
			verts.append(base+across*(.183+.878*spread)+Vector3.DOWN*.597)
	for k in range(0,verts.size(),5):
		var b:=(k+5)%verts.size()
		for j in 4:
			order.append_array(PackedInt32Array([k+j,b+j,b+j+1,k+j,b+j+1,k+j+1]))
	var mesh:=SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in verts:mesh.add_vertex(p)
	for j in order:mesh.add_index(j)
	mesh.generate_normals()
	var skin:=MeshInstance3D.new()
	skin.name="Swash"
	skin.mesh=mesh.commit()
	skin.material_override=mat
	skin.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(skin)


static func strand(r:Rect2,bodies:Array)->Rect2:
	# Several sand quads stop 0.2–0.9 m short of the actual edge of the
	# island. Follow the nearest water extent on each side independently.
	var at:=r.get_center()
	var lo:=r.position
	var hi:=r.end
	var distance:=Vector4(19.,19.,19.,19.)
	for rec in bodies:
		var t:Array=rec.rect
		var pond:=Rect2(t[0],t[1],t[2],t[3])
		if pond.position.y<=at.y and at.y<=pond.end.y:
			if pond.end.x<=at.x:distance.x=minf(distance.x,lo.x-pond.end.x)
			if pond.position.x>=at.x:distance.z=minf(distance.z,pond.position.x-hi.x)
		if pond.position.x<=at.x and at.x<=pond.end.x:
			if pond.end.y<=at.y:distance.y=minf(distance.y,lo.y-pond.end.y)
			if pond.position.y>=at.y:distance.w=minf(distance.w,pond.position.y-hi.y)
	for j in 4:
		if distance[j]>1.28 or distance[j]<0.:distance[j]=0.
	return r.grow_individual(distance.x,distance.y,distance.z,distance.w)


func shore_plants(floors:Array,water:Array)->void:
	var rnd:=RandomNumberGenerator.new()
	rnd.seed=89644865
	for entry in floors:
		if entry.get("tex","")!="sand":continue
		var t:Array=entry.rect
		var r:=strand(Rect2(t[0],t[1],t[2],t[3]),water)
		for i in 4:
			var pos:=Vector2(r.position.x if i%2==0 else r.end.x,r.position.y if i<2 else r.end.y)
			var n:=(r.get_center()-pos).normalized()
			# Low salt-tolerant bushes and tiny flowers split the corners.
			for k in (2 if i%2==0 else 1):
				var spot:=pos+n*rnd.randf_range(.343,.62)+n.orthogonal()*rnd.randf_range(-.423,.423)
				var s:=rnd.randf_range(.496,.969)
				_put("beachpea_"+str(i%2),Vector3(spot.x,.041,spot.y),Vector3(s,s,s),rnd.randf_range(-PI,PI))

# Outside the playable map the original ground continues as an endless strip
# of grass. Set only the visual cover. The collision and water registries keep
# exactly the authored shapes. Adjacent zones share one offshore surface.
const HORIZON:=[
	Rect2(-216.,20.5,194.,193.5),Rect2(88.,20.5,74.,114.5),
	Rect2(88.,135.,240.,79.),Rect2(418.,158.,180.,96.),
	Rect2(-216.,214.,256.,40.),Rect2(-216.,254.,814.,231.)]
const OPEN_SIDES:={
	"route_19":{"e":418.,"s":254.},
	"route_20":{"n":214.,"s":254.},
	"route_21":{"w":-22.,"e":88.}}
const WATER:=preload("res://resources/look/water.tres")

static func offing(host:Node3D,ground:Node,district:String)->void:
	if not is_instance_valid(ground):return
	host.set_meta("distant_sea",OPEN_SIDES[district])
	var group:=ground.get_node_or_null("OuterSea") as Node3D
	if not group:
		group=Node3D.new()
		group.name="OuterSea"
		ground.add_child(group)
		var mat:=WATER.duplicate() as ShaderMaterial
		mat.set_shader_parameter("reef_water",true)
		var parts:Array=[]
		for r:Rect2 in HORIZON:
			parts.append(r)
			var sea:=MeshInstance3D.new()
			var mesh:=PlaneMesh.new()
			mesh.size=r.size
			sea.mesh=mesh
			var at:=r.get_center()
			sea.material_override=mat
			sea.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			group.add_child(sea)
			sea.global_position=Vector3(at.x,-.533,at.y)
			sea.set_instance_shader_parameter("centre",at)
			sea.set_instance_shader_parameter("half_size",r.size*.5+Vector2(44.,44.))
			sea.set_instance_shader_parameter("beach_edges",Vector4.ZERO)
		ground.set_cover("offing",parts)
		group.add_child(preload("res://scripts/coast/outer_sea.gd").new())
	group.set_meta("shores",int(group.get_meta("shores",0))+1)
	host.tree_exiting.connect(func():
		if not is_instance_valid(group) or not is_instance_valid(ground):return
		var count:=int(group.get_meta("shores"))-1
		group.set_meta("shores",count)
		if count>0:return
		if ground.is_inside_tree():ground.set_cover("offing",[])
		ground.remove_child(group)
		group.queue_free(),CONNECT_ONE_SHOT)
