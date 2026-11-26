extends Control




const FireRedLogo := preload("res://scripts/front/firered_logo.gd")

const ModelPreview := preload("res://scripts/ui/pokemon_model_preview.gd")
const SKY: = [Color("2a1b3d"), Color("b8453a"), Color("f2a65a")]

var _logo: Control
var _emblem: Control
var _press: Label
var _mon: Control
var _shadow: Control
var _t: = 0.0
var _press_on: = false
const MON_SIZE := Vector2(440, 356)
const MON_RIGHT := 52.0


func _init() -> void :
	theme = UiKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var grad: = Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.62, 1.0])
	grad.colors = PackedColorArray(SKY)
	var gt: = GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	var sky: = TextureRect.new()
	sky.texture = gt
	sky.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sky.stretch_mode = TextureRect.STRETCH_SCALE
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(sky)
	var embers: = CPUParticles2D.new()
	embers.position = Vector2(640, 760)
	embers.amount = 60
	embers.lifetime = 7.0
	embers.preprocess = 7.0
	embers.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	embers.emission_rect_extents = Vector2(700, 10)
	embers.direction = Vector2(0.2, -1)
	embers.spread = 20.0
	embers.gravity = Vector2(0, -12)
	embers.initial_velocity_min = 30.0
	embers.initial_velocity_max = 70.0
	embers.scale_amount_min = 2.0
	embers.scale_amount_max = 5.0
	var ramp: = Gradient.new()
	ramp.colors = PackedColorArray([Color(1, 0.75, 0.35, 0.9), Color(1, 0.4, 0.2, 0.0)])
	embers.color_ramp = ramp
	add_child(embers)

	_shadow = Control.new()
	_shadow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shadow.draw.connect(_draw_shadow)
	add_child(_shadow)
	_mon = ModelPreview.new()
	_mon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_mon)
	_mon.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_mon.offset_left = -MON_RIGHT - MON_SIZE.x
	_mon.offset_right = -MON_RIGHT
	_mon.offset_top = 188.0
	_mon.offset_bottom = 188.0 + MON_SIZE.y
	_logo = FireRedLogo.new(true)
	_logo.position = Vector2(82, 76)
	_logo.size = Vector2(624, 252)
	_logo.modulate.a = 0.0
	add_child(_logo)
	var game_name := Label.new()
	game_name.text = ProjectSettings.get_setting("application/config/name")
	game_name.position = Vector2(0, 242)
	game_name.size = Vector2(624, 38)
	game_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	game_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	game_name.add_theme_font_size_override("font_size", 24)
	_logo.add_child(game_name)
	_emblem = FireRedLogo.new()
	add_child(_emblem)
	_emblem.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_emblem.offset_left = -206
	_emblem.offset_right = -30
	_emblem.offset_top = 22
	_emblem.offset_bottom = 198
	_emblem.hide()
	_press = Label.new()
	_press.theme_type_variation = "HeaderLabel"
	_press.add_theme_color_override("font_color", UiKit.PAPER)
	_press.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.4))
	_press.position = Vector2(120, 520)
	_press.visible = false
	add_child(_press)


func _ready() -> void :
	_mon.show_model("Charizard")
	_refresh_press()
	Controls.on_device_changed(_refresh_press)


func _exit_tree() -> void :
	Controls.off_device_changed(_refresh_press)




func _refresh_press(_device: String = "") -> void :
	_press.text = "TAP TO START" if Controls.device() == "touch"\
	else tr("PRESS %s") % Controls.key_label("pk_ok")



func play_intro() -> void :
	_logo.pivot_offset = _logo.size * 0.5
	_logo.scale = Vector2(1.3, 1.3)
	var tw: = create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_logo, "modulate:a", 1.0, 0.25)
	tw.tween_property(_logo, "scale", Vector2.ONE, 0.35)
	await tw.finished
	UiKit.sfx("menu_open")
	var base: = position
	for i in 6:
		position = base + Vector2(randf_range(-4, 4), randf_range(-4, 4))
		await get_tree().process_frame
	position = base
	show_press_start(true)


func show_instant() -> void :
	_logo.modulate.a = 1.0
	_logo.scale = Vector2.ONE
	show_press_start(false)


func show_menu_brand() -> void:
	_emblem.show()


func show_press_start(on: bool) -> void :
	if on:
		_emblem.hide()
	_press_on = on
	_press.visible = on


func _process(delta: float) -> void :
	_t += delta
	if is_instance_valid(_mon._model):
		_mon._model.pose(Vector3(-0.43 + sin(_t * 0.9) * 0.17, 0, 1), &"Idle", delta)
	if _press_on:
		_press.visible = fmod(_t, 1.0) < 0.65
	_shadow.queue_redraw()


func _draw_shadow() -> void :
	var c := Vector2(size.x - MON_RIGHT - MON_SIZE.x * 0.5, 518.0)
	var k: = 1.0 - sin(_t * 2.0) * 0.08
	_shadow.draw_set_transform(c, 0.0, Vector2(1.0, 0.22) * k)
	_shadow.draw_circle(Vector2.ZERO, 90.0, Color(0, 0, 0, 0.28))
