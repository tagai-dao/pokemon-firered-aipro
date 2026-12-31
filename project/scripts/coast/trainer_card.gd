extends SubViewport
## Animated thumbnails of the same rigs worn outside. The original
## TextureRect owns focus, layout and the loading fallback.
const Actor:=preload("res://scripts/aipro_model_visual.gd")
const Style:=preload("res://scripts/coast/travel_style.gd")
const Kit:=preload("res://scripts/coast/field_kit.gd")
var card:TextureRect
var stand:Node3D
var body:Node3D
var kit:Node
var active:=false
var _wave:=0.
var _time:=0.
var _watch:=false
var _weight:=0.

func mount(surface:TextureRect,choice:int)->bool:
	card=surface
	transparent_bg=true
	own_world_3d=true
	size=Vector2i(165,220) if Settings.mobile_web else Vector2i(330,440)
	render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	msaa_3d=Viewport.MSAA_DISABLED if Settings.mobile_web else Viewport.MSAA_2X
	var lens:=Camera3D.new()
	add_child(lens)
	lens.fov=22.
	lens.far=24.
	lens.near=.035
	lens.look_at_from_position(Vector3(0,1.176,4.63),Vector3(0,.791,.0))
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("fff8ef")
	env.ambient_light_energy=.51
	lens.environment=env
	for key in [[Vector3(-39,34,0),.86,Color("ffefd2")],[Vector3(-16,-134,7),.92,Color("b0eef9")]]:
		var sun:=DirectionalLight3D.new()
		sun.rotation_degrees=key[0]
		sun.light_energy=key[1]
		sun.light_color=key[2]
		add_child(sun)
	stand=Node3D.new()
	add_child(stand)
	var sprite:=Sprite3D.new()
	stand.add_child(sprite)
	body=Actor.attach(sprite,Style.MODEL[choice],1.6,false,true)
	if not is_instance_valid(body):return false
	if body._model_ready:_rigged()
	else:body.model_loaded.connect(_rigged,CONNECT_ONE_SHOT)
	return true

func _rigged()->void:
	body.set_enabled(true)
	body._motion.in_portrait=true
	body.pose(Vector3.BACK,&"Idle",1.)
	kit=Kit.new()
	kit.equip(body._sprite,body)
	kit.remove_from_group("expedition_kit")
	kit.set_process(false)
	card.texture=get_texture()

func _process(delta:float)->void:
	if not kit or not card.is_visible_in_tree():return
	if _watch!=active:
		_watch=active
		_wave=0.
	_time+=delta
	_wave+=delta
	_weight=lerpf(_weight,1. if active else 0.,1.-exp(-9.*delta))
	stand.rotation.y=lerpf(-.428,.079,_weight)+.055*sin(2.11*_time)
	stand.position.x=.042*_weight
	stand.scale=Vector3.ONE*(.965+.055*_weight)
	body.pose(Vector3.BACK,&"Idle",delta)
	if is_instance_valid(kit._pose):
		kit._pose.phase=_wave
		kit._pose.joy=_weight*smoothstep(.03,.287,_wave)*(1.-smoothstep(.82,1.24,_wave))
		kit._pose.grin=.55*_weight
