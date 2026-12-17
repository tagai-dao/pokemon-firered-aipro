class_name PkMenuList
extends VBoxContainer







signal chosen(id: String)
signal cancelled
signal moved(index: int)


signal disabled_chosen(id: String)

const ARROW_X: = 14.0
const VECTOR_ICON_IDS: = ["language", "local_backup", "cloud", "options", "nft_shop", "gift", "pvp", "trial", "quit"]

@export var active: = true:
	set(v):
		active = v
		_armed_frame = Engine.get_process_frames()
		_refresh_colors()
		queue_redraw()
@export var cancellable: = true
@export var dark_glass: = false:
	set(v):
		dark_glass = v
		_refresh_row_margins()
		_refresh_colors()
		queue_redraw()

var items: Array = []
var index: = 0
var _rows: Array[Control] = []
var _labels: Array[Label] = []
var _t: = 0.0
var _armed_frame: = -1




class RowIcon extends Control:
	const UI: = preload("res://scripts/ui/ui_draw.gd")
	var id: = "":
		set(v):
			id = v
			queue_redraw()
	var texture: = "":
		set(v):
			texture = v
			queue_redraw()

	func _init(item_id: = "", tex: = "") -> void :
		id = item_id
		texture = tex
		custom_minimum_size = Vector2(32, 32)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void :
		if texture != "":
			var t: = load(texture) as Texture2D
			if t != null:
				var s: = minf(size.x / float(t.get_width()), size.y / float(t.get_height()))
				var d: = Vector2(t.get_width(), t.get_height()) * s
				draw_texture_rect(t, Rect2((size - d) * 0.5, d), false)
				return
		UI.item_icon(self, id, Rect2(Vector2.ZERO, size))


func _init() -> void :
	theme = UiKit.theme()
	add_theme_constant_override("separation", 2)
	UiKit.setup_input()
	add_to_group("pk_list")
	sort_children.connect(queue_redraw)
	UiKit.connect_version(_on_version)


func set_items(list: Array) -> void :
	items = []
	for r in _rows:
		remove_child(r)
		r.queue_free()
	_rows.clear()
	_labels.clear()
	for it in list:
		var d: Dictionary = it if it is Dictionary else {"id": str(it), "label": str(it)}
		items.append(d)
		var m: = MarginContainer.new()
		var item_id: = String(d.get("id", ""))
		var use_vec_icon: = dark_glass and _has_vector_icon(item_id) and not d.has("icon") and not d.has("texture")
		m.add_theme_constant_override("margin_left", 52 if use_vec_icon else 40)
		m.add_theme_constant_override("margin_right", 14 if dark_glass else 18)
		m.add_theme_constant_override("margin_top", 4)
		m.add_theme_constant_override("margin_bottom", 4)
		var l: = Label.new()
		l.oversampling_with_scale = Control.OVERSAMPLING_WITH_SCALE_ENABLED
		if d.get("literal", false):
			l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		var caption := String(d.get("label", d.get("id", "")))
		l.text = caption if d.get("literal",false) else LocalLanguage.text(caption)
		l.add_theme_font_override("font", UiKit.header_font())
		l.add_theme_font_size_override("font_size", UiKit.SIZE_BODY - 2)
		l.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
		if d.has("icon") or d.has("texture"):
			var h: = HBoxContainer.new()
			h.add_theme_constant_override("separation", 10)
			var ic: = RowIcon.new(String(d.get("icon", "")), String(d.get("texture", "")))
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(ic)
			l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(l)
			m.add_child(h)
		else:
			m.add_child(l)
		add_child(m)
		_rows.append(m)
		_labels.append(l)
	index = 0
	if not items.is_empty() and items[0].get("disabled", false):
		move(1)
	_armed_frame = Engine.get_process_frames()
	_refresh_colors()
	queue_redraw()



func highlight_color() -> Color:
	return UiKit.accent()


func _on_version() -> void :
	_refresh_colors()
	queue_redraw()



static func _has_vector_icon(id: String) -> bool:
	return id in VECTOR_ICON_IDS


func _refresh_row_margins() -> void :
	for i in _rows.size():
		if i >= items.size():
			break
		var d: Dictionary = items[i]
		var item_id: = String(d.get("id", ""))
		var use_vec_icon: = dark_glass and _has_vector_icon(item_id) and not d.has("icon") and not d.has("texture")
		_rows[i].add_theme_constant_override("margin_left", 52 if use_vec_icon else 40)
		_rows[i].add_theme_constant_override("margin_right", 14 if dark_glass else 18)


func _refresh_colors() -> void :
	for i in _labels.size():
		var disabled: bool = items[i].get("disabled", false) if i < items.size() else false
		if dark_glass:
			var col: = Color(0.62, 0.56, 0.68, 0.55) if disabled else (Color("fffdf8") if i == index and active else (Color("f8f6f0") if active else Color(0.92, 0.90, 0.88, 0.84)))
			_labels[i].add_theme_color_override("font_color", col)
			_labels[i].add_theme_color_override("font_shadow_color", Color(0.04, 0.02, 0.08, 0.55))
			_labels[i].add_theme_constant_override("shadow_offset_y", 1)
		else:
			var col: = Color("63738b") if disabled else (UiKit.WHITE if i == index and active else UiKit.INK)
			_labels[i].add_theme_color_override("font_color", col)
			_labels[i].add_theme_color_override("font_shadow_color", Color.TRANSPARENT)


func selected_id() -> String:
	return "" if items.is_empty() else String(items[index].get("id", ""))



func index_at(gp: Vector2) -> int:
	for i in _rows.size():
		if _rows[i].get_global_rect().has_point(gp):
			return i
	return -1


func move(d: int) -> void :
	if items.is_empty():
		return
	var i: = index
	for _n in items.size():
		i = wrapi(i + d, 0, items.size())
		if not items[i].get("disabled", false):
			break
	if i != index and not items[i].get("disabled", false):
		index = i
		UiKit.sfx("cursor")
		moved.emit(index)
		_refresh_colors()
		queue_redraw()


func confirm() -> void :
	if items.is_empty():
		return
	if items[index].get("disabled", false):
		UiKit.sfx("error")
		disabled_chosen.emit(selected_id())
		return
	UiKit.sfx("confirm")
	chosen.emit(selected_id())


func back() -> void :
	if not cancellable:
		return
	UiKit.sfx("cancel")
	cancelled.emit()


func _process(delta: float) -> void :
	_t += delta
	if active and is_visible_in_tree():
		queue_redraw()


func _unhandled_input(e: InputEvent) -> void :
	if not active or not is_visible_in_tree() or Engine.get_process_frames() == _armed_frame:
		return
	if e.is_action_pressed("pk_up", true):
		move(-1)
	elif e.is_action_pressed("pk_down", true):
		move(1)
	elif e.is_action_pressed("pk_ok"):
		confirm()
	elif e.is_action_pressed("pk_back"):
		back()
	else:
		return
	get_viewport().set_input_as_handled()


func _draw() -> void :
	if items.is_empty() or index >= _rows.size():
		return
	if dark_glass:
		var div_col: = Color(0.92, 0.72, 0.42, 0.14)
		for i in range(_rows.size() - 1):
			if active and (i == index or i + 1 == index):
				continue
			var r0: = _rows[i].get_rect()
			var r1: = _rows[i + 1].get_rect()
			var y: = roundf((r0.end.y + r1.position.y) * 0.5) + 0.5
			draw_line(Vector2(18.0, y), Vector2(size.x - 16.0, y), div_col, 1.0)

	var r: = _rows[index].get_rect()
	var inset: = UiKit.skew_dx(r.size.y)
	var bar: = Rect2(r.position + Vector2(inset + 6.0, 1.0), Vector2(r.size.x - inset - 10.0, r.size.y - 2.0))
	if not active:
		if not dark_glass:
			UiKit.skew_rect(self, bar, Color(UiKit.SLATE_200, 0.55), Color(UiKit.SLATE_300, 0.85))
	else:
		if dark_glass:
			UiKit.skew_rect(self, bar, Color(0.86, 0.22, 0.24, 0.96), Color(0.96, 0.78, 0.46, 0.92))
		else:
			UiKit.skew_rect(self, bar, UiKit.accent(), UiKit.accent_border())
		var sel_has_vec: = dark_glass and _has_vector_icon(selected_id())
		var arrow_base_x: = inset + (16.0 if sel_has_vec else 20.0)
		var c: = Vector2(arrow_base_x + sin(_t * TAU * 1.5) * 2.0, r.get_center().y)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-5, -6), c + Vector2(5, 0), c + Vector2(-5, 6)]), UiKit.WHITE)

	if dark_glass:
		for i in _rows.size():
			if i >= items.size():
				break
			var item_id: = String(items[i].get("id", ""))
			if not _has_vector_icon(item_id):
				continue
			var row_r: = _rows[i].get_rect()
			var is_sel: = active and i == index
			var ic_col: Color = Color(1.0, 1.0, 1.0, 1.0) if is_sel else Color(0.95, 0.80, 0.50, 0.92)
			var ic_center: = Vector2(34.0, row_r.get_center().y)
			_draw_vector_icon(item_id, ic_center, ic_col, is_sel)


func _draw_vector_icon(id: String, c: Vector2, col: Color, _selected: bool) -> void :
	const S: = 1.6
	var fill_col: = Color(col.r, col.g, col.b, 0.16)
	match id:
		"language":
			# Globe: translucent tint + 1.6px ring, equator & meridians
			draw_circle(c, 6.2, fill_col)
			draw_arc(c, 6.2, 0.0, TAU, 24, col, S, true)
			draw_line(c + Vector2(-6.0, 0.0), c + Vector2(6.0, 0.0), col, S, true)
			var mer_l: = PackedVector2Array()
			var mer_r: = PackedVector2Array()
			for k in 9:
				var a: = -PI * 0.5 + PI * float(k) / 8.0
				var sy: = sin(a) * 6.0
				var cx: = cos(a) * 2.9
				mer_l.append(c + Vector2(-cx, sy))
				mer_r.append(c + Vector2(cx, sy))
			draw_polyline(mer_l, col, 1.35, true)
			draw_polyline(mer_r, col, 1.35, true)
		"local_backup":
			# Crisp floppy/save disk icon
			var body_poly: = PackedVector2Array([
				c + Vector2(-5.5, -5.5),
				c + Vector2(3.0, -5.5),
				c + Vector2(5.5, -3.0),
				c + Vector2(5.5, 5.5),
				c + Vector2(-5.5, 5.5),
			])
			draw_colored_polygon(body_poly, fill_col)
			var body: = body_poly.duplicate()
			body.append(body_poly[0])
			draw_polyline(body, col, S, true)
			draw_rect(Rect2(c + Vector2(-2.8, -5.3), Vector2(4.6, 3.6)), col, false, S)
			draw_line(c + Vector2(-2.6, 2.4), c + Vector2(2.6, 2.4), col, S, true)
		"cloud":
			# Crisp cloud save icon with subtle inner tint
			draw_circle(c + Vector2(-3.0, 1.0), 2.9, fill_col)
			draw_circle(c + Vector2(0.0, -1.4), 3.4, fill_col)
			draw_circle(c + Vector2(3.4, 1.0), 2.5, fill_col)
			draw_rect(Rect2(c + Vector2(-3.2, 0.6), Vector2(6.8, 3.4)), fill_col, true)
			draw_arc(c + Vector2(-3.2, 1.0), 3.0, PI * 0.5, PI * 1.65, 12, col, S, true)
			draw_arc(c + Vector2(0.0, -1.6), 3.6, PI * 1.05, PI * 2.0, 14, col, S, true)
			draw_arc(c + Vector2(3.6, 1.0), 2.6, -PI * 0.45, PI * 0.5, 12, col, S, true)
			draw_line(c + Vector2(-3.4, 4.0), c + Vector2(3.8, 4.0), col, S, true)
		"options":
			# Clean gear/cog icon
			draw_circle(c, 4.5, fill_col)
			draw_arc(c, 2.1, 0.0, TAU, 16, col, S, true)
			draw_arc(c, 4.5, 0.0, TAU, 20, col, S, true)
			for k in 8:
				var ang: = float(k) * TAU / 8.0
				var dir: = Vector2(cos(ang), sin(ang))
				draw_line(c + dir * 4.4, c + dir * 6.5, col, S, true)
		"nft_shop":
			# Faceted diamond/gem icon — unified 1.6px warm-gold/white linework & 0.16 tint
			var gem: = PackedVector2Array([
				c + Vector2(-3.8, -5.2),
				c + Vector2(3.8, -5.2),
				c + Vector2(6.4, -1.4),
				c + Vector2(0.0, 6.0),
				c + Vector2(-6.4, -1.4),
			])
			draw_colored_polygon(gem, fill_col)
			var outline: = gem.duplicate()
			outline.append(gem[0])
			draw_polyline(outline, col, S, true)
			draw_line(c + Vector2(-6.2, -1.4), c + Vector2(6.2, -1.4), col, S, true)
			draw_polyline(PackedVector2Array([c + Vector2(-2.0, -5.2), c + Vector2(-2.3, -1.4), c + Vector2(0.0, 5.8)]), col, 1.35, true)
			draw_polyline(PackedVector2Array([c + Vector2(2.0, -5.2), c + Vector2(2.3, -1.4), c + Vector2(0.0, 5.8)]), col, 1.35, true)
		"gift":
			# Ribbon gift-box icon
			draw_rect(Rect2(c + Vector2(-5.2, -1.2), Vector2(10.4, 7.0)), fill_col, true)
			draw_rect(Rect2(c + Vector2(-6.2, -3.6), Vector2(12.4, 2.5)), fill_col, true)
			draw_rect(Rect2(c + Vector2(-5.2, -1.2), Vector2(10.4, 7.0)), col, false, S)
			draw_rect(Rect2(c + Vector2(-6.2, -3.6), Vector2(12.4, 2.5)), col, false, S)
			draw_line(c + Vector2(0.0, -3.6), c + Vector2(0.0, 5.8), col, S, true)
			draw_arc(c + Vector2(-2.2, -4.8), 1.8, PI * 0.2, PI * 1.9, 12, col, S, true)
			draw_arc(c + Vector2(2.2, -4.8), 1.8, -PI * 0.9, PI * 0.8, 12, col, S, true)
		"pvp":
			# Crossed blades / duel badge
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(0.0, -5.8), c + Vector2(5.8, 0.0), c + Vector2(0.0, 5.8), c + Vector2(-5.8, 0.0),
			]), fill_col)
			draw_line(c + Vector2(-5.2, -5.2), c + Vector2(5.2, 5.2), col, S, true)
			draw_line(c + Vector2(5.2, -5.2), c + Vector2(-5.2, 5.2), col, S, true)
			draw_line(c + Vector2(-5.4, 2.2), c + Vector2(-2.2, 5.4), col, S, true)
			draw_line(c + Vector2(5.4, 2.2), c + Vector2(2.2, 5.4), col, S, true)
		"trial":
			# Trophy emblem
			var cup: = PackedVector2Array([
				c + Vector2(-4.2, -5.4),
				c + Vector2(4.2, -5.4),
				c + Vector2(3.4, -0.4),
				c + Vector2(0.0, 1.8),
				c + Vector2(-3.4, -0.4),
			])
			draw_colored_polygon(cup, fill_col)
			var cup_line: = cup.duplicate()
			cup_line.append(cup[0])
			draw_polyline(cup_line, col, S, true)
			draw_arc(c + Vector2(-4.2, -3.2), 1.8, PI * 0.5, PI * 1.5, 10, col, S, true)
			draw_arc(c + Vector2(4.2, -3.2), 1.8, -PI * 0.5, PI * 0.5, 10, col, S, true)
			draw_line(c + Vector2(0.0, 1.8), c + Vector2(0.0, 5.4), col, S, true)
			draw_line(c + Vector2(-3.2, 5.4), c + Vector2(3.2, 5.4), col, S, true)
		"quit":
			# Power / exit emblem
			draw_circle(c + Vector2(0.0, 0.6), 5.0, fill_col)
			draw_arc(c + Vector2(0.0, 0.6), 5.2, -PI * 0.25, PI * 1.25, 20, col, S, true)
			draw_line(c + Vector2(0.0, -5.8), c + Vector2(0.0, -0.4), col, S, true)
