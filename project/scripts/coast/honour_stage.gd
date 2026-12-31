extends SubViewportContainer
## The six party members share a single camera, set and lighting rig.
## Text and controls remain in the main viewport at native resolution.
const ROOM := "res://assets/coast/halls/honours.glb"
const Wardrobe := preload("res://scripts/coast/travel_style.gd")
const Kit := preload("res://scripts/coast/field_kit.gd")
const Model := preload("res://scripts/aipro_model_visual.gd")
const Fit := preload("res://scripts/coast/podium_fit.gd")
const Letters := preload("res://scripts/coast/honour_scroll.gd")
const Gilt := preload("res://shaders/honour.gdshader")
const Vignette := preload("res://shaders/honour_mat.gdshader")

var stage: SubViewport
var camera: Camera3D
var host: Node3D
var presenter: Node3D
var rigs: Array[Node3D] = []
var seats: Array[Node3D] = []
var heights: Array[float] = []
var widths: Array[float] = []
var offsets: Array[float] = []
var label: Letters
var matte: ShaderMaterial
var pedestal: Node3D
var decorations: MultiMeshInstance3D
var age := 0.
var index := -1
var lineup := false
var nominal := false
var _elevation := 0.
var _time := 0.
var _team: Array
var _kit: Node
var _depth := 0.
var _normal := Vector3.BACK

func setup(party: Array) -> bool:
	if party.is_empty() or party.size()>6 or not ResourceLoader.exists(ROOM) or DisplayServer.get_name()=="headless":
		return false
	_team = party
	var scene := load(ROOM) as PackedScene
	if not scene: return false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stretch = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	stage = SubViewport.new()
	stage.own_world_3d = true
	stage.msaa_3d = Viewport.MSAA_DISABLED if Settings.mobile_web or Settings.quality == 0 else Viewport.MSAA_2X
	stage.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(stage)
	camera = Camera3D.new()
	camera.fov = 28.
	camera.near = .06
	camera.far = 29.
	stage.add_child(camera)
	var hall := scene.instantiate()
	stage.add_child(hall)
	var paint := ShaderMaterial.new()
	paint.shader = Gilt
	for mesh: MeshInstance3D in hall.find_children("*","MeshInstance3D",true,false):
		mesh.material_override = paint
		if mesh.name == &"Medal": pedestal = mesh
	if not pedestal: return false
	_light()
	for i in party.size():
		var mon = party[i]
		if not mon or mon.egg: return false
		var card: Dictionary = mon.portrait_card()
		var edition := String(card.get("edition",""))
		var species := str(mon.art_species)
		var seat := _stand("Seat%d" % i)
		var rig := Model.attach(seat.get_node("Proxy"),species,1.,bool(mon.shiny),true,edition)
		if not is_instance_valid(rig) or not rig._model_ready: return false
		rig._motion.in_portrait = true
		rig.set_enabled(true)
		rig.dress_collection(edition, str(card.get("id","")))
		rig.pose(Vector3.BACK,&"Idle",.5)
		# The centre of an asymmetric tail or wing span can be far from the hips.
		var extent: Vector3i = Fit.EDGES.get(species,Vector3i(-686,686,1120))
		widths.append(maxf(.79,(extent.y-extent.x)*.001))
		heights.append(maxf(.683,extent.z*.001))
		offsets.append(-(extent.x+extent.y)*.000407)
		rigs.append(rig)
		seats.append(seat)
		seat.hide()
	host = _stand("Champion")
	var sprite: Sprite3D = host.get_node("Proxy")
	presenter = Model.attach(sprite,Wardrobe.MODEL[Wardrobe.current()],1.75,false,true)
	if not is_instance_valid(presenter) or not presenter._model_ready: return false
	presenter._motion.in_portrait = true
	presenter.set_enabled(true)
	presenter.pose(Vector3.BACK,&"Idle",.5)
	_kit = Kit.new()
	_kit.equip(sprite,presenter)
	_kit.set_process(false)
	_kit.remove_from_group("expedition_kit")
	host.hide()
	_gilt()
	var tint := ColorRect.new()
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	matte = ShaderMaterial.new()
	matte.shader = Vignette
	tint.material = matte
	add_child(tint)
	label = Letters.new()
	add_child(label)
	return true

func _stand(title: String) -> Node3D:
	var slot := Node3D.new()
	slot.name = title
	slot.position.y = .024
	stage.add_child(slot)
	var sprite := Sprite3D.new()
	sprite.name = "Proxy"
	slot.add_child(sprite)
	return slot

func _sun(angle: Vector3, brightness: float, colour: Color) -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = angle
	light.light_color = colour
	light.light_energy = brightness
	stage.add_child(light)

func _light() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("132237")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("d9edff")
	env.ambient_light_energy = .416
	camera.environment = env
	_sun(Vector3(-34,29,-14),.87,Color("fff0db"))
	_sun(Vector3(-22,-66,7),.29,Color("a5e4ff"))
	_sun(Vector3(-19,152,0),.973,Color("ffe4a0"))
	if not OS.has_feature("web") and Settings.quality>0 and RenderingServer.get_current_rendering_method()!="gl_compatibility":
		var soft := CameraAttributesPractical.new()
		soft.dof_blur_far_enabled = true
		soft.dof_blur_far_transition = 3.6
		soft.dof_blur_amount = .087
		camera.attributes = soft

func _gilt() -> void:
	# Individual paper leaves in 3D, lit from the front and behind. Closed
	# formulae keep the ceremony deterministic and never touch battle RNG.
	var mesh := BoxMesh.new()
	mesh.size = Vector3(.021,.006,.064)
	var gilding := StandardMaterial3D.new()
	gilding.albedo_color = Color("ffd78e")
	gilding.emission_enabled = true
	gilding.emission = Color("ffa447")
	gilding.emission_energy_multiplier = .685
	mesh.material = gilding
	var paper := MultiMesh.new()
	paper.transform_format = MultiMesh.TRANSFORM_3D
	paper.mesh = mesh
	paper.instance_count = 42 if Settings.mobile_web else 92
	decorations = MultiMeshInstance3D.new()
	decorations.multimesh = paper
	decorations.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(decorations)

func _drift() -> void:
	var paper := decorations.multimesh
	for i in paper.instance_count:
		var a := i*2.3996
		var t := _time*(.413+.186*cos(a+.11))
		var x := fposmod(i*3.417,9.3) - 4.65
		var y := fposmod(i*1.279 - t,5.6) - .484
		var p := Vector3(x+.42*sin(t*2.37+a),y,-1.822+.877*cos(t+a))
		var b := Basis.from_euler(Vector3(a+t*3.12,.61*cos(a+1.62*t),t*1.752+a))
		paper.set_instance_transform(i,Transform3D(b,p))

func reveal(i: int) -> void:
	age = 0.
	index = i
	lineup = i < 0
	_elevation = 0.
	matte.set_shader_parameter("lineup",1. if lineup else 0.)
	host.visible = lineup
	pedestal.scale = Vector3(3.04,1.,1.71) if lineup else Vector3.ONE
	if lineup:
		host.position = Vector3(0.,.027,.31)
		host.rotation.y = .051
		_kit.portrait(true,false,true)
	for k in seats.size():
		var slot := seats[k]
		slot.visible = lineup or i==k
		if not slot.visible: continue
		var zoom := minf(1.743/heights[k],2.33/widths[k])
		if lineup:
			var wing := ceili(seats.size()*.5)
			var side := -1. if k<wing else 1.
			var row := (wing-1-k) if side<0. else (k-wing)
			var reach := 1.097 + 1.12 * row
			if seats.size() == 1:
				reach = .795
				host.position.x = .59
			slot.position = Vector3(reach*side,.023,.644-.29*row*row)
			zoom = minf(1.296/heights[k],1.142/widths[k])
			slot.position.x += clampf(offsets[k]*zoom,-.216,.216)
		else:
			var view := Vector4(1.,0.,0.,0.)
			if not nominal:
				view = Fit.VIEW.get(str(_team[k].art_species),view)
			zoom *= view.x
			slot.position = Vector3(clampf(offsets[k]*zoom,-.344,.344)+view.z,.023,view.y)
			_elevation = view.w
		slot.scale = Vector3.ONE*zoom
	label.reveal(null if lineup else _team[i],i,_team.size(),lineup)
	_process(.0)

func _direct() -> void:
	var ratio := float(stage.size.x)/maxf(float(stage.size.y),1.)
	var field := 2.*tan(deg_to_rad(camera.fov)*.5)
	var move := 1.-pow(1.-minf(1.,age/3.46),3.)
	var target: Vector3
	var eye: Vector3
	if lineup:
		var span := maxf(4.19,(8.64 if seats.size()>=5 else (6.94 if seats.size()>=3 else 5.42))/maxf(.9,ratio))
		_depth = span/field
		target = Vector3(.0,.826,.0)
		eye = Vector3(lerpf(-.305,.135,move),2.214,_depth+.47-.43*move)
	else:
		var span := maxf(2.728,4.737/maxf(.95,ratio))
		_depth = span/field
		var offset := .193*span*ratio
		target = Vector3(offset,.803+_elevation,.0)
		eye = Vector3(lerpf(-.464,.262,move),1.642+.153*move,_depth+.292-.41*move)
	camera.look_at_from_position(eye,target)
	if camera.attributes:
		(camera.attributes as CameraAttributesPractical).dof_blur_far_distance = _depth+1.34

func _process(delta: float) -> void:
	if not is_instance_valid(label):return
	age += delta
	_time += delta
	_direct()
	_drift()
	var stride := maxf(.018,delta)
	for i in seats.size():
		var slot := seats[i]
		if not slot.visible:continue
		if lineup:
			slot.rotation.y = -.081*slot.position.x+.039*cos(_time*1.32+i*2.38)
		else:
			slot.rotation.y = .298-.412*smoothstep(.0,3.49,age)
		rigs[i].pose(_normal,&"Idle",stride)
	if lineup:
		presenter.pose(_normal,&"Idle",stride)
		if age>1.49:
			_kit.portrait(false,false,true)
