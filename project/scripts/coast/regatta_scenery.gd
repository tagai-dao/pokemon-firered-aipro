extends Node3D
## A separate, metre-scaled world. The road, islands, trees and flags use one
## course coordinate system. The water recycles a finite grid under the rider.
const R := preload("res://scripts/coast/regatta.gd")
const Grove := preload("res://scripts/coast/grove.gd")
const Meadow := preload("res://scripts/coast/meadow.gd")
const Vista := preload("res://scripts/world/vista_horizon.gd")
const Props := preload("res://scripts/world/props.gd")
const ASSET := "res://assets/coast/"
var rng := RandomNumberGenerator.new()
var sun: DirectionalLight3D
var sky: Node3D
var tide: MeshInstance3D
var sea: ShaderMaterial
var day: Environment
var items: Array[Node3D] = []
var _assets := {}
var _sources := {}
var _instances := {}
var _rocks := []
var _glow: StandardMaterial3D
var _arch: Mesh
var _pearl: Mesh
var _stamp := -1.
var _tiles: Array[Node3D] = []
var _boats: Array[Node3D] = []
var _travelled := -1.0
var _twilight := -1.0
var _echo := false
var _puddles: ShaderMaterial
var _roof: Node3D
var _grass: StandardMaterial3D
var _shoal: ShaderMaterial
var _falls: ShaderMaterial
var _blossoms: ShaderMaterial
var _wood: StandardMaterial3D
var _compact := false

func build(track: R) -> void:
	name = "KingfisherCoast"
	rng.seed = 18438
	_compact = Settings.mobile_web
	_atmosphere()
	_materials()
	_water()
	_terrain()
	_islands()
	_finish()
	_marks(track)
	_flush()
	update_view(track,0.,0.)

func _atmosphere() -> void:
	day = Environment.new()
	day.background_mode = Environment.BG_COLOR
	day.background_color = Color("74b8eb")
	day.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	day.ambient_light_color = Color("d6ecff")
	day.ambient_light_energy = .683
	day.tonemap_mode = Environment.TONE_MAPPER_ACES
	day.tonemap_white = 6.4
	day.tonemap_exposure = 1.076
	day.fog_enabled = true
	day.fog_density = .0031
	day.fog_light_color = Color("c9ebff")
	day.fog_light_energy = .984
	day.fog_sun_scatter = .03
	day.glow_enabled = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	day.glow_intensity = .396
	day.glow_bloom = .012
	day.glow_hdr_threshold = 1.2
	day.adjustment_enabled = day.glow_enabled
	day.adjustment_saturation = 1.116
	day.adjustment_contrast = 1.041
	var env := WorldEnvironment.new()
	env.environment = day
	env.set_meta("independent_lighting",true)
	add_child(env)
	# This course has its own aerial perspective and time of day.
	day.volumetric_fog_enabled = false
	day.ssil_enabled=false
	day.ssr_enabled=false
	day.fog_density=.00228
	day.fog_light_color=Color("aed4f3")
	day.fog_sky_affect=0.
	sky = Vista.new()
	add_child(sky)
	for child in sky.get_children():
		if child.name==&"Juniper":
			child.scale.y = .32
			child.scale.x = 1.43
			child.scale.z = 1.43
		elif child.name==&"MountainRing":
			child.scale.y = .85
		elif child.name==&"FoothillsRing":
			child.scale.y=.74
	sun = DirectionalLight3D.new()
	sun.light_color = Color("fff1cc")
	sun.light_energy = 1.492
	sun.shadow_enabled = not _compact
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 36.
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_split_1 = .21
	sun.shadow_blur = .42
	sun.rotation_degrees = Vector3(-45.,-39.,0.)
	add_child(sun)

func _material(tint: Color, luminous := .0, flat := false) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = tint
	paint.roughness = .818
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.vertex_color_use_as_albedo = true
	if flat: paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if luminous>.0:
		paint.emission_enabled = true
		paint.emission = tint
		paint.emission_energy_multiplier = luminous
	return paint

func _materials() -> void:
	_wood = _material(Color.WHITE)
	_grass = _material(Color.WHITE)
	_falls = ShaderMaterial.new()
	_falls.shader = preload("res://shaders/coast_spray.gdshader")
	_falls.set_shader_parameter("eddies",load(ASSET+"swells.png"))
	_shoal = ShaderMaterial.new()
	_shoal.shader = preload("res://shaders/coast_strata.gdshader")
	_shoal.set_shader_parameter("ledge",load(ASSET+"strata.png"))
	_glow = _material(Color("ffdf69"),1.21)
	_puddles = ShaderMaterial.new()
	_puddles.shader = preload("res://shaders/coast_raceway.gdshader")
	_puddles.set_shader_parameter("trail",load(ASSET+"trail.png"))
	_blossoms = ShaderMaterial.new()
	_blossoms.shader = preload("res://shaders/coast_canopy.gdshader")
	_blossoms.set_shader_parameter("blossom",1.)
	_blossoms.set_shader_parameter("bark", load(ASSET+"bark.png"))
	_blossoms.set_shader_parameter("cluster",load(ASSET+"leaf.png"))
	_blossoms.set_shader_parameter("cutouts",true)
	for q in 3:
		_rocks.append(_outcrop(q))
	_sources["grass"] = [Meadow._make(0),_grass,false,49.]
	_sources["flowers"] = [Meadow._make(2),_grass,false,56.]
	_sources["shrub"] = [Meadow._make(3),_grass,false,87.]
	_sources["tree"] = [Grove.mesh_for(false,0),null,true,91.]
	_sources["pink"] = [Grove.mesh_for(false,0),_blossoms,true,100.]
	_sources["copse"] = [Grove.mesh_for(false,1),null,false,195.]
	_sources["pine"] = [Grove.mesh_for(true,0),null,true,138.]
	for q in 3:
		_sources["rock"+str(q)] = [_rocks[q],_shoal,true,280.]
	for key in ["regatta_flag","coast_rail"]:
		_sources[key] = [get_mesh(key),_wood,true,92.]

func get_mesh(key: String) -> Mesh:
	if not _assets.has(key):
		var root := (load(ASSET+key+".glb") as PackedScene).instantiate()
		var meshes := Props.meshes(root)
		if not meshes.is_empty():
			_assets[key] = meshes[0].mesh
		root.free()
	return _assets.get(key)

func node_for(mesh: Mesh, mat: Material, at: Vector3, shadows := false, host: Node=null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if mat:
		mi.material_override = mat
	mi.position = at
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(host if host else self).add_child(mi)
	return mi

func _prop(key: String, at: Vector3, yaw := .0, s := 1.) -> MeshInstance3D:
	var piece := node_for(get_mesh(key),_wood,at,true)
	piece.scale = Vector3.ONE*s
	piece.rotation.y = yaw
	piece.visibility_range_end = 231.
	return piece

func _place(kind: String, at: Vector3, s: Vector3, yaw := 0.) -> void:
	var batch := kind+"/"+str(floori(-at.z/29.))
	if not _instances.has(batch):
		_instances[batch] = []
	var xf := Transform3D(Basis(Vector3.UP,yaw).scaled_local(s),at)
	_instances[batch].append(xf)

func _flush() -> void:
	for token: String in _instances:
		var kind := token.get_slice("/",0)
		var origin := Vector3(0.,0.,-(float(token.get_slice("/",1))+.5)*29.)
		var transforms: Array = _instances[token]
		var spec: Array = _sources[kind]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = spec[0]
		mm.instance_count = transforms.size()
		for i in transforms.size():
			var xf: Transform3D = transforms[i]
			xf.origin -= origin
			mm.set_instance_transform(i,xf)
		var mesh := MultiMeshInstance3D.new()
		mesh.multimesh = mm
		mesh.name = kind
		mesh.position = origin
		mesh.material_override = spec[1]
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if spec[2] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.visibility_range_end = float(spec[3])
		mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mesh.extra_cull_margin = 1.7
		add_child(mesh)
	_instances.clear()

func _water() -> void:
	sea = ShaderMaterial.new()
	sea.shader = preload("res://shaders/coast_tide.gdshader")
	sea.set_shader_parameter("eddies",load(ASSET+"swells.png"))
	# Increase sample density on both sides of the centre-line.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var extents := PackedFloat32Array([-391.,-235.,-138.,-98.,-77.,-61.,-52.])
	for i in range(-32,33):
		extents.append(i*1.49)
	extents.append_array(PackedFloat32Array([52.,61.,77.,98.,138.,235.,391.]))
	var depths := PackedFloat32Array([-405.,-236.,-174.,-140.,-115.,-96.,-84.,-78.])
	for j in range(-60,32): depths.append(j*1.2)
	depths.append_array(PackedFloat32Array([41.,49.,62.,98.,234.,402.]))
	for v in depths.size():
		for u in extents.size():
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(extents[u],0.,depths[v]))
			if u>0 and v>0:
				_grid_indices(st,v*extents.size()+u,extents.size())
	tide = node_for(st.commit(),sea,Vector3.ZERO)
	tide.extra_cull_margin = 1.3

static func _grid_indices(st: SurfaceTool, i: int, w: int) -> void:
	for q in [i-w-1,i-w,i,i-w-1,i,i-1]:
		st.add_index(q)

func _outcrop(seed_value: int) -> ArrayMesh:
	var rock := SurfaceTool.new()
	rock.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prev := PackedVector3Array()
	var prev_tint := Color.WHITE
	var counts := 26+seed_value*3
	var ledges := [1.115,.996,.893,.869,.931,.86,.767,.724,.681,.31,.02]
	var levels := [-.286,.037,.243,.463,.501,.607,.821,.896,.947,.988,1.024]
	for j in ledges.size():
		var row := PackedVector3Array()
		var tint := Color.WHITE
		for i in range(counts+1):
			var t := float(i%counts)*TAU/counts
			var scale_rad := .936+.084*cos(t*5.+.16*j+seed_value)+.129*sin(t*3.+seed_value)
			scale_rad += .041*cos(11.*t+seed_value)+.082*sin(7.*t+.36*j)
			var radius := float(ledges[j])*scale_rad
			var ht := float(levels[j]) + (.018*cos(6.*t+.417*j)+.029*sin(3.*t+seed_value))*smoothstep(.0,.72,radius)
			var pt := Vector3(cos(t)*radius+.125*ht,ht,sin(t)*radius)
			row.append(pt)
			if i>0 and j>0:
				var a := prev[i-1]
				var b := prev[i]
				var c := row[i-1]
				var normal := (c-a).cross(b-a).normalized()
				var light := .98+.086*sin(i*2.+j)
				for k in [0,1,2,1,3,2]:
					rock.set_normal(normal)
					rock.set_color((prev_tint if k<2 else tint)*light)
					rock.add_vertex([a,b,c,pt][k])
		prev = row
		prev_tint=tint
	rock.index()
	return rock.commit()

func _ground(d: float, x: float) -> Vector3:
	var y := R.shore(d)
	var r := absf(x)
	var cliff := smoothstep(5.,24.,r)
	var hill := (8.6+5.6*sin(d*.084+x*.269)+2.8*cos(d*.291-.21*x)) if x<0. else (-3.51+2.19*sin(.052*d+.81*x))
	var fall := smoothstep(293.,406.,d)
	y += cliff*hill*(1.-fall)
	y += (.058*cos(d*2.08+x)+.152*sin(.499*d+x*.94)) * smoothstep(4.56,6.34,r)
	var rim := lerpf(29.6 if x<0. else 14.53,5.161,fall)
	y=lerpf(y,-2.13,smoothstep(rim,rim+6.77,r))
	var out := R.at(d,x)
	out.y = y
	return out

func _terrain() -> void:
	var span := PackedFloat32Array([-44.,-39.,-34.,-30.,-23.,-17.,-14.,-12.,-10.,-8.,-7.,-6.,-5.,-4.5,-3.5,0.,3.5,4.5,5.,6.,7.,8.,10.,12.,14.,16.,19.,22.,26.,31.,34.])
	for chunk in range(-1,11):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var start := chunk*40.
		var row := 0
		for j in 41:
			var d := start+j
			if d>411.:break
			for u in span.size():
				var x := span[u]
				var here := _ground(d,x)
				var fwd := _ground(d+.15,x)-here
				var right := _ground(d,x+.13)-here
				st.set_normal(right.cross(fwd).normalized())
				st.set_uv(Vector2(x,d))
				st.add_vertex(here-Vector3(0,0,-start))
				if row>0 and u>0:
					var ix := row*span.size()+u
					for k in [ix,ix-1,ix-span.size()-1,ix,ix-span.size()-1,ix-span.size()]:
						st.add_index(k)
			row+=1
		var land := node_for(st.commit(),_puddles,Vector3(0,0,-start))
		land.visibility_range_end=211.
		_tiles.append(land)
	for i in range(-5,67):
		var d := i*6.
		for side in [-1.,1.]:
			var x: float = side*5.246
			if i%4==0 or i%5==1:
				_place("regatta_flag",_ground(d,x),Vector3.ONE*(1.13 if i%4==0 else .837),R.heading(d)+(0. if side<0 else PI))
			if (i%7!=1 and i%7!=2) or i>55:
				for u in [0.,3.]:
					var a := _ground(d+u,x)
					var b := _ground(d+u-3.,x)
					_place("coast_rail",a,Vector3(1.,1.,a.distance_to(b)/3.),R.heading(d+u-1.5))
			if d>346.:continue
			if i%4!=2 or side<0:
				var at := _ground(d+rng.randf_range(-1.4,1.4),side*rng.randf_range(7.3,10.62))
				var species := "pink" if (d>153. and d<294.) or i%7==4 else ("pine" if i%5==2 else "tree")
				if at.y>1.1:
					_place(species,at-Vector3.UP*.115,Vector3.ONE*rng.randf_range(4.28,7.163),rng.randf()*TAU)
			for k in 3:
				var base := _ground(d+rng.randf_range(-2.7,2.7),side*rng.randf_range(12.5,26.2))
				if base.y>.44:
					_place("copse",base-Vector3.UP*.33,Vector3.ONE*rng.randf_range(3.58,7.43),rng.randf()*TAU)
			for j in (16 if _compact else 35):
				var loc := _ground(d+rng.randf_range(-3.,3.),side*rng.randf_range(4.66,10.21))
				if loc.y<1.0:continue
				var kind := "grass" if j%4!=0 else ("flowers" if j%8==0 else "shrub")
				var sc := rng.randf_range(.21,.38) if kind=="grass" else (rng.randf_range(.29,.57) if kind=="flowers" else rng.randf_range(.43,.92))
				_place(kind,loc,Vector3(sc*1.4,sc,sc*1.4),rng.randf()*TAU)
	for d in [-5.,153.,327.]:
		_prop("windgate",R.at(d,0.,-.062),R.heading(d))

func _island(d: float, x: float, r: float, h: float, landmark := "") -> Vector3:
	var center := R.at(d,x)
	center.y = -.27
	var top := center+Vector3.UP*h*.997
	var shape := Vector3(r,h,r*rng.randf_range(1.04,1.36))
	_place("rock"+str(rng.randi()%3),center,shape,rng.randf_range(-.29,.29))
	if landmark!="":
		_prop(landmark,top-Vector3.UP*.451,rng.randf_range(-.68,.39))
	for i in mini(14,ceili(r)):
		var u := i*2.3999+.006*d
		var t := rng.randf_range(.345,.567) if landmark!="" else rng.randf_range(.11,.567)
		var loc := top + Vector3(cos(u)*t*r,(.033-.115*t)*h-.27,sin(u)*t*shape.z)
		var sc := rng.randf_range(2.42,5.62)
		var close := absf(x)<51.
		_place(("pink" if i%4==0 else "tree") if close else "copse",loc,Vector3.ONE*sc,u)
	if h>.8:
		for i in 5:
			var u := float(i)*.328+.772+(.94 if x>0. else 0.)
			var at := center + Vector3(cos(u)*r,.0,sin(u)*shape.z)
			var radius := rng.randf_range(.12,.26)*r
			_place("rock1",at,Vector3(radius,.49+radius*.421,radius),u)
	if h>5.1:
		# Satellites step the cliffs down to the sea. Keep clear of the lane.
		for j in 4:
			var angle := d*.179+j*2.376+1.121
			var offset := Vector3(cos(angle)*r*.848,0.,sin(angle)*shape.z*.881)
			if absf(x+offset.x) < r*.56+9.: continue
			var ht := h*(.29+.119*j)+.73
			var size := r*(.52+.116*sin(d+j))
			_place("rock"+str((int(d)+j)%3),center+offset,Vector3(size,ht,size*.934),angle+.236)
			_place("pine",center+offset+Vector3.UP*(ht*.945-.363),Vector3.ONE*(2.4+.606*j),angle)
		if h>13. or is_equal_approx(d,640.):
			if absf(x)>r*1.28+11. and (landmark!="" or int(d)%4==0):
				_cascade(center,r,h,Vector3(-signf(x),0.,.439).normalized())
	return top


func _cascade(base: Vector3,r: float,h: float,dir: Vector3) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var span := clampf(r*.481,2.81,9.38)
	for y in 20:
		var t := y/19.
		var z := r*(.384+sqrt(t)*.859)
		var height := h*(1.021-t*t)+1.274*smoothstep(.82,1.,t)
		for x in 9:
			var u := x*.125
			var dx := u-.5
			var width := span*(.91+.197*t+smoothstep(.78,1.,t)*1.53)
			st.set_uv(Vector2(u,t))
			st.set_normal(Vector3.BACK)
			st.add_vertex(Vector3(dx*width,height+cos(u*11.1+t*6.24)*.122,z-dx*dx*1.716))
			if x and y:
				_grid_indices(st,x+y*9,9)
	var curtain := node_for(st.commit(),_falls,base)
	curtain.rotation.y=atan2(dir.x,dir.z)
	curtain.visibility_range_end=215.


func _islands() -> void:
	_island(117.,48.,14.6,9.8,"signal_tower")
	_island(315.,-42.,18.7,27.3,"signal_tower")
	_island(487.,28.,9.97,4.89,"signal_tower")
	_island(640.,-34.,12.8,11.4,"signal_tower")
	_island(812.,46.,16.6,18.8,"signal_tower")
	_island(976.,-26.,12.9,38.91,"signal_tower")
	_island(1127.,35.,13.66,37.64,"signal_tower")
	for i in 29:
		var d := 16.+i*47.
		var x := rng.randf_range(73.4,125.62)*(-1. if i%2==0 else 1.)
		_island(d,x,rng.randf_range(14.,32.2),rng.randf_range(14.,39.6)+(16. if d>815. else .0))
	for i in 11:
		var d := 404.+i*43.
		var sign_side := -1. if i%2==0 else 1.
		var x := sign_side*rng.randf_range(22.,58.)
		var at := R.at(d,x)
		at.y = .07
		if i not in [1,5,9]:
			_island(d,x,rng.randf_range(5.51,10.9),rng.randf_range(2.61,17.32))
		var origin := R.at(d+13.,-sign_side*rng.randf_range(12.,21.41))
		origin.y = .072
		var boat := _prop("oriole",origin,rng.randf_range(-1.8,2.4),rng.randf_range(.61,1.14))
		_boats.append(boat)
	for i in 18:
		var d := 406.+i*25.
		for s in [-1.,1.]:
			var at := R.at(d,s*6.71)
			at.y = .04
			var flag := _prop("regatta_flag",at,R.heading(d)+(PI if s>0. else 0.),.69)
			flag.visibility_range_end = 114.
			var buoy := _prop("course_buoy",at-Vector3.UP*.31,0.,.68)
			_boats.append(buoy)
			buoy.visibility_range_end = 114.
	for i in 11:
		var d := 898.+i*41.17
		var h := R.surface(d)
		var x := (-1. if i%2==0 else 1.)*rng.randf_range(17.8,49.12)
		var base := _island(d,x,rng.randf_range(6.,12.1),h*rng.randf_range(.49,.96))
		if i%4==0:
			_prop("windgate",base-Vector3.UP*.98,R.heading(d)-.281,.56)
	# Stone causeway across the bay, resting on two natural buttresses.
	for x in [-26.1,26.1]:
		var bank := _island(713.,x,10.68,14.39)
		_prop("windgate",bank-Vector3.UP*.53,.22,.85)
	var origin := R.at(713.)
	origin.y = .0
	_prop("moon_bridge",origin,R.heading(713.))
	for x in [-13.31,13.31]:
		var base := R.at(713.,x)
		base.y = 0.
		_place("rock2",base,Vector3(3.261,11.461,5.311),0.)

func _finish() -> void:
	var center := R.at(R.END+6.4)
	_prop("windgate",center-Vector3.UP*1.101,R.heading(R.END+6.4),1.361)
	_place("rock2",Vector3(center.x,0.,center.z-5.2),Vector3(17.3,(center.y-3.1)/1.08,27.26),.07)
	_island(R.END+21.,26.,13.94,center.y+1.19,"signal_tower")
	_island(R.END+28.,-22.,11.,center.y+1.89)
	for i in 2:
		var side := (-1. if i==0 else 1.)
		for j in 3:
			var tree := center+Vector3(side*(8.13+j*1.773),-3.128,-2.61-j*3.127)
			_place("pink",tree,Vector3.ONE*(6.19+.53*j),side*j)

func _diamond() -> ArrayMesh:
	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a := Vector3(0.,.554,0.)
	var b := Vector3(0.,-.564,0.)
	for i in 6:
		var p := Vector3(.31,0.,0.).rotated(Vector3.UP,TAU*i/6.)
		var q := p.rotated(Vector3.UP,TAU/6.)
		for high in [true,false]:
			var cap := a if high else b
			var norm := (q-p).cross(cap-p).normalized()
			if norm.y<0. and high or norm.y>0. and not high:
				norm=-norm
			for pt: Vector3 in [cap,p,q]:
				body.set_color((Color.WHITE if high else Color("3ab2b6").srgb_to_linear())*(.595+.405*(i%2)))
				body.set_normal(norm)
				body.add_vertex(pt)
	return body.commit()

func _marks(r: R) -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = 1.893
	ring.outer_radius = 2.125
	ring.rings = 56
	ring.ring_segments=8
	_arch=ring
	_pearl=_diamond()
	var sheen := TorusMesh.new()
	sheen.inner_radius = .594
	sheen.outer_radius = .624
	sheen.rings = 30
	sheen.ring_segments=5
	var amber := _material(Color("ffaf13"),.526)
	var glow := _material(Color("fff1a1"),1.04,true)
	var aqua := _material(Color("10edce"),.68)
	var red := _material(Color("ff8e48"),.437)
	var lime := _material(Color("adff59"),.521)
	var arc_tint := [aqua,amber,red,lime]
	var beacon := TorusMesh.new()
	beacon.inner_radius=2.263
	beacon.outer_radius=2.291
	beacon.ring_segments=4
	beacon.rings=48
	for i in r.markers.size():
		var m: Dictionary=r.markers[i]
		var d := float(m.at)
		var gate := int(m.kind)==R.Kind.ARCH
		var hazard := int(m.kind)==R.Kind.REEF
		var drop := 0. if hazard else (1.831 if gate else 1.106)
		if d>=R.SKY and not hazard:drop+=.244
		var origin := R.at(d,m.x,drop)
		var slot := Node3D.new()
		slot.position = origin
		slot.rotation.y = R.heading(d)
		slot.name = "Marker%d" % i
		slot.set_meta("original",origin)
		add_child(slot)
		items.append(slot)
		if hazard:
			node_for(get_mesh("course_barrier" if int(m.sector)==0 else "course_buoy"),_wood,Vector3.ZERO,true,slot)
		elif gate:
			node_for(_arch,amber,Vector3.ZERO,false,slot).rotation.x=PI*.5
			node_for(beacon,glow,Vector3.ZERO,false,slot).rotation.x=PI*.5
			for side in [-1.,1.]:
				var gem := node_for(_pearl,glow,Vector3(2.078*side,0.,0.),false,slot)
				gem.scale=Vector3(.66,1.02,.66)
		else:
			node_for(_pearl,arc_tint[(i/4)%4],Vector3.ZERO,false,slot)
			node_for(sheen,glow,Vector3.ZERO,false,slot).rotation.x=PI*.5

func update_view(r: R, t: float, _dt: float) -> void:
	if day.volumetric_fog_enabled:
		day.volumetric_fog_enabled=false
	var d := r.distance
	sea.set_shader_parameter("tick",t)
	_shoal.set_shader_parameter("tick",t)
	_falls.set_shader_parameter("tick",t)
	tide.position.z = -4.*floorf(d*.25)
	var pos := R.at(d,r.across)
	sea.set_shader_parameter("is_wet",r.stage==1)
	sea.set_shader_parameter("keel",Vector4(pos.x,pos.z,cos(R.heading(d)),-sin(R.heading(d))))
	var dusk := smoothstep(966.,1284.,d)
	if absf(dusk-_twilight)>.006:
		_twilight=dusk
		sea.set_shader_parameter("dusk",dusk)
		sun.light_color=Color("fff0cb").lerp(Color("ffad83"),dusk)
		sun.light_energy=1.586-.43*dusk
		day.ambient_light_color=Color("d6ecff").lerp(Color("ccbded"),dusk)
		day.fog_light_color=Color("a4dcff").lerp(Color("ffbc8c"),dusk)
		sky.set_light({"sun_elevation":41.-33.*dusk,"sun_azimuth":17.,"windows":0.,
				"sky_horizon":day.fog_light_color,"sky_top":Color("237de2").lerp(Color("675ba8"),dusk)},.0)
	for i in items.size():
		var obj := items[i]
		var mark: Dictionary = r.markers[i]
		var ahead := float(mark.at)-d
		obj.visible = ahead>=(-4.37 if int(mark.kind)==R.Kind.ARCH else -.21) and ahead<107.
		if not obj.visible:continue
		var p: Vector3 = obj.get_meta("original")
		if mark.kind==R.Kind.SHARD:
			obj.position.y=p.y+.134*sin(4.12*t+i*.761)
			obj.get_child(0).rotation.y = t*2.25+i*.581
		elif mark.kind==R.Kind.REEF and r.stage==1:
			obj.position.y=.094*sin(t*3.3+i*.24)
		elif mark.kind==R.Kind.ARCH:
			obj.rotation.z=t*.19+.03*i
	for i in _boats.size():
		var boat := _boats[i]
		if abs(boat.position.z+d)<180.:
			boat.rotation.z = .047*sin(i+t*2.249)
			boat.rotation.x = .028*sin(i*.71+t*1.69)
