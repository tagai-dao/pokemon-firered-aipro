extends SubViewportContainer

const Emblem := preload("res://assets/branding/firered_emblem.glb")
const Wordmark := preload("res://assets/branding/firered_wordmark.glb")

var _stage: SubViewport
var _camera: Camera3D
var _model: Node3D
var _wordmark: bool
var _time := 0.0


func _init(wordmark := false) -> void:
	_wordmark = wordmark
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	stretch = true

	_stage = SubViewport.new()
	var stage := _stage
	stage.own_world_3d = true
	stage.transparent_bg = true
	stage.msaa_3d = Viewport.MSAA_4X
	stage.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(stage)

	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("#e8eaff")
	environment.environment.ambient_light_energy = 0.48
	stage.add_child(environment)
	_light(stage, Vector3(-32, -27, 0), Color("#fff1da"), 1.25)
	_light(stage, Vector3(15, 48, 0), Color("#e3ebff"), 0.78)

	_model = (Wordmark if _wordmark else Emblem).instantiate()
	stage.add_child(_model)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.position = Vector3(0, 0.24, 8)
	stage.add_child(_camera)
	_camera.look_at_from_position(_camera.position, Vector3(0, 0.12, 0))
	stage.size_changed.connect(_frame)
	resized.connect(_frame)


func _light(stage: SubViewport, angles: Vector3, hue: Color, energy: float) -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = angles
	light.light_color = hue
	light.light_energy = energy
	stage.add_child(light)


func _ready() -> void:
	_frame()


func _frame() -> void:
	if size.y <= 0.0 or size.x <= 0.0:
		return
	var aspect := size.x / size.y
	_camera.size = maxf(2.32, 6.30 / aspect) if _wordmark else maxf(3.30, 2.43 / aspect)
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_model.rotation.y = sin(_time * 1.25) * (0.09 if _wordmark else 0.23)
	_model.rotation.x = cos(_time * 1.05) * (0.035 if _wordmark else 0.085)
