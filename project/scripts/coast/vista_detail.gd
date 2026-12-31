extends Node
## A preloaded zone keeps its landmarks, terrain, sky and tree silhouettes.
## Defer the fine decoration until it can be read from the active camera.
const DISTRICTS := preload("res://scripts/coast/districts.gd")
var _bounds := Rect2()
var _cooldown := 0.
var _detail: Array[Node3D] = []
var _hidden: Array[Node3D] = []
var _reduced := false

static func install(zone: Node3D) -> void:
	var world := zone.get_node_or_null("World")
	if not world or Engine.is_editor_hint():return
	var district:String=world.data.get("id","")
	if not district in DISTRICTS.CAMERA and not district in preload("res://scripts/coast/littoral.gd").ROADS:
		return
	var bounds: Array = world.data.rect
	var control := new()
	control.name = "CoastDetail"
	control._bounds = Rect2(bounds[0],bounds[1],bounds[2],bounds[3])
	for path in ["World/_Generated/Lawn","World/_Generated/Props","World/_Generated/Paving","World/_Generated/Fences","NPCs"]:
		var layer := zone.get_node_or_null(path) as Node3D
		if layer:
			control._detail.append(layer)
	zone.add_child(control)
	control._process(0.)

func _process(delta: float) -> void:
	_cooldown -= delta
	if _cooldown > 0.:
		return
	_cooldown = .22
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var at := Vector2(camera.global_position.x,camera.global_position.z)
	var distance := at.distance_squared_to(at.clamp(_bounds.position, _bounds.end))
	if not _reduced and distance > 54.*54.:
		_reduced = true
		for layer in _detail:
			if is_instance_valid(layer) and layer.visible:
				_hidden.append(layer)
				layer.hide()
	elif _reduced and distance < 48.*48.:
		_reduced = false
		for layer in _hidden:
			if is_instance_valid(layer):
				layer.show()
		_hidden.clear()
