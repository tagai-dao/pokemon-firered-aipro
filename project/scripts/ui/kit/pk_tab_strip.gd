class_name PkTabStrip
extends Control




signal pressed(index: int)
signal stepped(dir: int)

const UI: = preload("res://scripts/ui/ui_draw.gd")
const Controls: = preload("res://scripts/controls.gd")
const H: = 38.0
const GAP: = 6.0
const PAD: = 5.0
const FS: = 16
const COUNT_FS := 14
const ARROW_W: = 44.0

var tabs: Array = []
var active: = 0
var _rects: Array[Rect2] = []
var _content_scale := 1.0
var _icons := false
var _font_size := FS
var _hover: = -1
var _arrow_l: = Rect2()
var _arrow_r: = Rect2()


func _init() -> void :
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	UiKit.setup_input()
	UiKit.connect_version(queue_redraw)
	mouse_exited.connect( func() -> void : _hover = -1;queue_redraw())
	resized.connect(_on_resized)


func _on_resized() -> void :
	_layout()
	queue_redraw()


func set_tabs(list: Array, active_index: int) -> void :
	tabs = list.duplicate(true)
	active = active_index
	_layout()
	queue_redraw()


func tab_rects() -> Array[Rect2]:
	return _rects


func _label(tab: Dictionary) -> String:
	return LocalLanguage.text(String(tab.get("label", "")))


func _count(tab: Dictionary) -> String:
	var count := int(tab.get("count", 0))
	return str(count) if count > 0 else ""


func _content_width(tab: Dictionary, f: Font) -> float:
	var width := f.get_string_size(_label(tab), HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x
	var count := _count(tab)
	if not count.is_empty():
		width += 6.0 + f.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, COUNT_FS).x
	if _icons and not String(tab.get("icon", "")).is_empty():
		width += 20.0
	return width


func _layout() -> void :
	_rects.clear()
	var f := UiKit.header_font()
	var y := (size.y - H) * 0.5
	var skew := UiKit.skew_dx(H)
	var gaps := GAP * maxi(0, tabs.size() - 1)
	var available := maxf(0, size.x - 2 * (ARROW_W + 8) - gaps - skew)
	var widths: Array[float] = []
	var total := 0.0
	# Keep labels at their native aspect ratio before spending space on decoration.
	_icons = true
	_font_size = FS
	while true:
		widths.clear()
		total = 0.0
		for tab in tabs:
			var w := _content_width(tab, f) + PAD * 2 + skew
			widths.append(w)
			total += w
		if total <= available or _font_size <= 14:
			break
		if _icons:
			_icons = false
		else:
			_font_size -= 1
	_content_scale = minf(1.0, available / maxf(total, 1.0))
	var extra := maxf(0.0, available - total) / maxi(1, tabs.size())
	var x := ARROW_W + 8.0 + skew * 0.5
	for width in widths:
		var w := width * _content_scale + extra
		_rects.append(Rect2(x, y, w, H))
		x += w + GAP
	_arrow_l = Rect2(skew * 0.5, y, ARROW_W, H)
	_arrow_r = Rect2(size.x - ARROW_W - skew * 0.5, y, ARROW_W, H)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_on_resized()


func _draw() -> void :
	if _rects.is_empty():
		_layout()
	var f: = UiKit.header_font()


	for pair in [[_arrow_l, -1, "pk_left"], [_arrow_r, 1, "pk_right"]]:
		var r: Rect2 = pair[0]
		var dir: = int(pair[1])
		UiKit.skew_rect(self, Rect2(r.position + Vector2(UiKit.skew_dx(H) * 0.5, 0), r.size), UiKit.SLATE_800, UiKit.SLATE_700)
		var cy: = r.get_center().y
		var key: = Controls.key_label(StringName(pair[2]))
		if key != "":
			draw_string(f, Vector2(r.position.x, cy + 5), LocalLanguage.text(key), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 14,
				UiKit.AMBER)
		else:
			var tx: = r.get_center().x - dir * 4.0
			draw_colored_polygon(PackedVector2Array([
				Vector2(tx, cy - 6), Vector2(tx + dir * 11.0, cy), Vector2(tx, cy + 6)]), UiKit.AMBER)
	for i in tabs.size():
		var r: = _rects[i]
		var on: = i == active
		var fill: = UiKit.accent() if on else (UiKit.SLATE_700 if i == _hover else UiKit.SLATE_800)
		var rim: = UiKit.accent_border() if on else UiKit.SLATE_700
		UiKit.skew_rect(self, Rect2(r.position + Vector2(UiKit.skew_dx(H) * 0.5, 0), r.size), fill, rim)
		var origin := r.get_center() - Vector2(_content_width(tabs[i], f) * _content_scale * 0.5, 0)
		draw_set_transform(origin, 0, Vector2(_content_scale, 1))
		var x := 0.0
		var icon := String(tabs[i].get("icon", ""))
		if _icons and not icon.is_empty():
			UI.item_icon(self, icon, Rect2(0, -8, 16, 16), not on)
			x = 20.0
		var label := _label(tabs[i])
		draw_string(f, Vector2(x, 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, UiKit.WHITE if on else UiKit.SLATE_100)
		var count := _count(tabs[i])
		if not count.is_empty():
			x += f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x + 6.0
			draw_string(f, Vector2(x, 5), count, HORIZONTAL_ALIGNMENT_LEFT, -1, COUNT_FS, UiKit.WHITE if on else UiKit.AMBER)
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


func _gui_input(e: InputEvent) -> void :
	if e is InputEventMouseMotion:
		var h: = -1
		for i in _rects.size():
			if _rects[i].has_point(e.position):
				h = i
				break
		if h != _hover:
			_hover = h
			queue_redraw()
		return
	if e is InputEventMouseButton and e.pressed:
		var p: Vector2 = e.position
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			stepped.emit(-1)
			accept_event()
			return
		if e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			stepped.emit(1)
			accept_event()
			return
		if e.button_index != MOUSE_BUTTON_LEFT:
			return
		if _arrow_l.has_point(p):
			stepped.emit(-1)
		elif _arrow_r.has_point(p):
			stepped.emit(1)
		else:
			for i in _rects.size():
				if _rects[i].has_point(p):
					pressed.emit(i)
					break
		accept_event()
	elif e is InputEventScreenTouch and e.pressed:
		var p2: Vector2 = e.position
		if _arrow_l.has_point(p2):
			stepped.emit(-1)
		elif _arrow_r.has_point(p2):
			stepped.emit(1)
		else:
			for i in _rects.size():
				if _rects[i].has_point(p2):
					pressed.emit(i)
					break
		accept_event()
