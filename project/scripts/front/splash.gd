extends ColorRect



const FireRedLogo := preload("res://scripts/front/firered_logo.gd")

var _tw: Tween
var _box: VBoxContainer
var _label: Label
var _sub: Label


func _init() -> void :
	color = Color.BLACK
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.theme()
	_box = VBoxContainer.new()
	_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_box)
	var emblem := FireRedLogo.new()
	emblem.custom_minimum_size = Vector2(245, 245)
	emblem.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_box.add_child(emblem)
	_label = Label.new()
	_label.theme_type_variation = "TitleLabel"
	_label.text = "Daigan Games"
	_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(_label)
	_sub = Label.new()
	_sub.theme_type_variation = "HeaderLabel"
	_sub.text = "原作" if TranslationServer.get_locale() == "zh_CN" else "presents"
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.add_theme_color_override("font_color", UiKit.DIM)
	_box.add_child(_sub)
	_box.modulate.a = 0.0


func play() -> void :
	_tw = create_tween()
	_tw.tween_property(_box, "modulate:a", 1.0, 0.5)
	_tw.tween_interval(1.0)
	_tw.tween_property(_box, "modulate:a", 0.0, 0.4)
	_tw.tween_property(self, "modulate:a", 0.0, 0.3)
	await _tw.finished


func skip() -> void :
	if _tw and _tw.is_running():
		_tw.custom_step(99.0)
