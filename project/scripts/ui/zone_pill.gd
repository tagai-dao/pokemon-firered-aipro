class_name ZonePill
extends PanelContainer







const UiKit: = preload("res://scripts/ui/kit/ui_kit.gd")
const PAD_X: = 18.0
const PAD_Y: = 6.0

var name_label: Label
var clock_label: Label

var safari_label: Label


func _init() -> void :
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	grow_horizontal = Control.GROW_DIRECTION_BEGIN

	var pad: = StyleBoxFlat.new()
	pad.bg_color = Color.TRANSPARENT
	pad.content_margin_left = PAD_X
	pad.content_margin_right = PAD_X
	pad.content_margin_top = PAD_Y
	pad.content_margin_bottom = PAD_Y
	add_theme_stylebox_override("panel", pad)
	var box: = VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	name_label = Label.new()
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	name_label.add_theme_font_override("font", UiKit.header_font())
	name_label.add_theme_font_size_override("font_size", 22)
	name_label.add_theme_color_override("font_color", UiKit.PAPER)
	box.add_child(name_label)
	clock_label = Label.new()
	clock_label.name = "clock_line"
	clock_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	clock_label.add_theme_font_override("font", UiKit.pixel_font())
	clock_label.add_theme_font_size_override("font_size", 11)
	clock_label.add_theme_color_override("font_color", Color("#c0ddd4"))
	box.add_child(clock_label)
	safari_label = Label.new()
	safari_label.name = "safari_line"
	safari_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safari_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	safari_label.add_theme_font_override("font", UiKit.pixel_font())
	safari_label.add_theme_font_size_override("font_size", 9)
	safari_label.add_theme_color_override("font_color", UiKit.AMBER)
	safari_label.visible = false
	box.add_child(safari_label)


func _draw() -> void :
	var card := UiKit.pill(Color("#102a31e8"), Color("#77a9a0"), 12)
	draw_style_box(card, Rect2(Vector2.ZERO, size))
	draw_rect(Rect2(Vector2(size.x - 8.0, 8.0), Vector2(2.0, size.y - 16.0)), Color("#b0ddd0"))
