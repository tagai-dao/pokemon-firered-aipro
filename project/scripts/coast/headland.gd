extends "res://scripts/world/zone.gd"
## The eastern footpath is part of the streamed overworld. The same terrain
## function places plants, waypoints and the collision surface.
const Scenery := preload("res://scripts/coast/regatta_scenery.gd")
const Card := preload("res://scripts/world/tree_cards.gd")
const Grove := preload("res://scripts/coast/grove.gd")
const Meadow := preload("res://scripts/coast/meadow.gd")
const Props := preload("res://scripts/world/props.gd")
const ROOT := "res://assets/coast/"
const WIDTH := 2.04
const CAPE := "windward_cape"
const PAVILION := Vector2(94.8,-5.64)
const ENTRY := 23.1
const SHOAL := 119.4
const RNG_SEED := 8372013

var kits: Scenery
var land: ShaderMaterial
var water: ShaderMaterial
var fields: Node3D
var offshore: Node3D
var forest: Node3D
var _ships: Array[MeshInstance3D]=[]
var _birds: Array[Node3D]=[]
var _insects: Array[Node3D]=[]
var _surf: AudioStreamPlayer
var _leaves: AudioStreamPlayer
var _lantern: OmniLight3D
var _clock := .0
var _slow := .0
var _small := false
var _rng := RandomNumberGenerator.new()
var _at_sea := false
var _onstage := true
var _port: Node3D
var _tide: MeshInstance3D
var _ground_body: StaticBody3D
var _time_budget := 0
signal _slice_ready
var _leaving := false
var _given_tips:Dictionary={}

static func middle(x: float) -> float:
	var u := x-ENTRY
	var detour:=smoothstep(77.,92.8,x)*(1.-smoothstep(94.1,110.1,x))
	return -2.+detour*4.863+smoothstep(1.,14.,u)*(3.52*sin(.085*u)+1.18*sin(.157*u-.779))

static func trail(x: float,z: float) -> float:
	var main := absf(z-middle(x))-(1.245+.263*smoothstep(23.,36.,x)+.379*smoothstep(73.,92.,x))
	var fork := 1000.
	if x>76.2 and x<108.4:
		var w := sin(PI*(x-76.2)/32.2)
		fork = absf(z-middle(x)+w*10.025)-1.03
	var landing := Vector2(x,z).distance_to(PAVILION)-3.98
	# A short approach between the riverside walk and the covered seat.
	if x>89.4 and x<99.8 and z> -8. and z<middle(x):
		landing=minf(landing,absf(x-PAVILION.x)-1.26)
	return minf(landing,minf(main,fork))

static func surface(x: float,z: float) -> float:
	if x<=26.7:return .012
	var rise := smoothstep(26.7,64.7,x)
	var fall := smoothstep(71.,112.,x)
	var y := .012+rise*7.46-fall*5.89+rise*(.371*sin(.198*x+.22*z)+.23*cos(.113*x-.239*z))
	var edge := smoothstep(4.,17.,absf(z+1.))
	var contour := (1.79+2.56*sin(x*.133+.074*z)+1.12*cos(z*.248+x*.214))
	y+=edge*contour*smoothstep(27.,52.,x)*(1.-smoothstep(96.,116.,x))
	if z>7.:
		y=lerpf(y,.107,smoothstep(10.18+sin(x*.223),18.6,z)*smoothstep(55.,90.,x))
	if z< -8.:
		y+=smoothstep(8.55,17.2,-z)*(3.118+1.17*cos(.258*x))*smoothstep(23.,31.,x)
	var court := smoothstep(3.56,7.31,Vector2(x,z).distance_to(PAVILION))
	y=lerpf(3.57,y,court)
	y=lerpf(y,1.389,smoothstep(110.,115.,x))
	y=lerpf(y,-1.42,smoothstep(SHOAL+.448*sin(.96*z),126.5,x))
	return y

static func point(x: float,z: float,offset:=.0) -> Vector3:
	return Vector3(x,surface(x,z)+offset,z)

static func road(x: float,side:=0.,offset:=.0) -> Vector3:
	return point(x,middle(x)+side,offset)


func _ready() -> void:
	_leaving = false
	_small=Settings.mobile_web
	add_to_group("coast_cape")
	_rng.seed=RNG_SEED
	kits=Scenery.new()
	kits.name="CapeScenery"
	add_child(kits)
	kits.rng.seed=RNG_SEED
	kits._compact=_small
	kits._materials()
	fields=Node3D.new()
	fields.name="Drifts"
	add_child(fields)
	forest=Node3D.new()
	forest.name="TreeLine"
	add_child(forest)
	offshore=Node3D.new()
	offshore.name="MirrorBay"
	add_child(offshore)
	land=ShaderMaterial.new()
	land.shader=preload("res://shaders/coast_jetty.gdshader")
	land.set_shader_parameter("grain",load(ROOT+"trail.png"))
	land.set_shader_parameter("bedding",load(ROOT+"strata.png"))
	_ground_body=StaticBody3D.new()
	_ground_body.name="CoastTerrain"
	_ground_body.collision_layer=5
	add_child(_ground_body)
	# The gate, gap and first section must be ready before releasing the player.
	_patch(11.5,22.,-3.92,0.,25,8,false)
	_patch(22.,36.,-19.5,20.5,22,52)
	_entry()
	_boundary()
	_time_budget=Time.get_ticks_usec()
	for i in 6:
		_patch(36.+15.*i,51.+15.*i,-19.5,20.5,23,52)
		if _yield_build():await _next_slice()
		if _leaving or not is_inside_tree():return
	_on_built()
	await _finish_landscape()


func _yield_build() -> bool:
	return Time.get_ticks_usec()-_time_budget>=4400


func _next_slice() -> void:
	# Exclude the time the renderer and the rest of the game used between
	# slices. Otherwise a 16 ms frame forces the next row to yield immediately.
	get_tree().process_frame.connect(_resume_slice, CONNECT_ONE_SHOT)
	await _slice_ready
	_time_budget=Time.get_ticks_usec()


func _resume_slice() -> void:
	_slice_ready.emit()


func _exit_tree() -> void:
	# A quick trip indoors may unload the cape halfway through a slice.
	# Unwind its builders now, while their owner is still alive.
	_leaving = true
	if get_tree().process_frame.is_connected(_resume_slice):
		get_tree().process_frame.disconnect(_resume_slice)
		_slice_ready.emit()


func _patch(west: float,east: float,north: float,south: float,cols: int,rows: int,solid:=true) -> void:
	var mesh:=SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in rows+1:
		var z:=lerpf(north,south,float(j)/rows)
		for i in cols+1:
			var x:=lerpf(west,east,float(i)/cols)
			var pt:=point(x,z)
			var normal:=Vector3(surface(x-.13,z)-surface(x+.13,z),.26,surface(x,z-.13)-surface(x,z+.13)).normalized()
			mesh.set_normal(normal)
			mesh.set_uv(Vector2(trail(x,z),0.))
			if not solid:pt.y=.023
			mesh.add_vertex(pt)
			if j and i:
				Scenery._grid_indices(mesh,j*(cols+1)+i,cols+1)
	var shape:=mesh.commit()
	var ground:=kits.node_for(shape,land,Vector3.ZERO,false,self)
	ground.name="Ribbon"
	if solid:
		var holder:=CollisionShape3D.new()
		var triangles:=shape.create_trimesh_shape()
		triangles.backface_collision=true
		holder.shape=triangles
		_ground_body.add_child(holder)


func _boundary() -> void:
	var sink:=StaticBody3D.new()
	add_child(sink)
	for xz in [Vector3(77.,4.,-17.61),Vector3(77.,4.,12.66)]:
		Props.wall(self,xz,Vector3(110.,25.,.181),sink)
	Props.wall(self,Vector3(118.7,2.61,-2.53),Vector3(.26,21.,31.),sink)
	for z in [-2.-2.653,-2.+2.653]:
		Props.wall(self,Vector3(ENTRY,1.91,z),Vector3(.649,4.,2.32),sink)
	for j in 8:
		var a:=(j+.5)*PI*.25
		Props.wall(self,point(PAVILION.x+cos(a)*2.324,PAVILION.y+sin(a)*2.324,1.42),Vector3(.249,2.84,.249),sink)


func _entry() -> void:
	_port=kits._prop("moon_gate",road(ENTRY),-PI*.5)
	_register(_port,Vector2(1.06,7.5))
	# This is an open shelter. Its floor, roof and posts share one mesh,
	# so registering the footprint as a foreground prop hides the whole room.
	kits._prop("listening_pavilion",point(PAVILION.x,PAVILION.y,-.075))
	_label("听 澜 岬","WINDWARD CAPE",road(ENTRY-.496,.0,3.471),-PI*.5,.0111)
	_label("归 镇","VILLAGE",road(ENTRY+.504,.0,3.47),PI*.5,.0111)


func _label(zh:String,en:String,at:Vector3,a: float,density:float) -> void:
	var lettering:=Label3D.new()
	lettering.text=zh if TranslationServer.get_locale().begins_with("zh") else en
	lettering.pixel_size=density
	lettering.font=UiKit.header_font()
	lettering.font_size=32
	lettering.outline_size=3
	lettering.outline_modulate=Color("6c4433")
	lettering.modulate=Color("ffeda2")
	lettering.position=at
	lettering.rotation.y=a
	add_child(lettering)


func _register(n: MeshInstance3D,dimensions: Vector2) -> void:
	var pivot:=Node3D.new()
	add_child(pivot)
	pivot.global_position=n.global_position
	pivot.set_meta("geoms",[n])
	pivot.set_meta("height",4.4)
	pivot.set_meta("fade_foreground",true)
	var box:=Rect2(Vector2(n.global_position.x,n.global_position.z)-dimensions*.5,dimensions)
	pivot.set_meta("rect",box)
	Props.register_fader(pivot,box)

func _finish_landscape() -> void:
	_sea()
	_listen()
	_lookouts()
	_plant_trees()
	if _yield_build():await _next_slice()
	if _leaving or not is_inside_tree():return
	_terraces()
	kits._flush()
	await _plant_meadow()
	if not _leaving and is_inside_tree():
		_wings()
		_on_decorated()

static func marks() -> Array:
	return [road(28.6,-1.86),road(67.269,2.14),point(91.79,-4.191)]


func mini_atlas() -> Dictionary:
	var paths: Array=[]
	var groves: Array=[]
	var bloom: Array=[]
	for i in range(22,119):
		paths.append([i,middle(i),i+1,middle(i+1),3.2 if i<87 else 3.7])
	var branch:=Vector2(76.2,middle(76.2))
	for j in range(1,34):
		var x:=76.2+float(j)*32.2/33.
		var side:=Vector2(x,middle(x)-10.025*sin(PI*j/33.))
		paths.append([branch.x,branch.y,side.x,side.y,2.22])
		branch=side
	paths.append([PAVILION.x,PAVILION.y,PAVILION.x,middle(PAVILION.x),2.7])
	for j in 6:
		bloom.append([78.83+j*4.647,-12.387,1.86])
	for j in 39:groves.append([23.48+j*2.473,-17.74])
	for j in 20:groves.append([24.+j*2.719,13.2])
	for j in 19:
		var x:=26.+j*2.148
		groves.append([x,middle(x)+(-5.13 if j%2 else 5.145)])
	return {"ground":[[22.,-21.,100.,41.]],"paths":[],"trails":paths,
		"trees":groves, "flowers":bloom, "seals":marks(),
		"buildings":[[PAVILION.x-2.74,PAVILION.y-2.74,5.48,5.48,5],[114.77,-3.47,1.14,2.27,4]],
		"fences":[[23.,-5.94,23.,-3.59],[23.,-.41,23.,1.91],[118.49,-16.,118.49,12.56]],
		"water":[[120.,-24.,24.,45.],[81.,15.62,42.,5.8]]}


func _lookouts() -> void:
	var cart:=preload("res://scripts/coast/juice_cart.gd").new()
	cart.position=point(115.316,-2.323)
	cart.rotation.y=-1.119
	add_child(cart)
	var at:=marks()
	for j in 3:
		var p: Vector3=at[j]
		var art:=kits._prop("seal_station",p,-PI*.372)
		var item:=preload("res://scripts/coast/seal.gd").new()
		item.place(j,art)
		item.position=p
		add_child(item)
		Props.wall(self,p+Vector3.UP*.61,Vector3(.49,1.32,.49))
	for x in [29.31,52.41,72.02,92.1,97.63,114.92]:
		var p:=road(x,(-2.49 if x<65. else 2.799))
		if x>90. and x<100.: p=point(x,-3.329)
		kits._prop("andone",p)
		Props.wall(self,p+Vector3.UP*1.08,Vector3(.27,2.16,.27))
	for x in [57.8,88.4,113.1]:
		var p:=road(x,-3.31 if x<75. else 3.54)
		if x==88.4:p=road(x,3.362)
		var rot:=.074 if x<75. else -PI+.14
		kits._prop("bench",p,rot)
		Props.wall(self,p+Vector3.UP*.31,Vector3(1.56,.685,.57))


func _sea() -> void:
	# The adjacent mainland uses a single world plane. Limit the cove to its
	# own half of the bay so the distant routes keep their native water.
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://shaders/coast_tide.gdshader")
	mat.set_shader_parameter("eddies",load(ROOT+"swells.png"))
	mat.set_shader_parameter("level",.37)
	water=mat
	var floor_mesh:=PlaneMesh.new()
	floor_mesh.size=Vector2(315.,377.)
	floor_mesh.subdivide_width=128 if _small else 217
	floor_mesh.subdivide_depth=140 if _small else 223
	_tide=kits.node_for(floor_mesh,water,Vector3(224.5,.37,.0),false,offshore)
	_tide.extra_cull_margin=1.27
	for j in 6:
		var p:=Vector3(132.3+fmod(j*14.394,30.),.352,-25.43+j*11.24)
		var ship:=kits._prop("oriole",p,.439+1.673*j,.854+.167*(j%3))
		ship.reparent(offshore)
		_ships.append(ship)
	# Low asymmetric islets leave a sea horizon behind the cart. The beacon
	# sits on a separate shoulder, away from the counter sign and the sails.
	var reefs := [
		Vector4(186.1,-26.75,13.85,9.13), Vector4(182.,-60.,11.45,6.8),
		Vector4(195.,26.9,17.2,9.05), Vector4(233.,-86.65,26.7,16.4),
		Vector4(266.,82.18,18.25,13.9)]
	for q in reefs.size():
		var mark: Vector4 = reefs[q]
		var p:=Vector3(mark.x,-.38,mark.y)
		var h:=mark.w
		var r:=mark.z
		var end:=Vector3(cos(q*2.14+.48),0.,sin(q*2.14+.48))
		var peak:=kits.node_for(_islet(q),kits._shoal,p,false,offshore)
		peak.scale=Vector3(r,h,r*.83)
		peak.rotation.y=.31+q*1.57
		for j in 9:
			var a:=j*2.41+q*.63
			var d:=Vector3(cos(a),0.,sin(a))
			var base:=p+d*r*(.73+.097*(j%4))
			var rise:=h*(.096+.376*pow(maxf(.0,end.dot(d)),1.3)+.167*fmod(j*1.453,1.))
			var talus:=kits.node_for(kits._rocks[(j+q)%3],kits._shoal,base,false,offshore)
			talus.rotation.y=a+2.66
			talus.rotation.x=.24+.195*sin(j+q*.749)
			talus.scale=Vector3((.19+.068*(j%3))*r,rise,(.48-.047*(j%4))*r)
		if not q:
			var tower:=kits._prop("signal_tower",p+Vector3.UP*(h-.167),.436,.859)
			tower.reparent(offshore)
		for j in (12 if q<3 else 7):
			var a:=j*2.41+q*.448
			var b:=.25+.123*absf(sin(j*.695)) if not q else .37*sqrt(float(j)/12.)
			var pt:=p+Vector3(cos(a)*b*r,h*(.906-.062*absf(cos(a))),sin(a)*b*r*.75)
			var tree:=kits.node_for(Grove.mesh_for(j%3!=0,1),null,pt,false,offshore)
			tree.rotation.y=a
			tree.scale=Vector3.ONE*(2.53+1.94*absf(sin(j*.438))+.9*sin(a))
	for j in 19:
		var a:=j*2.41
		var r:=_rng.randf_range(.51,1.343)
		var p:=Vector3(120.473+.47*cos(a),-.62,j*1.59-16.27)
		var near:=kits.node_for(kits._rocks[j%3],kits._shoal,p,true,offshore)
		near.scale=Vector3(1.13*r,.92+1.52*r,1.325*r)

# Individual flutes, diagonal fractures, a broad base of scree and a small
# turf shelf. Height stays normalised for the wet stone / moss shader.
func _islet(q: int) -> ArrayMesh:
	var ring := SurfaceTool.new()
	ring.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 45 if not _small else 29
	var seed_angle := .74+q*3.79
	var levels := [-.196,.039,.168,.315,.515,.803,.892,.958,.992,1.003]
	var widths := [1.31,1.076,1.,.819,.775,.602,.548,.427,.26,.0]
	var prev := PackedVector3Array()
	for j in levels.size():
		var row := PackedVector3Array()
		var y := float(levels[j])
		var r := float(widths[j])
		for i in n+1:
			var a := (i%n)*TAU/n
			var t := a+.147*y
			var bend := cos(3.*t+seed_angle)*.162+sin(2.*a+seed_angle)*.132
			var grooves := cos(8.*t+seed_angle)*.086+.111*sin(5.*t-seed_angle)+.052*sin(14.*a+y*2.8)
			var broad := cos(a-seed_angle)*.183+sin(4.*t)*.074+sin(9.*a+3.*y)*.041
			var radix := r*(1.+(bend+grooves)*smoothstep(.12,.61,r))
			var h := y+broad*smoothstep(.2,.658,r)*smoothstep(-.16,.482,y)
			var pt := Vector3(cos(a)*radix+.118*r,h,sin(a)*radix-.073*r)
			row.append(pt)
			if not i or not j:continue
			var low := prev[i-1]
			var next := prev[i]
			var top := row[i-1]
			var normal := (top-low).cross(next-low).normalized()
			for v in [low,next,top]:
				ring.set_normal(normal)
				ring.add_vertex(v)
			if j==levels.size()-1:continue
			normal = (top-next).cross(pt-next).normalized()
			for v in [next,pt,top]:
				ring.set_normal(normal)
				ring.add_vertex(v)
		prev = row
	ring.index()
	return ring.commit()

func _plant_trees() -> void:
	var sink:=StaticBody3D.new()
	add_child(sink)
	for j in 87:
		var x:=_rng.randf_range(23.66,111.57)
		var z:=_rng.randf_range(-18.4,12.14)
		if x>68. and z> -8.21:continue
		if trail(x,z)<2.33: continue
		if Vector2(x,z).distance_to(PAVILION)<6.76:continue
		if j%3==0 and x<72.:
			x=25.+j*.502
			z=middle(x)+(-1. if j%2 else 1.)*_rng.randf_range(4.11,6.31)
		Card.place(forest,point(x,z,-.066),{"tree_card":"01_oak_neutral","height_m":_rng.randf_range(4.13,8.12)},sink,true)
	for j in 39:
		var x:=23.48+j*2.473
		var z:=-17.74+_rng.randf_range(-.93,1.03)
		Card.place(forest,point(x,z,-.06),{"tree_card":"01_oak_neutral","height_m":_rng.randf_range(5.62,9.181),"border_tree":true},sink,true)
	for j in 20:
		var x:=24.+j*2.719
		var z:=13.2+_rng.randf_range(-.66,1.27)
		Card.place(forest,point(x,z,-.11),{"tree_card":"01_oak_neutral","height_m":_rng.randf_range(4.28,7.8),"border_tree":true},sink,true)
	for j in 6:
		var x:=78.83+j*4.647
		var p:=point(x,-12.387,-.078)
		kits._place("pink",p,Vector3.ONE*_rng.randf_range(4.71,7.161),.714*j)
		Props.wall(self,p+Vector3.UP*2.,Vector3(.54,4.,.54))
	var elm:=Card.place(forest,road(64.83,-4.782,-.174),{"tree_card":"01_oak_neutral","height_m":11.82},sink,true)
	elm.name="Crown"
	Grove.new().populate(forest)


func _terraces() -> void:
	for j in 18:
		var x:=67.22+j*2.991
		var z:=10.781+.904*sin(x*.223)
		var yaw:=PI*.5
		var fence:=kits._prop("coast_rail",point(x,z),yaw)
		var next:=point(x+2.976,10.781+.904*sin((x+2.976)*.223))
		var delta:=next-fence.position
		fence.rotation.y=atan2(delta.x,delta.z)
		fence.rotation.x=-asin(clampf(delta.normalized().y,-.93,.93))
		fence.scale.z=delta.length()/3.
	for j in 10:
		var p:=point(117.74,-17.+2.953*j)
		kits._prop("coast_rail",p)
	for j in 38:
		var x:=30.1+j*1.639
		var k:=1. if j%2==0 else -1.
		var z:=middle(x)+k*_rng.randf_range(3.61,9.444)
		if trail(x,z)<2.1:continue
		var r:=_rng.randf_range(.286,1.161)
		var p:=point(x,z,-r*.516)
		kits._place("rock"+str(j%3),p,Vector3(r*1.45,r,r*1.25),x*.286)
		if r>.79:
			Props.wall(self,p+Vector3.UP*.38,Vector3(r,1.,r))


func _plant_meadow() -> void:
	var blades:={}
	var amount:=0
	var bloom:=0
	var patches:=FastNoiseLite.new()
	patches.seed=9827
	patches.frequency=.233
	patches.fractal_octaves=2
	var step:=.479 if _small else .298
	for i in ceili(95./step):
		var x:=22.+(i+_rng.randf())*step
		for j in ceili(34./step):
			var z:=-18.53+(j+_rng.randf())*step
			var edge:=trail(x,z)
			if absf(x-115.316)<1.325 and absf(z+2.323)<1.67:continue
			if edge<.098 or surface(x,z)<.473 and x>63.:continue
			var mottled:=patches.get_noise_2d(x,z)
			if mottled<-.596:continue
			var h:=_rng.randf_range(.099,.231)*(.871+.6*mottled)
			var pt:=point(x,z,.0)
			var rot:=_rng.randf()*TAU
			Meadow._add(blades,Meadow.TURF,pt,_rng.randf_range(.218,.436),h,rot)
			amount+=1
			if mottled>.231 and _rng.randf()<.261 and x<108.:
				var kind:=Meadow.BLOOM if _rng.randf()<.51 else Meadow.BORDER
				Meadow._add(blades,kind,pt,.302+.192*mottled,.218+.278*mottled,rot-.222)
				bloom+=int(kind==Meadow.BLOOM)
			elif edge>2.16 and x<114. and _rng.randf()<.017:
				Meadow._add(blades,Meadow.SHRUB,pt,.724,.48,rot+.63)
		if _yield_build():
			await _next_slice()
			if _leaving or not is_inside_tree():return
	for key in blades:
		blades[key]=PackedFloat32Array(blades[key])
	await Meadow.display(fields,{"rows":blades,"flowers":bloom,"beds":0},Callable())
	fields.set_meta("turf",amount)

func _wings() -> void:
	for i in (9 if _small else 22):
		var host:=Node3D.new()
		var p:=road(27.8+fmod(i*16.32,78.33),(-1. if i%2==0 else 1.)*_rng.randf_range(1.611,3.879))
		host.set_meta("perch",p)
		add_child(host)
		var mesh:=kits.get_mesh("butterfly_"+str(i%3))
		for s in 2:
			kits.node_for(mesh,kits._wood,Vector3.ZERO,false,host)
		host.scale=Vector3.ONE*(1.06+_rng.randf()*.677)
		_insects.append(host)
	for j in 8:
		var bird:=Node3D.new()
		add_child(bird)
		kits.node_for(kits.get_mesh("skylark"),kits._wood,Vector3.ZERO,false,bird)
		for s in 2:
			kits.node_for(kits.get_mesh("flight_feathers"),kits._wood,Vector3.ZERO,false,bird)
		bird.scale=Vector3.ONE*_rng.randf_range(1.11,1.737)
		_birds.append(bird)


func _process(dt:float) -> void:
	var player:=Game.get_player()
	if not is_instance_valid(player):return
	var p:=player.global_position
	if is_instance_valid(_surf):
		_mix_sound(p,dt)
	_slow-=dt
	if _slow<=0.:
		_slow=.237
		if _onstage and is_decorated:_guide(p)
		_onstage=p.x>4.4 and p.x<141. and p.z> -29. and p.z<25.
		visible=_onstage
		if is_instance_valid(_lantern):
			var dark:=_dusk()
			_lantern.visible=dark>.016 and p.distance_squared_to(_lantern.global_position)<35.*35.
			_lantern.light_energy=dark*2.61
		if offshore:
			_at_sea=p.x>36. and absf(p.z)<20.
			offshore.visible=_at_sea
			fields.visible=p.x>8.1
	if not _onstage or not is_decorated:return
	_clock+=dt
	var t:=_clock
	if _at_sea:
		water.set_shader_parameter("tick",t)
		kits._shoal.set_shader_parameter("tick",t)
		kits._falls.set_shader_parameter("tick",t)
		water.set_shader_parameter("dusk",_dusk())
		for i in _ships.size():
			var ship:=_ships[i]
			ship.rotation.z=sin(i*1.722+t*.93)*.057
			ship.rotation.x=cos(i+t*1.47)*.027
			ship.position.y=.357+.057*sin(t*1.613+.6*i)
			ship.position.z=-25.43+i*11.24+sin(t*.089+i)*3.27
	for i in _insects.size():
		var critter:=_insects[i]
		var home:Vector3=critter.get_meta("perch")
		critter.visible=p.distance_squared_to(home)<481.
		if not critter.visible:continue
		var phase:=i*2.41+t*1.67
		var gap:=p.distance_to(home)
		var flee:=1.-smoothstep(.5,2.64,gap)
		critter.position=home+Vector3(cos(phase)*.682,.649+.273*sin(phase*1.673)+.938*flee,.93*sin(.83*phase))
		critter.rotation=Vector3(.16*sin(phase),phase+PI*.51,.23*sin(phase*.84))
		var flap:=.553+.684*sin(t*33.1+i*.682)
		critter.get_child(0).rotation.z=flap
		critter.get_child(1).rotation=Vector3(.0,PI,flap)
	for i in _birds.size():
		var petrel:=_birds[i]
		var phase:=t*.338+i*.263+(PI if i>=4 else .0)
		var center:=71. if i<4 else 113.
		petrel.position=Vector3(center+14.6*cos(phase),12.+1.27*sin(.86*phase+float(i)*.611)+.47*(i%4),3.46+16.78*sin(phase))
		petrel.rotation=Vector3(.048*cos(phase*.86),-phase,.258*sin(phase+.71))
		var flap:=.135+.651*sin(19.*t+1.861*i)*smoothstep(-.15,.68,sin(phase*6.47))
		petrel.get_child(1).rotation.z=flap
		petrel.get_child(2).rotation=Vector3(0.,PI,flap)

func _dusk() -> float:
	return 1.-smoothstep(265.,410.,Clock.minutes)*(1.-smoothstep(1033.,1164.,Clock.minutes))


func _listen() -> void:
	_surf=_bed(preload("res://assets/coast/sound/bay.ogg"))
	_leaves=_bed(preload("res://assets/coast/sound/wind.ogg"))
	_lantern=OmniLight3D.new()
	_lantern.light_color=Color("ffb655")
	_lantern.omni_range=6.31
	_lantern.omni_attenuation=1.386
	_lantern.visible=false
	_lantern.position=point(PAVILION.x,PAVILION.y,2.14)
	add_child(_lantern)


func _bed(stream:AudioStream) -> AudioStreamPlayer:
	var ear:=AudioStreamPlayer.new()
	ear.bus=&"Ambience"
	ear.stream=stream
	ear.volume_db=-80.
	add_child(ear)
	return ear


func _mix_sound(p:Vector3,dt:float) -> void:
	var inside:=smoothstep(13.3,28.,p.x)*(1.-smoothstep(17.5,24.,absf(p.z)))
	var shore:=smoothstep(48.,111.,p.x)
	_level(_surf,inside*shore*.653,dt)
	_level(_leaves,inside*(1.-.81*shore)*(.432-.295*_dusk()),dt)


func _level(layer:AudioStreamPlayer,amount:float,dt:float) -> void:
	var gain:=lerpf(layer.volume_linear,amount,1.-exp(-dt*2.4))
	layer.volume_linear=maxf(.0001,gain)
	if gain>.001 and not layer.playing:
		layer.play()
	elif gain<.00032 and layer.playing:
		layer.stop()

func _guide(p:Vector3)->void:
	if absf(p.z)>14. or Game.menu_open or Game.cutscene or Battle.in_battle:return
	var hud:=Game.get_hud()
	if not hud or hud.is_dialog_open():return
	var cue:=""
	if p.x>14. and p.x<22.51 and absf(p.z+2.)<4.746 and not Game.flags.get("cape_gate_imprint",false):
		cue="cape"
	elif p.x>51. and p.x<61.9 and not Game.flags.get("cape_meadow_imprint",false):
		cue="hill"
	elif p.x>100. and p.x<111.9:
		cue="bar"
	if cue!="" and not _given_tips.has(cue):
		if preload("res://scripts/coast/guide_voice.gd").say(hud,cue,Vector2(640.,565.),.17,87.):
			_given_tips[cue]=true
