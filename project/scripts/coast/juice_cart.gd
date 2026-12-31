extends "res://scripts/world/sign_post.gd"
## The same physical counter is used from the path and in the close-up.
const STALL:="res://assets/coast/citrus_bar.glb"
const PIVOT:=Vector3(-.11,1.606,-.018)
const CUP:=Vector3(-.11,1.072,.089)
const PULP:=[Color("ff890d"),Color("88bd29"),Color("f44961")]
const FOAM:=[Color("ffda6b"),Color("eaf983"),Color("ffccb6")]
const PRESS_FRUIT:=Vector3(-.11,1.454,.089)
const TOP:=CUP+Vector3.UP*.145
const TILE:=Vector3(.169,.003,.291)
var art:Node3D
var press:MeshInstance3D
var spindle:MeshInstance3D
var tumbler:MeshInstance3D
var garnish:MeshInstance3D
var liquid:MeshInstance3D
var stream:MeshInstance3D
var labels:Array[Label3D]=[]
var juice:ShaderMaterial
var _tap:ShaderMaterial
var _half:MeshInstance3D
var _rind:StandardMaterial3D
var _foam:MeshInstance3D
var _ice:MeshInstance3D
var _foam_glaze:StandardMaterial3D
var _leaves:Array[MeshInstance3D]=[]
var _emblems:Array[MeshInstance3D]=[]
var _splash:MultiMeshInstance3D
var _drops:StandardMaterial3D
var _water_clock:=.0
var cloth:ShaderMaterial
var scene:Control
var _clock:=0.
var _flavour:=-1
var _zh:bool


func _ready()->void:
	name="Yuzu"
	_zh=TranslationServer.get_locale().begins_with("zh")
	title="风橘小站" if _zh else "Yuzu Cart"
	model=""
	verb="榨汁" if _zh else "Press"
	super._ready()
	add_to_group("coast_cart")
	art=(load(STALL) as PackedScene).instantiate()
	add_child(art)
	press=art.get_node("Handle")
	spindle=art.get_node("Ram")
	tumbler=art.get_node("Tumbler")
	garnish=art.get_node("Garnish")
	liquid=art.get_node("Juice")
	cloth=ShaderMaterial.new()
	cloth.shader=preload("res://shaders/coast_joinery.gdshader")
	Props.coat_joinery(art,cloth)
	_ice=art.get_node("Crystal")
	_half=art.get_node("Half")
	_foam=art.get_node("Froth")
	for i in 3:
		_leaves.append(art.get_node("Blossom"+str(i)))
		_emblems.append(art.get_node("Porcelain"+str(i)))
	var glass:=ShaderMaterial.new()
	glass.shader=preload("res://shaders/coast_cut_glass.gdshader")
	glass.render_priority=5
	tumbler.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tumbler.material_override=glass
	var frost:=glass.duplicate() as ShaderMaterial
	frost.set_shader_parameter("ice",true)
	frost.render_priority=2
	_ice.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ice.material_override=frost
	_rind=StandardMaterial3D.new()
	_rind.vertex_color_use_as_albedo=true
	_rind.roughness=.415
	_half.material_override=_rind
	_foam_glaze=StandardMaterial3D.new()
	_foam_glaze.vertex_color_use_as_albedo=true
	_foam_glaze.roughness=.364
	_foam.material_override=_foam_glaze
	juice=ShaderMaterial.new()
	juice.shader=preload("res://shaders/coast_cordial.gdshader")
	liquid.material_override=juice
	_tap=juice.duplicate()
	_tap.set_shader_parameter("is_jet",true)
	_drops=StandardMaterial3D.new()
	_drops.roughness=.151
	_drops.emission_enabled=true
	_drops.emission_energy_multiplier=.35
	_splash=MultiMeshInstance3D.new()
	var drop:=SphereMesh.new()
	drop.radius=1.
	drop.height=2.
	drop.rings=3
	drop.radial_segments=7
	_splash.multimesh=MultiMesh.new()
	_splash.multimesh.transform_format=MultiMesh.TRANSFORM_3D
	_splash.multimesh.mesh=drop
	_splash.multimesh.instance_count=17
	_splash.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_splash.material_override=_drops
	art.add_child(_splash)
	var jet:=CylinderMesh.new()
	jet.height=1.
	jet.top_radius=.0117
	jet.bottom_radius=.0079
	jet.radial_segments=9
	stream=MeshInstance3D.new()
	stream.mesh=jet
	stream.material_override=_tap
	art.add_child(stream)
	_sign("风 橘 小 站" if _zh else "Y U Z U",Vector3(0,1.956,.773),.137)
	_sign("鲜 果  ·  现 榨" if _zh else "FRESH JUICE",Vector3(-.071,.584,.468),.109)
	var wall:=StaticBody3D.new()
	wall.collision_layer=1
	var block:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=Vector3(2.246,2.,1.029)
	block.shape=shape
	block.position=Vector3(-.036,1.,0.)
	wall.add_child(block)
	add_child(wall)
	change(0)
	set_press(0.,0.,0.,0.,false)


func _sign(line:String,at:Vector3,h:float)->void:
	var label:=Label3D.new()
	label.text=line
	label.font=UiKit.header_font()
	label.font_size=56
	label.pixel_size=h/56.
	label.position=at
	label.double_sided=false
	label.modulate=Color("fff1bb")
	label.outline_size=0
	label.visibility_range_end=32.
	add_child(label)
	labels.append(label)


func focus_reach()->float:
	return 2.371


func prompt_anchor()->Vector3:
	return to_global(Vector3(0.,1.668,.28))


func interact(player:Node3D)->void:
	if is_instance_valid(scene) or not is_instance_valid(player) or not Game.get_hud():return
	scene=preload("res://scripts/coast/juice_press.gd").new()
	scene.cart=self
	Game.get_hud().add_child(scene)
	await scene.finished
	scene=null


func change(index:int)->void:
	_flavour=index
	for j in 3:
		_emblems[j].visible=(index==j)
		_leaves[j].hide()
	_rind.albedo_color=PULP[index]
	_foam_glaze.albedo_color=FOAM[index].lerp(Color.WHITE,.741)
	_drops.albedo_color=PULP[index].lerp(FOAM[index],.414)
	_drops.emission=PULP[index]
	for pour in [juice,_tap]:
		pour.set_shader_parameter("fruit",PULP[index])
		pour.set_shader_parameter("light_flesh",FOAM[index])


func set_press(amount:float,pour:float,fill:float,offer:float,done:bool)->void:
	var press_basis:=Basis(Vector3.RIGHT,.763*amount)
	press.transform=Transform3D(press_basis,PIVOT-press_basis*PIVOT)
	spindle.position.y=-.102*amount
	var squash:=smoothstep(.371,1.,amount)
	_half.scale=Vector3(1.+squash*.057,1.-squash*.938,1.+squash*.057)
	_half.position=PRESS_FRUIT-PRESS_FRUIT*_half.scale
	# The glass first slips under the nozzle and then lifts to clear the tray.
	var motion:=TILE*offer
	motion.y+=.023*sin(offer*PI)
	tumbler.position=motion
	_emblems[_flavour].position=motion
	var rise:=smoothstep(.402,.931,offer)
	garnish.visible=done and rise>.01
	var bouquet:=_leaves[_flavour]
	bouquet.visible=garnish.visible
	if garnish.visible:
		garnish.scale.y=maxf(.02,rise)
		garnish.position=motion+TOP-TOP*garnish.scale
		var size:=maxf(.03,rise+.117*sin(rise*PI*1.85)*sin(rise*PI))
		bouquet.scale=Vector3.ONE*size
		bouquet.position=motion+TOP-TOP*size
	var depth:=maxf(fill,.004)
	var radius:=.809+.191*depth
	liquid.scale=Vector3(radius,depth,radius)
	liquid.position=CUP-CUP*liquid.scale+motion
	liquid.visible=fill>.005
	juice.set_shader_parameter("pressure",pour)
	juice.set_shader_parameter("level",fill)
	juice.set_shader_parameter("travel",offer)
	# Floating ice always rests above the thick base and follows the meniscus.
	var lift:=maxf(.019,.145*fill)
	var top:=CUP+motion+Vector3.UP*lift
	_foam.visible=fill>.135
	_foam.scale=Vector3(radius,.36+.64*depth,radius)
	_foam.position=top-TOP*_foam.scale
	var roll:=.035*sin(offer*TAU)+pour*.098*sin(_water_clock*23.)
	var bearing:=Basis(Vector3.UP,fill*.673+.25*sin(offer*PI))*Basis(Vector3.FORWARD,roll)
	var rad:=.726+.274*depth
	var volume:=bearing.scaled_local(Vector3(rad,.898+.102*depth,rad))
	_ice.transform=Transform3D(volume,top-volume*TOP)
	stream.visible=pour>.02
	var length:=.202-.145*fill
	stream.scale=Vector3(maxf(pour,.03),length,maxf(pour,.03))
	stream.position=Vector3(-.11,1.274-length*.5,.089)
	_splash.visible=pour>.025
	if _splash.visible:_splash_at(CUP+Vector3.UP*(fill*.145),pour)


func _splash_at(surface:Vector3,pressure:float)->void:
	# 120 to 185 ms ballistic paths end inside the 77 mm rim.
	for i in _splash.multimesh.instance_count:
		var time:=.121+.063*absf(sin(i*2.7))
		var t:=fposmod(_water_clock/time+i*.61803,1.)
		var flight:=time*t
		var spot:=Vector3.RIGHT.rotated(Vector3.UP,i*2.39996)*(.008+.044*t)
		spot.y=.001+4.905*flight*(time-flight)
		var d:=pressure*(.0011+.0013*absf(sin(i*.931)))*sin(t*PI)
		var axes:=Basis.from_scale(Vector3(d,d*(.81+.67*absf(2.*t-1.)),d))
		_splash.multimesh.set_instance_transform(i,Transform3D(axes,surface+spot))


func _process(dt:float)->void:
	if is_instance_valid(scene):_water_clock+=dt
	_clock-=dt
	if _clock>0.:return
	_clock=.154
	var clock:=get_tree().get_first_node_in_group("time_of_day")
	if clock:cloth.set_shader_parameter("lamps",clock.night_mult().lamps)
	var eye:=get_viewport().get_camera_3d()
	var clip:=false
	if eye and not is_instance_valid(scene):
		var q:=to_local(eye.global_position)
		if q.y<2.718 and absf(q.x)<1.42 and absf(q.z)<.933:clip=true
	if art.visible==clip:
		art.visible=not clip
		for label in labels:label.visible=not clip
