class_name PkHintBar
extends HBoxContainer








const INSET: = 20.0
const HEIGHT: = 28.0


class KeyCap extends Control:
	var label: = ""

	var hold: = false
	var docked: = false
	var light_theme: = false

	const FS: = 16

	func _init(text: String, is_hold: = false, is_docked: = false, is_light: = false) -> void :
		label = text
		hold = is_hold
		docked = is_docked
		light_theme = is_light
		var w: = UiKit.header_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x
		var is_multi: = "/" in text or text.length() > 2
		var min_w: = 48.0 if is_multi else 32.0
		var pad: = 22.0 if is_multi else 18.0
		custom_minimum_size = Vector2(maxf(min_w, w + pad), 28)

	func _draw() -> void :
		var r: = Rect2(Vector2(0, 2), size - Vector2(0, 4))
		var bg_col: Color
		var border_col: Color
		var glyph_col: Color
		if light_theme:
			bg_col = Color(1.0, 1.0, 1.0, 0.98)
			border_col = Color(0.78, 0.73, 0.63, 0.95)
			glyph_col = Color(0.14, 0.18, 0.24, 1.0)
		else:
			bg_col = Color(1.0, 0.96, 0.92, 0.18)
			border_col = Color(1.0, 0.95, 0.88, 0.42)
			glyph_col = Color("#FAF4EC")
		var sb: = UiKit.pill(bg_col, border_col, 6)
		sb.border_width_left = 1
		sb.border_width_right = 1
		sb.border_width_top = 1
		sb.border_width_bottom = 2 if light_theme else 1
		draw_style_box(sb, r)

		draw_string(UiKit.header_font(), Vector2(0, r.get_center().y + 6), label, 
			HORIZONTAL_ALIGNMENT_CENTER, size.x, FS, glyph_col)
		if hold:

			var cx: = size.x * 0.5
			var top: = r.position.y - 2.0
			var hold_col: Color = Color(0.24, 0.28, 0.36, 0.95) if light_theme else Color("#FAF4EC")
			draw_polyline(PackedVector2Array([
				Vector2(cx - 6.0, top), Vector2(cx, top - 5.0), Vector2(cx + 6.0, top)]), 
				hold_col, 2.0)



class BallIcon extends Control:
	const UI: = preload("res://scripts/ui/ui_draw.gd")

	func _init() -> void :
		custom_minimum_size = Vector2(24, 28)

	func _draw() -> void :
		UI.ball_icon(self, Rect2(0, 2, 24, 24))



var show_background: = true:
	set(v):
		show_background = v
		for c in get_children():
			if c is KeyCap:
				c.docked = not show_background
				c.queue_redraw()
		queue_redraw()

var light_theme: = false:
	set(v):
		if light_theme == v:
			return
		light_theme = v
		_rebuild()
		queue_redraw()

var world_interaction := false
var _spec: Array = []



const GROUP: = "hint_bar"




func action_label(action: String) -> String:
	for h in _spec:
		var a = h[0]
		if a is String and String(a) == action:
			return String(h[1])
		if a is Array and (a as Array).has(action):
			return String(h[1])
	return ""


func _init() -> void :
	theme = UiKit.theme()
	add_theme_constant_override("separation", 8)
	add_to_group(GROUP)


	Controls.on_device_changed(_on_device_changed)
	UiKit.connect_version(_on_version)


func _exit_tree() -> void :
	Controls.off_device_changed(_on_device_changed)


func _on_device_changed(_device: String) -> void :
	_rebuild()


func _on_version() -> void :
	_rebuild()
	queue_redraw()


func set_hints(list: Array) -> void :
	_spec = list.duplicate(true)
	_rebuild()




static func _cap(v) -> String:
	if Controls.is_touch():
		return _touch_cap(v)
	if v is Array:
		var parts: = PackedStringArray()
		for a in v:
			parts.append(Controls.key_label(String(a)))
		return " / ".join(parts)
	var s: = String(v)
	return Controls.key_label(s) if Controls.ACTIONS.has(s) else s



const TOUCH_CAPS: = {"pk_ok": "A", "pk_back": "B", "pk_alt": "ALT", "pk_start": "START", "pk_pause": "START", "pk_stats": "IV/EV"}


static func _touch_cap(v) -> String:
	if v is Array:
		return ""
	return String(TOUCH_CAPS.get(String(v), ""))


func _rebuild() -> void :
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var first_group: = true
	for h in _spec:
		var touch_verb: bool = world_interaction and Controls.is_touch() and h[0] == "interact"
		if Controls.is_touch() and not touch_verb and _touch_cap(h[0]) == "":
			continue
		if not first_group and not touch_verb:
			var spacer: = Control.new()
			spacer.custom_minimum_size = Vector2(14, 1)
			spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(spacer)
		first_group = false
		if h[0] is String and String(h[0]) == "":

			var dash: = Label.new()
			dash.theme_type_variation = "SmallLabel"
			dash.text = "–"
			dash.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			dash.add_theme_color_override("font_color", Color(0.45, 0.48, 0.54, 0.90) if light_theme else UiKit.SLATE_300)
			add_child(dash)
		elif not touch_verb:
			add_child(KeyCap.new(_cap(h[0]), h.size() > 2 and String(h[2]) == "hold", not show_background, light_theme))
		if h.size() > 2 and String(h[2]) == "ball":
			add_child(BallIcon.new())
		var l: = Label.new()
		l.text = LocalLanguage.text(String(h[1])).to_upper()
		l.add_theme_font_override("font", UiKit.header_font())
		l.add_theme_font_size_override("font_size", 24 if touch_verb else 15)
		if light_theme:
			l.add_theme_color_override("font_color", Color(0.14, 0.18, 0.24, 1.0))
			l.add_theme_color_override("font_shadow_color", Color(1.0, 1.0, 1.0, 0.45))
			l.add_theme_constant_override("shadow_offset_y", 1)
		else:
			l.add_theme_color_override("font_color", Color(0.96, 0.94, 0.91, 0.88))
			l.add_theme_color_override("font_shadow_color", Color(0.04, 0.02, 0.07, 0.55))
			l.add_theme_constant_override("shadow_offset_y", 1)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(l)


func _draw() -> void :
	if show_background and get_child_count() > 0:
		var sb: StyleBoxFlat
		if light_theme:
			var fill_col: Color = Color(0.99, 0.98, 0.94, 0.94) if world_interaction else Color(0.98, 0.97, 0.93, 0.88)
			var border_col: Color = Color(0.88, 0.62, 0.30, 0.86) if world_interaction else Color(0.84, 0.78, 0.65, 0.78)
			sb = UiKit.pill(fill_col, border_col, 14)
			sb.border_width_left = 1
			sb.border_width_right = 1
			sb.border_width_top = 1
			sb.border_width_bottom = 2
			sb.shadow_color = Color(0.10, 0.14, 0.20, 0.18 if world_interaction else 0.15)
			sb.shadow_size = 10
			sb.shadow_offset = Vector2(0, 3)
		else:
			sb = UiKit.pill(Color(0.07, 0.06, 0.12, 0.86), Color(0.92, 0.76, 0.48, 0.34), 14)
			sb.border_width_left = 1
			sb.border_width_right = 1
			sb.border_width_top = 1
			sb.border_width_bottom = 1
			sb.shadow_color = Color(0.0, 0.0, 0.0, 0.38)
			sb.shadow_size = 10
			sb.shadow_offset = Vector2(0, 3)
		draw_style_box(sb, Rect2(Vector2.ZERO, size).grow_individual(14.0, 7.0, 14.0, 7.0))
