extends Control

const Dex: = preload("res://scripts/dex.gd")
const ModelPreview: = preload("res://scripts/ui/pokemon_model_preview.gd")
const PokemonSprites := preload("res://scripts/pokemon_sprites.gd")

var preview: Control
var _fallback := TextureRect.new()
var _studio := ShaderMaterial.new()
var accent: = Color("dc2626"):
	set(v):
		accent = v
		_studio.set_shader_parameter("accent", accent)
var _t: = 0.0
var _dragging: = false
var _finger := -1
var _hold_angle := 0.0

func _init(minimum := Vector2(320, 292)) -> void:
	custom_minimum_size = minimum
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	clip_contents = true
	visibility_changed.connect(_release_pointer)
	var backdrop := ColorRect.new()
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_studio.shader = preload("res://shaders/portrait_studio.gdshader")
	backdrop.material = _studio
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(func(): _studio.set_shader_parameter("extent", size))
	_fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fallback.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fallback.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(_fallback)
	_fallback.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fallback.set_anchor(SIDE_TOP, 0.10)
	_fallback.set_anchor(SIDE_BOTTOM, 0.90)
	preview = ModelPreview.new()
	preview.studio_portrait = true
	preview.showcase = true
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(preview)

func _release_pointer() -> void:
	_finger = -1
	_dragging = false
	_hold_angle = 0.0

func show_mon(mon: RefCounted) -> void:
	if mon == null:
		_release_pointer()
		_fallback.texture = null
		preview.show_model("")
		_fallback.visible = _fallback.texture != null and not preview.portrait_ready()
		return
	var edition := ""
	var token := ""
	if mon.collection is Dictionary:
		edition = str(mon.collection.get("edition", ""))
		token = str(mon.collection.get("id", ""))
	if preview._species != String(mon.art_species) or preview._token != token:
		_release_pointer()
	var ok: bool = preview.show_model(String(mon.art_species), bool(mon.shiny), edition, token)
	preview.visible = ok
	_fallback.texture = null if preview.portrait_ready() else PokemonSprites.front(String(mon.art_species), bool(mon.shiny))
	var types: Array = mon.types if not mon.egg else ["normal"]
	accent = Dex.type_color(String(types[0])) if not types.is_empty() else UiKit.accent()

func _gui_input(event: InputEvent) -> void:
	if not is_instance_valid(preview) or not preview.visible:
		return
	if event is InputEventScreenTouch:
		if event.pressed and _finger == -1 and not _dragging:
			_finger = event.index
		elif not event.pressed and event.index == _finger:
			_finger = -1
		accept_event()
		return
	if event is InputEventMouse and (_finger != -1 or event.device == InputEvent.DEVICE_ID_EMULATION):
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		return
	if (event is InputEventScreenDrag and event.index == _finger) or (event is InputEventMouseMotion and _dragging):
		preview._turn += event.relative.x * 0.015
		_hold_angle = 2.5
		accept_event()

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	if not _dragging and _finger == -1 and is_instance_valid(preview) and preview.visible:
		var motion := maxf(0.0, delta - _hold_angle)
		_hold_angle = maxf(0.0, _hold_angle - delta)
		if motion > 0.0:
			# Keep both eyes visible during the idle arc.
			var idle := sin(_t * 0.72) * 0.085 - 0.065
			if preview._species == "Squirtle":
				idle = -0.056 + sin(_t * 0.72) * 0.026
			preview._turn = lerp_angle(preview._turn, idle, 1.0 - exp(-motion * 3.0))
	_fallback.visible = _fallback.texture != null and not preview.portrait_ready()
