extends "res://scripts/ui/pokemon_model_preview.gd"
## Present one party member without the title screen's cliff or shadow.
## Never change a shared field material while previewing the party.
const Lens := preload("res://scripts/coast/lens_table.gd")
var manual_lens := false

func _init() -> void:
	full_body = true
	studio_portrait = true
	pose_facing = Vector3(-.19,0.,1.)


func _fit_camera() -> void:
	if not is_instance_valid(_model) or _stage == null:
		return
	var camera := _stage.get_node("PreviewCamera") as Camera3D
	if _edition.is_empty() and Lens.FRAMES.has(_species):
		_turntable(camera)
		camera.near = .34
		camera.far = 10.
		return
	var diameter := 1.27
	if _species in ["Dragonite","Charizard","Gyarados","Scyther","Lapras","Aerodactyl","Pidgeot"] or _edition != "":
		diameter = 1.61
	camera.size = diameter
	var focus := Vector3(0.,diameter*.391,0.)
	camera.look_at_from_position(focus+Vector3(0.,.49,4.),focus)
	camera.near = .4
	camera.far = 9.


func _turntable(camera: Camera3D) -> void:
	var frames: Array = Lens.FRAMES[_species]
	var heading := fposmod(_model.rotation.y,TAU)*16./TAU
	var i := floori(heading)
	var a := (i%16)*3
	var b := ((i+1)%16)*3
	var first := Vector3(frames[a],frames[a+1],frames[a+2])
	var second := Vector3(frames[b],frames[b+1],frames[b+2])
	var shot := first.lerp(second,heading-float(i))*.001
	# Read the actual eased model heading so the lens stays in sync when
	# the player flicks the touchscreen and lets it coast to a halt.
	camera.size = shot.z
	var focus := Vector3(shot.x,shot.y,0.)
	camera.look_at_from_position(focus+Vector3(0.,.49,4.),focus)

func _process(delta:float)->void:
	super._process(delta)
	if not manual_lens and _edition.is_empty() and portrait_ready() and Lens.FRAMES.has(_species):
		_turntable(_stage.get_node("PreviewCamera") as Camera3D)

func _style_loaded_model() -> void:
	super._style_loaded_model()
	if is_instance_valid(_model):
		var contact := _model.get_node_or_null("ContactShadow") as Node3D
		if contact:
			contact.hide()
	if _key_light:
		_key_light.rotation_degrees = Vector3(-39.,-33.,0.)
		_key_light.light_energy = 1.13
	if _world_env:
		_world_env.environment.ambient_light_energy = .26
		_world_env.environment.adjustment_enabled = true
		_world_env.environment.adjustment_saturation = 1.15
		_world_env.environment.adjustment_contrast = 1.039
	if _rim_light:
		_rim_light.light_color = Color("97fff1")
		_rim_light.light_energy = .96
