extends Node3D
## Night fittings for the field equipment and the fourteen offshore lamps.
## The same two material instances serve a whole loaded route.
const RIPPLE:=preload("res://shaders/coast_rivergold.gdshader")
const GLOW:=preload("res://shaders/coast_lantern_halo.gdshader")
var _paints:Array[ShaderMaterial]=[]
var _light:OmniLight3D
var _glass:StandardMaterial3D

func _ready()->void:
	name="NightPassage"
	add_to_group("coast_waylight")
	Clock.minute_changed.connect(_adjust)

func islets(locations:Array)->void:
	for surface in [true,false]:
		var geo:=MultiMesh.new()
		geo.transform_format=MultiMesh.TRANSFORM_3D
		if surface:
			var sheet:=PlaneMesh.new()
			sheet.size=Vector2(39.,39.)
			geo.mesh=sheet
		else:
			var glow:=QuadMesh.new()
			glow.size=Vector2(5.75,5.75)
			geo.mesh=glow
		geo.instance_count=locations.size()
		for i in locations.size():
			var xf:Transform3D=locations[i]
			var h:=xf.basis.y.length()*2.31
			var basis:=Basis.from_scale(Vector3(1.,h,1.)) if surface else Basis.IDENTITY
			geo.set_instance_transform(i,Transform3D(basis,xf.origin+Vector3.UP*(.021 if surface else h)))
		var field:=MultiMeshInstance3D.new()
		field.name="WaterGold" if surface else "BeaconHalo"
		field.multimesh=geo
		field.extra_cull_margin=3.
		field.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var paint:=ShaderMaterial.new()
		paint.shader=RIPPLE if surface else GLOW
		field.material_override=paint
		_paints.append(paint)
		add_child(field)
	_adjust()

func reading_lamp(point:Vector3)->void:
	position=point
	var globe:=MeshInstance3D.new()
	var shape:=SphereMesh.new()
	shape.radial_segments=12
	shape.rings=6
	shape.radius=.038
	shape.height=.087
	globe.mesh=shape
	globe.position.y=.029
	globe.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glass=StandardMaterial3D.new()
	_glass.albedo_color=Color("ffda83")
	_glass.emission_enabled=true
	_glass.emission=Color("ffb356")
	globe.material_override=_glass
	add_child(globe)
	var disk:=QuadMesh.new()
	disk.size=Vector2(.544,.544)
	var paint:=ShaderMaterial.new()
	paint.shader=GLOW
	_paints.append(paint)
	var aura:=MeshInstance3D.new()
	aura.mesh=disk
	aura.position=globe.position
	aura.material_override=paint
	aura.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(aura)
	_light=OmniLight3D.new()
	_light.name="SaddleLamp"
	_light.omni_range=2.73
	_light.omni_attenuation=.719
	_light.light_color=Color("ffbf76")
	_light.light_specular=.21
	_light.position=Vector3(0.,.205,.178)
	_light.shadow_enabled=false
	add_child(_light)
	_adjust()

func _adjust()->void:
	var level:=1.-smoothstep(271.,396.,Clock.minutes)*(1.-smoothstep(1041.,1160.,Clock.minutes))
	visible=level>.007
	for m in _paints:m.set_shader_parameter("evening",level)
	if _light:
		_light.light_energy=.794*level
		_glass.emission_energy_multiplier=2.64*level
