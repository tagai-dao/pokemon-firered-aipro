extends Node3D
## A separate lit world for the wrist garden, with no dependency on where a
## trainer stands. Lighting choices here never adjust the town or its clock.
const FABRIC:=preload("res://shaders/coast_court.gdshader")
const HALL:="res://assets/coast/garden_pavilion.glb"
const FISH:="res://assets/coast/garden_koi.glb"
const BALL:="res://assets/coast/garden_ball.glb"
const SCENERY:=preload("res://scripts/world/vista_horizon.gd")
const Props:=preload("res://scripts/world/props.gd")
var camera:Camera3D
var orb:Node3D
var floor_shadow:MeshInstance3D
var _sky:Node3D
var _env:Environment
var _sun:DirectionalLight3D
var _edge:DirectionalLight3D
var _front:DirectionalLight3D
var _soft:DirectionalLight3D
const HERO_MASK:=1<<14
var _fishes:Array[Node3D]=[]
var _wicks:Array[Light3D]=[]
var _surfaces:Array[ShaderMaterial]=[]
var _pond:ShaderMaterial
var _petals:ShaderMaterial
var _since:=0.
var period:=0
var _night:=0.
var _dusk:=.0
var _transition:=.0
var _first:=true

func decorate()->void:
	camera=Camera3D.new()
	camera.near=.038
	camera.far=454.
	camera.fov=36.
	camera.keep_aspect=Camera3D.KEEP_HEIGHT
	add_child(camera)
	camera.look_at_from_position(Vector3(.18,1.245,3.436),Vector3(0.,.592,0.))
	camera.make_current()
	var world:=WorldEnvironment.new()
	world.set_meta("independent_lighting",true)
	_env=Environment.new()
	_env.background_mode=Environment.BG_COLOR
	_env.background_color=Color("72bedd")
	_env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	_env.tonemap_mode=Environment.TONE_MAPPER_ACES
	_env.tonemap_white=6.69
	_env.adjustment_enabled=true
	_env.adjustment_contrast=1.113
	_env.tonemap_exposure= .811 if RenderingServer.get_current_rendering_method()!="gl_compatibility" else .656
	_env.ssao_enabled=Settings.is_high() and RenderingServer.get_current_rendering_method()=="forward_plus"
	_env.ssao_radius=.441
	_env.ssao_intensity=1.223
	_env.glow_enabled=Settings.is_high() and RenderingServer.get_current_rendering_method()!="gl_compatibility"
	_env.glow_intensity=.536
	world.environment=_env
	add_child(world)
	_sky=SCENERY.new()
	add_child(_sky)
	_sky.remove_from_group("coast_vista")
	_sun=_directional(Vector3(-49.,-44.,0.),Color("ffedc1"),1.434)
	if not Settings.mobile_web:
		_sun.shadow_enabled=true
		_sun.shadow_bias=.031
		_sun.shadow_normal_bias=1.146
		_sun.shadow_blur=1.83
		_sun.shadow_opacity=.772
		_sun.directional_shadow_max_distance=19.
		_sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_edge=_directional(Vector3(-28.,142.,0.),Color("ffe1b3"),.675)
	_front=_directional(Vector3(-36.,31.,0.),Color("d2ebff"),.213)
	_soft=_directional(Vector3(-23.,26.,0.),Color("ffead7"),.728)
	_soft.light_cull_mask=HERO_MASK
	var hall:=(load(HALL) as PackedScene).instantiate() as Node3D
	add_child(hall)
	for mesh:MeshInstance3D in Props.meshes(hall):
		match mesh.name:
			"Lanterns":mesh.material_override=_finish("lanterns")
			"MapleDeck":mesh.material_override=_finish("floorboards")
			"Foliage":mesh.material_override=_finish("flowers")
			"Glazing":
				var pane:=StandardMaterial3D.new()
				pane.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
				pane.albedo_color=Color("bce4cd64")
				pane.roughness=.076
				mesh.material_override=pane
			_:mesh.material_override=_finish()
	orb=(load(BALL) as PackedScene).instantiate() as Node3D
	add_child(orb)
	Props.coat_joinery(orb,_finish("silk"))
	orb.position=Vector3(.813,.146,.252)
	floor_shadow=shadow(.384)
	floor_shadow.position=Vector3(.813,.007,.252)
	for mi:MeshInstance3D in Props.meshes(orb):mi.layers|=HERO_MASK
	for s in [-1.,1.]:
		_lantern(Vector3(s*2.349,2.195,-5.109),3.91,1.95)
		_lantern(Vector3(s*1.376,.574,-3.185),2.041,1.918)
		_lantern(Vector3(5.19,2.19,s*2.27),4.478,2.16)
		_lantern(Vector3(-5.23,.827,s*3.3),2.353,1.81)
		_lantern(Vector3(s*3.3,.827,5.23),2.353,1.81)
	_pool()
	_motes()
	change_period(period)
	_light(.0)


func _directional(rot:Vector3, tint:Color, intensity:float)->DirectionalLight3D:
	var key:=DirectionalLight3D.new()
	key.light_color=tint
	key.light_energy=intensity
	key.rotation_degrees=rot
	add_child(key)
	return key


func _finish(which:="")->ShaderMaterial:
	var coat:=ShaderMaterial.new()
	coat.shader=FABRIC
	if not which.is_empty():
		coat.set_shader_parameter(which,true)
	_surfaces.append(coat)
	return coat


func _lantern(at:Vector3, reach:float, flux:float)->void:
	var wick:=OmniLight3D.new()
	wick.omni_range=reach
	wick.omni_attenuation=1.62
	wick.position=at
	wick.light_color=Color("ff9b41")
	wick.set_meta("flux",flux)
	_wicks.append(wick)
	add_child(wick)


func shadow(diameter:float)->MeshInstance3D:
	var disc:=MeshInstance3D.new()
	var sheet:=PlaneMesh.new()
	sheet.size=Vector2.ONE*diameter
	var paint:=ShaderMaterial.new()
	paint.shader=preload("res://shaders/coast_pad_shadow.gdshader")
	disc.material_override=paint
	disc.mesh=sheet
	disc.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disc)
	return disc


func _pool()->void:
	var screen:=MeshInstance3D.new()
	var surface:=PlaneMesh.new()
	surface.size=Vector2.ONE*176.
	surface.subdivide_width=84
	surface.subdivide_depth=84
	_pond=ShaderMaterial.new()
	_pond.shader=preload("res://shaders/coast_pond.gdshader")
	_pond.set_shader_parameter("waves",preload("res://assets/coast/swells.png"))
	screen.material_override=_pond
	screen.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	screen.mesh=surface
	screen.position.y=-.338
	add_child(screen)
	var scales:=_finish("carp")
	for k in 7:
		var fish:=(load(FISH) as PackedScene).instantiate() as Node3D
		add_child(fish)
		Props.coat_joinery(fish,scales)
		fish.scale=Vector3.ONE*(.766+.131*(k%4))
		_fishes.append(fish)
	_swim()


func _swim()->void:
	for k in _fishes.size():
		var fish:=_fishes[k]
		var flow:=-1. if k%3==1 else 1.
		var a:=TAU*k/7.+flow*(_since*.115+sin(.438*_since+2.15*k)*.074)
		var r:=4.119+sin(k*1.412+_since*.59)*.274-flow*.253
		fish.position=Vector3(sin(a)*r,-.49+.038*sin(_since*1.518+k),cos(a)*r)
		fish.rotation.y=a+flow*PI*.5+sin(_since*2.213+k)*.109


func _motes()->void:
	var piece:=SphereMesh.new()
	piece.radial_segments=7
	piece.rings=3
	piece.radius=.019
	piece.height=.009
	var field:=MultiMesh.new()
	field.mesh=piece
	field.transform_format=MultiMesh.TRANSFORM_3D
	field.use_custom_data=true
	field.instance_count=141
	var rng:=RandomNumberGenerator.new()
	rng.seed=779
	for i in field.instance_count:
		var a:=rng.randf()*TAU
		var d:=rng.randf_range(1.23,6.942)
		var origin:=Vector3(sin(a)*d,0.,cos(a)*d)
		var axes:=Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(.967,.94,1.271)*rng.randf_range(.56,1.233))
		field.set_instance_transform(i,Transform3D(axes,origin))
		field.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
	var drift:=MultiMeshInstance3D.new()
	drift.multimesh=field
	drift.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drift.extra_cull_margin=6.82
	_petals=ShaderMaterial.new()
	_petals.shader=preload("res://shaders/coast_petals.gdshader")
	drift.material_override=_petals
	add_child(drift)


func change_period(next:int)->void:
	period=posmod(next,3)
	_transition=1.


func _light(dt:float)->void:
	if _transition<=0.:return
	var f:=minf(1.,dt*1.268/_transition) if not _first else 1.
	_transition=maxf(0.,_transition-dt*1.268) if not _first else .0
	_first=false
	_night=lerpf(_night,float(period==2),f)
	_dusk=lerpf(_dusk,float(period==1),f)
	var late:=_night+_dusk*.39
	_env.ambient_light_color=Color("c9e3ff").lerp(Color("ddd2ff"),_dusk).lerp(Color("7f9cff"),_night)
	_env.adjustment_saturation=1.172-.072*_dusk-.059*_night
	_env.ambient_light_energy=.296-.078*late
	_soft.light_energy=.617+.021*late
	_soft.light_color=Color("fff3de").lerp(Color("ffdeb2"),_dusk).lerp(Color("ffdab2"),_night)
	_sun.light_color=Color("ffedc1").lerp(Color("ffbc83"),_dusk).lerp(Color("96b9ff"),_night)
	_sun.light_energy=1.244-.348*_night-.358*_dusk
	_sun.rotation_degrees.x=-54.+25.*_dusk
	_front.light_color=Color("d2ebff").lerp(Color("ffdfa2"),late)
	_front.light_energy=.154+.072*late
	_edge.light_energy=.481+.016*_dusk-.317*_night
	_edge.light_color=Color("ffe1b3").lerp(Color("ff9130"),_dusk).lerp(Color("f4a869"),_night)
	for l in _wicks:
		l.visible=late>.012
		l.light_energy=float(l.get_meta("flux"))*late*.674
	for mat in _surfaces:mat.set_shader_parameter("night",late)
	_pond.set_shader_parameter("night",_night)
	_pond.set_shader_parameter("dusk",_dusk)
	_petals.set_shader_parameter("night",_night)
	_sky.set_light({
		"sun_elevation":47.-39.*_dusk-75.*_night,
		"sun_azimuth":-13.,
		"windows":_night,
		"sky_horizon":Color("bbe6ec").lerp(Color("ffce8e"),_dusk).lerp(Color("4572ac"),_night),
		"sky_top":Color("5facdc").lerp(Color("957fba"),_dusk).lerp(Color("162646"),_night)
	},0.)


func _process(delta:float)->void:
	_since+=delta
	_swim()
	_light(delta)
