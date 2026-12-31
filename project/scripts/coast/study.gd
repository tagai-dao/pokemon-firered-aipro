extends Node3D
## An architectural fit-out. The authored room remains responsible for the
## original collision shapes, story gates, seats, item checks and warp points.
const AIPRO := preload("res://scripts/aipro_model_visual.gd")
const Placard := preload("res://scripts/world/sign_post.gd")
const Props := preload("res://scripts/world/props.gd")
const SURFACE := preload("res://shaders/coast_study.gdshader")
const ASSETS := "res://assets/coast/"
const LEVEL := 3.24
const KITS := {"Lab":"gallery","Bedroom":"loft","RivalHouse":"herbarium","PlayerHouse":"lodging"}
var _materials: Array[ShaderMaterial] = []
var _landscape: StandardMaterial3D
var _player: Node3D
var _fish: Array[Node3D] = []
var _goldfish: Array[Node3D] = []
var _clock := 0.
var _lab := false
var _hour := -1
var _ceiling: Node3D
var _skylight: ShaderMaterial

func _kit() -> String:
	return String(KITS.get(String(name),""))

func configure_light() -> void:
	# Use one directional key and baked-in diffuse pools under the pendants.
	# Omit the old spot and shadow projectors before adding this room to the
	# scenario, leaving every other streamed interior's light rig alone.
	var kit := _kit()
	if kit == "" or not ResourceLoader.exists(ASSETS+kit+".glb"):
		return
	for n in get_children():
		if n is OmniLight3D or n.name==&"WindowLight":
			n.free()

func _ready() -> void:
	var kit := _kit()
	var file := ASSETS + kit + ".glb"
	if kit == "" or not ResourceLoader.exists(file):
		set_process(false)
		return
	var fit := (load(file) as PackedScene).instantiate() as Node3D
	if not fit:
		set_process(false)
		return
	_lab = kit == "gallery"
	_sync_camera(true)
	set_meta("env","res://resources/look/coast_room.tres")
	set_meta("sun_scale",1.08)
	# Visibility does not disable an existing StaticBody or Area.
	$Room.hide()
	$Props.hide()
	if has_node("WindowLight"):
		$WindowLight.hide()
	add_child(fit)
	for mesh: MeshInstance3D in Props.meshes(fit):
		var kind := String(mesh.name)
		if kind.begins_with("Antiquarium"):
			_glaze(mesh)
			continue
		var paint := ShaderMaterial.new()
		paint.shader = SURFACE
		if kind.begins_with("Boards"):
			paint.set_shader_parameter("floorboards",true)
			paint.set_shader_parameter("limestone",_lab)
		if kind.begins_with("Illustrations") or kind.begins_with("Engravings"):
			paint.set_shader_parameter("folio",true)
			paint.set_shader_parameter("pages",load(ASSETS+"folio.png"))
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if kind.begins_with("Pendants"):
			paint.set_shader_parameter("incandescent",true)
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if kind.begins_with("Rafters"):
			paint.set_shader_parameter("roof",true)
			_ceiling = mesh
		mesh.material_override = paint
		mesh.lod_bias = 2.2
		_materials.append(paint)
	_view()
	_fitout(kit,fit)
	_process(.0)

func _sync_camera(inside:bool) -> void:
	if inside != is_in_group("coast_room"):
		if inside:
			add_to_group("coast_room")
		else:
			remove_from_group("coast_room")

func _fitout(kit:String, _fit:Node3D) -> void:
	if _lab:
		add_to_group("coast_gallery")
		for i in 2:
			var west := get_node("Props/ShelfW"+str(i+1)) as Node3D
			west.rotation.y = PI*.5
			west.position = Vector3(-6.269,0,3.931+i)
		_install_deck()
		_exhibits()
	elif kit == "loft":
		_plaque("山水手札","Field notebook",Vector3(-.12,.02,-3.24),
				"把沿岸的花草和伙伴的脚印都画下来。走得太远时，挥挥手，它就知道你在等它。",
				"Sketch the wildflowers and tracks along the coast. Give your companion a wave and wait for a reply.")
	elif kit == "herbarium":
		_plaque("海岸图志","Coast survey",Vector3(.47,.01,-3.21),
				"从南边的真新镇沿小路向北走，越过草坡就能看到常青市的钟楼。",
				"Follow the trail north from Pallet Town. The academy clock marks the far side of the ridge.")
	else:
		_plaque("早茶","Morning tea",Vector3(-4.65,.01,-2.34),
				"壶里还有温热的橘皮茶。锅旁留了一张小纸条。\n「走远了，记得回家看看。」",
				"There is warm orange tea in the pot. A note beside it reads, “Come home and visit when you can.”")

func _word(pair:Array) -> String:
	return pair[0 if TranslationServer.get_locale().begins_with("zh") else 1]

func _letter(title:String, at:Vector3, size:float) -> Label3D:
	var label:=Label3D.new()
	label.text=title
	label.position=at
	label.font_size=86
	label.pixel_size=size/86.
	label.outline_size=0
	label.modulate=Color("ffedae")
	label.double_sided=false
	label.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	label.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(label)
	return label

func _item(key:String, at:Vector3, k:float=1., pivot:Node3D=null) -> Node3D:
	var asset:=load(ASSETS+key+".glb") as PackedScene
	var thing:=asset.instantiate() as Node3D
	thing.position=at
	thing.scale=Vector3.ONE*k
	(pivot if pivot else self).add_child(thing)
	var paint:=ShaderMaterial.new()
	paint.shader=SURFACE
	_materials.append(paint)
	for part:MeshInstance3D in Props.meshes(thing):
		if String(part.name).begins_with("Illustrations"):
			var ink:=paint.duplicate() as ShaderMaterial
			ink.set_shader_parameter("folio",true)
			ink.set_shader_parameter("pages",load(ASSETS+"folio.png"))
			_materials.append(ink)
			part.material_override=ink
		else:
			part.material_override=paint
		part.lod_bias=2.25
	return thing

func _glaze(mesh: MeshInstance3D) -> void:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(.29,.88,.94,.21)
	m.emission_enabled = true
	m.emission = Color(.074,.313,.402)
	m.rim_enabled = true
	m.rim = .52
	m.roughness = .136
	mesh.material_override = m
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _view() -> void:
	_landscape = StandardMaterial3D.new()
	_landscape.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# Each quad faces the room. The rival walks to the south door and the
	# tracking camera briefly passes behind the south backdrop. Never let
	# that reverse face fill the camera on the handoff to exploration.
	_landscape.cull_mode = BaseMaterial3D.CULL_BACK
	_landscape.albedo_texture = load(ASSETS+"valley.png")
	_landscape.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	# A cyclorama sits behind the real window frames and exterior plantings.
	for i in 4:
		var q := QuadMesh.new()
		q.size = Vector2(31.,16.8)
		var scene := MeshInstance3D.new()
		scene.mesh = q
		scene.material_override = _landscape
		scene.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		scene.rotation.y = i*PI*.5
		scene.position = Vector3(0.,2.56,-14.661).rotated(Vector3.UP,i*PI*.5)
		if i == 3 or i == 1:
			scene.position.x *= .927
		add_child(scene)
	var woodland := preload("res://scripts/coast/grove.gd")
	var height := -2.71 if name == &"Bedroom" else -.37
	for i in 11:
		var tree := MeshInstance3D.new()
		tree.mesh = woodland.mesh_for(i % 5 == 1,0)
		var turn := (i-5)*PI*.123 + .087
		tree.position = Vector3(sin(turn)*10.828, height, -cos(turn)*10.9)
		tree.scale = Vector3.ONE*(4.25+sin(46.3*turn)*1.31)
		tree.rotation.y = i*1.787
		tree.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(tree)
	var lawn := MeshInstance3D.new()
	var grass := PlaneMesh.new()
	grass.size = Vector2(31.,31.)
	lawn.mesh = grass
	lawn.position.y = height
	var green := StandardMaterial3D.new()
	green.albedo_color = Color("83b742")
	lawn.material_override = green
	lawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lawn)
	# A full sphere keeps the upper landing inside the dome. The cap of a
	# half-sphere would create an opaque horizontal plane across the gallery.
	if _lab:
		var skydome := SphereMesh.new()
		skydome.radius = 18.
		skydome.height = 36.
		skydome.is_hemisphere = false
		var sky := MeshInstance3D.new()
		sky.mesh = skydome
		sky.position.y = 2.49
		sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_skylight = ShaderMaterial.new()
		_skylight.shader = preload("res://shaders/coast_sky.gdshader")
		_skylight.set_shader_parameter("banks",load(ASSETS+"cloudbook.png"))
		sky.material_override = _skylight
		add_child(sky)

func _sunlight() -> void:
	var hour := Clock.hour()
	if hour == _hour:
		return
	_hour = hour
	var day := smoothstep(5.,8.,hour) * (1. - smoothstep(16.,20.,hour))
	var amber := 4.*day*(1.-day)
	if _skylight:
		_skylight.set_shader_parameter("night",1.-day)
		_skylight.set_shader_parameter("dusk",amber)
	_landscape.albedo_color = Color(.215,.317,.545).lerp(Color(1.,1.,1.),day).lerp(Color(.96,.616,.387),amber*.73)
	for paint in _materials:
		paint.set_shader_parameter("warmth",lerpf(1.13,.464,day))
		paint.set_shader_parameter("hall",_lab)
	var key := get_parent().get_node_or_null("Sun") as DirectionalLight3D
	if key != null:
		key.set("override_angles",true)
		key.set("elevation_override",32. if _lab else 26.)
		key.set("azimuth_override",64.8 if _lab else 52.3)
		key.set("base_energy",lerpf(.251,1.642,day))
		key.light_color = Color("#789bdd").lerp(Color("#ffedce"),day).lerp(Color("#ffbe72"),amber*.79)
		key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		key.directional_shadow_max_distance = 24.

func _solid(at: Vector3, size: Vector3, slope := 0., floor_layer := false) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	body.rotation.x = slope
	body.collision_layer = 5 if floor_layer else 1
	add_child(body)

# The west flight and its banister project into the old trainer spawn.
# Keep the 10 × 5.6 arena and its original marker for Oak's lesson. Bias
# the duel east and stagger the humans so both stand on the main floor.
func stage_rival_duel(options: Dictionary) -> void:
	if not _lab or not is_in_group("coast_gallery"): return
	var centre: Vector3 = options.center + Vector3(.98,0.,0.)
	options.center = centre
	options.human_spots = [centre+Vector3(-4.756,0.,.954), centre+Vector3(4.756,0.,-.954)]

func _install_deck() -> void:
	_solid(Vector3(0.,LEVEL-.094,-4.911), Vector3(13.28,.188,4.23), 0.,true)
	var climb := atan2(LEVEL,5.34)
	var center := Vector3(-5.45,LEVEL*.5,-.13)
	_solid(center - Vector3.UP.rotated(Vector3.RIGHT,climb)*.084,Vector3(1.79,.168,Vector2(5.34,LEVEL).length()+.035),climb,true)
	for side in [-1.,1.]:
		_solid(center+Vector3(side*.862,.35,0),Vector3(.083,1.29,6.18),climb)
		_solid(Vector3(side*6.534,4.23,-4.84),Vector3(.194,2.04,4.36))
	_solid(Vector3(.982,3.746,-2.819),Vector3(11.145,1.04,.12))
	_solid(Vector3(0,4.23,-6.95),Vector3(13.28,2.04,.185))
	_solid(Vector3(-2.067,4.06,-5.88),Vector3(3.32,1.64,1.18))
	_solid(Vector3(2.377,3.704,-5.878),Vector3(2.608,.922,1.075))
	_solid(Vector3(5.17,4.352,-6.558),Vector3(2.426,2.236,.631))
	for x in [-3.553,-.958,5.967]:
		_solid(Vector3(x,1.369,-2.959),Vector3(.269,2.783,.269))

func _plaque(zh: String, en: String, at: Vector3, notes: String, text_en: String) -> void:
	var card := Placard.new()
	var cn := TranslationServer.get_locale().begins_with("zh")
	card.title = zh if cn else en
	card.model = ""
	card.position = at
	card.verb = "Check"
	card.lines = PackedStringArray([notes if cn else text_en])
	add_child(card)

func _exhibits() -> void:
	_plaque("潮汐观察缸","Tide aquarium", Vector3(-2.04,3.25,-5.39),
			"观察日志　午后\n水流转向时，它们会先收起胸鳍，再甩动尾巴，悄悄换到同伴的另一侧。",
			"Afternoon log\nWhen the current turns, the pair tuck in their fins and flick their tails to trade places.")
	_plaque("岛屿沙盘","Relief of the islands",Vector3(2.39,3.25,-5.395),
			"三座小岛之间，靠近沙滩的水最浅。沿着风向穿过山口，能看见海面的光带。",
			"The shallows between the three islands glow in the sun. Follow the wind through the pass to find them.")
	_plaque("标本手绘稿","Illustrated field notes",Vector3(-5.073,3.25,-6.64),
			"同一条小径，清晨有露水，傍晚有萤火。换个时间再来看看吧。",
			"At dawn this trail glitters with dew. At dusk it glimmers with fireflies.")
	for i in 2:
		var swimmer := Sprite3D.new()
		swimmer.position = Vector3(-2.067,4.449,-5.88)
		add_child(swimmer)
		var rig := AIPRO.attach(swimmer,"Magikarp" if i==0 else "Goldeen",.486 if i==0 else .372,false,true)
		if not rig:
			swimmer.queue_free()
			continue
		if is_instance_valid(rig.get("_contact_shadow")):
			rig.get("_contact_shadow").hide()
		_fish.append(swimmer)
		_goldfish.append(rig)

func _process(delta: float) -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if not _player:
			return
	var pt := _player.global_position
	if absf(global_position.x - pt.x)>18.:
		return
	_sunlight()
	for m in _materials:
		m.set_shader_parameter("guide",pt+Vector3.UP*1.03)
	_clock += delta
	for i in _fish.size():
		var t := _clock*.765 + PI*float(i)
		_fish[i].position = Vector3(-2.069 + sin(t)*.96,4.456+.09*cos(1.86*t)+float(i)*.236,-5.88+.294*cos(t))
		_goldfish[i].pose(Vector3(cos(t),0,-.305*sin(t)).normalized(), &"Swim", delta)
