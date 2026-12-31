extends Node3D
## Isolated tabletop. The coordinates refer to the same metres as world.json.
## The race has a symbolic start at sea. No map locations are changed here.
const HUD_POINTS:=[
	Vector3(-.4,.32,-.2),Vector3(41.,.262,-3.),Vector3(113.,.272,-2.),
	Vector3(148.,.221,83.),Vector3(-3.,.205,-61.),Vector3(14.7,.376,-151.25),
	Vector3(-17.,.526,-449.),Vector3(455.75,.372,-423.2),Vector3(458.5,.71,-50.56),
	Vector3(744.75,.925,-279.9),Vector3(290.,.497,-287.82),Vector3(498.,.619,-248.93),
	Vector3(364.3,.393,88.72),Vector3(59.5,.368,233.37)]
const SAMPLE:=preload("res://shaders/coast_atlas.gdshader")
const VESSEL:="res://assets/coast/atlas_junk.glb"
const TERRAIN:="res://assets/coast/atlas_world.glb"
const PROPS:=preload("res://scripts/world/props.gd")
var points:Array=HUD_POINTS
var eye:Camera3D
var bearing:=-.071
var tilt:=.795
var zoom:=1.
var center:=Vector3(0.,.137,0.)
var _focus:=Vector3(0.,.137,0.)
var _yaw:=-.071
var _pitch:=.795
var _span:=1.
var _dusk:=.0
var _night:=.0
var _sun:DirectionalLight3D
var _rim:DirectionalLight3D
var _air:Environment
var _surfaces:Array[ShaderMaterial]=[]
var _waves:ShaderMaterial
var _age:=0.
var _sails:Array[Node3D]=[]
var hour:=0
var moving:=false


func pin(i:int)->Vector3:
	var pos:Vector3=points[i]
	return Vector3((pos.x-310.)*.01,pos.y,(pos.z+144.)*.01)


func setup(phase:int)->void:
	hour=phase
	eye=Camera3D.new()
	eye.projection=Camera3D.PROJECTION_ORTHOGONAL
	eye.near=.11
	eye.far=39.
	eye.keep_aspect=Camera3D.KEEP_HEIGHT
	add_child(eye)
	eye.make_current()
	var world:=WorldEnvironment.new()
	world.set_meta("independent_lighting",true)
	_air=Environment.new()
	_air.background_mode=Environment.BG_COLOR
	_air.background_color=Color("102e31")
	_air.tonemap_exposure=.634 if RenderingServer.get_current_rendering_method()!="gl_compatibility" else .665
	_air.tonemap_mode=Environment.TONE_MAPPER_ACES
	_air.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	_air.adjustment_enabled=true
	_air.adjustment_contrast=1.052
	_air.adjustment_saturation=1.022
	_air.ssao_enabled=Settings.is_high() and RenderingServer.get_current_rendering_method()=="forward_plus"
	_air.ssao_radius=.235
	_air.ssao_intensity=1.223
	_air.glow_enabled=Settings.is_high() and RenderingServer.get_current_rendering_method()!="gl_compatibility"
	_air.glow_intensity=.536
	world.environment=_air
	add_child(world)
	_sun=DirectionalLight3D.new()
	add_child(_sun)
	if not Settings.mobile_web:
		_sun.shadow_enabled=true
		_sun.shadow_opacity=.783
		_sun.shadow_bias=.013
		_sun.shadow_normal_bias=.809
		_sun.shadow_blur=1.342
		_sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
		_sun.directional_shadow_max_distance=31.
	_rim=DirectionalLight3D.new()
	add_child(_rim)
	_rim.rotation_degrees=Vector3(-26.,131.,0.)
	var map:=(load(TERRAIN) as PackedScene).instantiate() as Node3D
	add_child(map)
	for mi:MeshInstance3D in PROPS.meshes(map):
		match mi.name:
			"Relief":
				_waves=_paint("relief")
				mi.material_override=_waves
			"Windowlight":mi.material_override=_paint("lamps")
			"Ornament":mi.material_override=_paint("gilded")
			"Woods":mi.material_override=_paint("foliage")
			_:mi.material_override=_paint()
	var sail:=_paint()
	for i in 4:
		var boat:=(load(VESSEL) as PackedScene).instantiate() as Node3D
		PROPS.coat_joinery(boat,sail)
		boat.scale=Vector3.ONE*[.805,.663,1.11,.876][i]
		add_child(boat)
		_sails.append(boat)
	update_board(.0,true)


func _paint(role:="")->ShaderMaterial:
	var cover:=ShaderMaterial.new()
	cover.shader=SAMPLE
	cover.set_shader_parameter("waves",preload("res://assets/coast/swells.png"))
	if role!="":cover.set_shader_parameter(role,true)
	_surfaces.append(cover)
	return cover


func _sail()->void:
	for j in _sails.size():
		var base:Vector2=[Vector2(13.,118.),Vector2(292.,192.),Vector2(571.,243.),Vector2(-115.,-10.)][j]
		var a:float=_age*[.194,-.247,.148,.253][j]+j*.852
		var radius:Vector2=[Vector2(29.,21.),Vector2(19.,32.),Vector2(63.,21.),Vector2(24.,36.)][j]
		var pos:Vector2=base+Vector2.from_angle(a)*radius
		var ship:=_sails[j]
		ship.position=Vector3((pos.x-310.)/100.,.014+.006*cos(.913*_age+1.5*j),(pos.y+144.)/100.)
		ship.rotation.y=atan2(-sin(a)*radius.x,cos(a)*radius.y)+(PI if j==1 else .0)
		ship.rotation.z=.059*sin(1.41*_age+j*3.)


func _sky(alpha:float)->void:
	_night=lerpf(_night,float(hour==2),alpha)
	_dusk=lerpf(_dusk,float(hour==1),alpha)
	_air.ambient_light_color=Color("c9e6ff").lerp(Color("efdcf5"),_dusk).lerp(Color("739ac5"),_night)
	_air.ambient_light_energy=.358-.061*_night
	_sun.light_energy=1.227-.154*_dusk-.134*_night
	_sun.light_color=Color("ffedcf").lerp(Color("ffa55d"),_dusk).lerp(Color("8aa6f7"),_night)
	_sun.rotation_degrees=Vector3(-51.+24.*_dusk,-43.,0.)
	_rim.light_energy=.319+.146*_dusk
	_rim.light_color=Color("fff5dc").lerp(Color("ffbd79"),_dusk).lerp(Color("5581ce"),_night)
	for m in _surfaces:
		m.set_shader_parameter("night",_night)
		m.set_shader_parameter("twilight",_dusk)


func to_point(index:int)->void:
	var stop:=pin(index)
	var weight:=1.-smoothstep(.507,1.,zoom)
	center=Vector3(stop.x*weight,.216,stop.z*weight)


func wide()->void:
	zoom=1.
	center=Vector3(0.,.137,0.)
	bearing=-.071
	tilt=.795


func detail(i:int)->void:
	zoom=.294
	tilt=.582
	to_point(i)


func drag(delta:Vector2)->void:
	var normal:=Vector3(sin(bearing),.0,cos(bearing))
	var across:=Vector3(normal.z,0.,-normal.x)
	center+=(normal*delta.y/sin(tilt)-across*delta.x)*eye.size
	center.x=clampf(center.x,-5.35,5.35)
	center.z=clampf(center.z,-4.46,4.46)


func turn(delta:Vector2)->void:
	bearing=wrapf(bearing+delta.x,-PI,PI)
	tilt=clampf(tilt+delta.y,.358,1.398)


func dolly(change:float,index:int)->void:
	zoom=clampf(zoom*change,.203,1.22)
	to_point(index)


func update_board(dt:float,snap:=false)->void:
	_age+=dt
	var f:=1.-exp(-dt*8.45) if not snap else 1.
	if snap or absf(float(hour==2)-_night)+absf(float(hour==1)-_dusk)>.001:
		_sky(f*.663 if not snap else 1.)
	_pitch=lerpf(_pitch,tilt,f)
	_yaw=lerp_angle(_yaw,bearing,f)
	_span=lerpf(_span,zoom,f)
	_focus=_focus.lerp(center,f)
	moving=(_focus-center).length()>.0003 or absf(_span-zoom)>.001 or absf(angle_difference(_yaw,bearing))>.0004 or absf(_pitch-tilt)>.0004
	var w:=absf(cos(_yaw))*11.49+absf(sin(_yaw))*9.68
	var h:=(absf(cos(_yaw))*9.68+absf(sin(_yaw))*11.49)*sin(_pitch)+1.019*cos(_pitch)
	var dims:=eye.get_viewport().get_visible_rect().size
	var base:=maxf(w*dims.y/dims.x,h)
	eye.size=lerpf(8.36,base*1.041,smoothstep(.535,.992,_span))*_span
	var direction:=Vector3(sin(_yaw)*cos(_pitch),sin(_pitch),cos(_yaw)*cos(_pitch))
	eye.look_at_from_position(_focus+direction*18.,_focus)
	if _waves:_waves.set_shader_parameter("phase",_age)
	_sail()
