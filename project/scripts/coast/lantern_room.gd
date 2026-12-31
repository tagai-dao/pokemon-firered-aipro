extends Node3D
## Working port beacon. The map keeps its door text, blocking geometry and spawn.
const Props := preload("res://scripts/world/props.gd")
const MODEL := "res://assets/coast/harbour_beacon.glb"
var light:OmniLight3D
var _trim:ShaderMaterial
var _flash:StandardMaterial3D
var _rays:ShaderMaterial
var _drum:MeshInstance3D
var _pivot:Node3D
var _prop:Node3D
var _lamp:SpotLight3D
var _signs:Array[Label3D]=[]
var _budget:=true
var _dark:=.0
var _watch:=false
var guiding:=false
var _plumes:Array[MeshInstance3D]=[]
var _elapsed:=0.
var _recheck:=0.


static func place(garden:Node3D)->void:
	var tower=new()
	tower.name="Tidewatch"
	garden.add_child(tower)
	tower.setup(garden.get_parent())


func setup(prop:Node3D)->void:
	_prop=prop
	var shell:Node3D=(load(MODEL) as PackedScene).instantiate()
	add_child(shell)
	_trim=ShaderMaterial.new()
	_trim.shader=preload("res://shaders/coast_joinery.gdshader")
	Props.coat_joinery(shell,_trim)
	_prop.set_meta("geoms",Props.meshes(shell))
	_prop.set_meta("wall_bounds",AABB(global_position+Vector3(-1.876,-.155,-1.876),Vector3(3.752,13.531,3.752)))
	var glazing:=StandardMaterial3D.new()
	glazing.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	glazing.albedo_color=Color("80caca35")
	glazing.roughness=.141
	glazing.metallic=.24
	glazing.rim_enabled=true
	glazing.rim=.44
	shell.find_child("Glass",true,false).material_override=glazing
	_drum=shell.find_child("Lens",true,false)
	_flash=StandardMaterial3D.new()
	_flash.albedo_color=Color("fff7c9")
	_flash.vertex_color_use_as_albedo=true
	_flash.emission_enabled=true
	_flash.emission=Color("ffde83")
	_drum.material_override=_flash
	var cn:=TranslationServer.get_locale().begins_with("zh")
	_sign("定 潮 楼" if cn else "TIDEWATCH",Vector3(0,2.5,1.96),0.,.145)
	_sign("枯 叶 港" if cn else "VERMILION",Vector3(0,2.015,-1.837),PI,.147)
	_sign("航  海  图  志" if cn else "PILOT STATION",Vector3(0,.844,-1.837),PI,.094)
	if Engine.is_editor_hint():return
	light=OmniLight3D.new()
	light.light_color=Color("ffd49c")
	light.omni_range=7.99
	light.position=Vector3.UP*10.17
	add_child(light)
	_pivot=Node3D.new()
	_pivot.position=light.position
	add_child(_pivot)
	_lamp=SpotLight3D.new()
	_lamp.light_color=Color("ffeab7")
	_lamp.spot_range=42.
	_lamp.spot_angle=12.6
	_lamp.spot_attenuation=1.24
	_lamp.position=Vector3.FORWARD*.648
	_lamp.rotation.x=-.075
	_pivot.add_child(_lamp)
	_rays=ShaderMaterial.new()
	# Resolve after the sky/water transparency. Keep ordinary depth testing
	# so a roof or a ship still masks the rays when seen from the quay.
	_rays.render_priority=6
	_rays.shader=preload("res://shaders/coast_glint.gdshader")
	for s in [1.,-1.]:
		var plume:=MeshInstance3D.new()
		var cone:=CylinderMesh.new()
		cone.bottom_radius=3.91
		cone.top_radius=.311
		cone.height=38.
		cone.cap_top=false
		cone.cap_bottom=false
		cone.radial_segments=36
		plume.mesh=cone
		plume.rotation.x=s*(PI/2.-.056)
		plume.position=-plume.basis.y*19.
		plume.material_override=_rays
		plume.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pivot.add_child(plume)
		_plumes.append(plume)
	add_to_group("night_lights")
	add_to_group("harbour_light")
	var station:=preload("res://scripts/coast/pilot_station.gd").new()
	station.install(self)
	var clock:=get_tree().get_first_node_in_group("time_of_day")
	if clock:
		var state:Dictionary=clock.night_mult()
		set_period_mult(state.lamps,state.windows)
	else:set_period_mult(.0,.0)


func _sign(title:String,at:Vector3,angle:float,h:float)->void:
	var label:=Label3D.new()
	label.text=title
	label.font=UiKit.header_font()
	label.font_size=60
	label.outline_size=0
	label.pixel_size=h/60.
	label.modulate=Color("ffdf99")
	label.double_sided=false
	label.position=at
	label.rotation.y=angle
	label.visibility_range_end=42.
	add_child(label)
	_signs.append(label)


func set_period_mult(lamps:float,_windows:float)->void:
	_dark=clampf(lamps,.0,1.)
	_pivot.visible=_dark>.012
	_rays.set_shader_parameter("strength",_dark)
	_flash.emission_energy_multiplier=.152+4.83*_dark
	_trim.set_shader_parameter("lamps",_dark)
	light.light_energy=3.46*_dark
	_lamp.light_energy=12.7*_dark
	set_budget(_budget)


func set_budget(allowed:bool)->void:
	_budget=allowed
	light.visible=allowed and _dark>.013
	_lamp.visible=allowed and Settings.is_high() and light.visible


func point_at_channel(spot:Vector3,boost:float,close_up:float=.0)->void:
	guiding=true
	_pivot.visible=true
	_pivot.look_at(spot,Vector3.UP)
	_drum.rotation.y=_pivot.rotation.y
	_plumes[0].rotation.x=PI*.5
	_plumes[0].position=-_plumes[0].basis.y*19.
	_plumes[1].hide()
	_lamp.rotation.x=0.
	_lamp.light_energy=(22.+38.*boost)*lerpf(.74,1.,_dark)
	_lamp.visible=Settings.is_high()
	# The shaft can pass directly in front of the sail at midday.
	var attenuation:=lerpf(1.,lerpf(.517,.866,_dark),close_up)
	_rays.set_shader_parameter("strength",(lerpf(1.436,1.11,_dark)+boost*1.189)*attenuation)
	_flash.emission_energy_multiplier=5.12+3.*boost

func release_channel()->void:
	guiding=false
	_pivot.rotation=Vector3(0.,_elapsed*.714,0.)
	_drum.rotation.y=_pivot.rotation.y
	_plumes[0].rotation.x=PI*.5-.056
	_plumes[0].position=-_plumes[0].basis.y*19.
	_plumes[1].show()
	_lamp.rotation.x=-.075
	set_period_mult(_dark,_dark)

func _process(dt:float)->void:
	if guiding:return
	_elapsed+=dt
	_drum.rotation.y=_elapsed*.714
	_pivot.rotation.y=_drum.rotation.y
	_recheck-=dt
	if _recheck>.0:return
	_recheck=.113
	var show_sign:bool=not _prop.get_meta("cut_away",false)
	for label in _signs:label.visible=show_sign
	if _watch or _dark<.414 or Game.menu_open or Game.cutscene or Game.talking or Battle.in_battle:return
	var visitor:=Game.get_player()
	if visitor and visitor.global_position.distance_squared_to(global_position)<361. and visitor.controls_enabled:
		_watch=preload("res://scripts/coast/guide_voice.gd").say(Game.get_hud(),"beacon",Vector2(640,565),.412,295.)
