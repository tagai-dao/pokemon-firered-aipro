class_name PkDialogBox
extends PkWindow







const Controls: = preload("res://scripts/controls.gd")

signal line_done
signal finished
signal answered(yes: bool)
signal chose(id: String)

var auto_advance: = 0.0
const FACE_SIZE: = Vector2(170, 200)
const FACE_TUCK: = 34.0
const BODY_FONT_SIZE: = UiKit.SIZE_BODY + 1

var _label: Label
var _lines: PackedStringArray = []
var _i: = 0
var _chars: = 0.0
var _blip: = 0
var _complete: = false
var _asking: = false
var _open_frame: = -1
var _done_t: = 0.0
var _t: = 0.0
var _choice_win: PkWindow
var _choice: PkMenuList
var _yesno: = false
var _face: TextureRect


func _init() -> void :
	super ()
	custom_minimum_size = Vector2(0, 92)
	_label = Label.new()
	_label.add_theme_font_override("font", UiKit.body_font())
	_label.add_theme_font_size_override("font_size", BODY_FONT_SIZE)
	_label.add_theme_color_override("font_color", Color("#1b2537"))
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var layout: = VBoxContainer.new()
	layout.add_theme_constant_override("separation", 2)
	layout.add_child(_label)
	var footer: = Control.new()
	footer.custom_minimum_size.y = 10
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(footer)
	add_child(layout)
	_choice_win = PkWindow.new()
	_choice_win.top_level = true
	_choice_win.visible = false
	add_child(_choice_win)
	_choice = PkMenuList.new()
	_choice.active = false
	_choice.chosen.connect(_pick)
	_choice.cancelled.connect(_cancel)
	_choice_win.add_child(_choice)
	_face = TextureRect.new()
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_face.stretch_mode = TextureRect.STRETCH_SCALE
	_face.size = FACE_SIZE
	_face.visible = false
	# Keep it owned until the first portrait is placed behind the dialog.
	add_child(_face)
	visible = false
	UiKit.setup_input()



func say(speaker: String, lines: Array, face: = "") -> void :
	_open(speaker, lines)
	_set_face(face)
	await finished


func _set_face(path: String) -> void :
	var tex: Texture2D = load(path) if path != "" and ResourceLoader.exists(path) else null
	_face.visible = tex != null
	if tex == null:
		_face.texture = null
		return
	var at: = AtlasTexture.new()
	at.atlas = tex
	var w: = float(tex.get_width())
	at.region = Rect2(0, 0, w, minf(float(tex.get_height()), w * FACE_SIZE.y / FACE_SIZE.x))
	_face.texture = at

	var host: = get_parent()
	if host != null and _face.get_parent() != host:
		if _face.get_parent() != null:
			_face.get_parent().remove_child(_face)
		host.add_child(_face)

	if host != null and _face.get_index() > get_index():
		host.move_child(_face, get_index())
	_fit_height()
	_place_face()


func _place_face() -> void :

	_face.global_position = global_position + Vector2(28, FACE_TUCK - FACE_SIZE.y)


func ask_yes_no(speaker: String, question: String) -> bool:
	_open(speaker, [question])
	_choice.set_items([{"id": "yes", "label": "YES"}, {"id": "no", "label": "NO"}])
	_yesno = true
	_asking = true
	_show_choice_if_done()
	var yes: bool = await answered
	return yes




func ask_choice(speaker: String, question: String, items: Array) -> String:
	_open(speaker, [question])
	_choice.set_items(items)
	_yesno = false
	_asking = true
	_show_choice_if_done()
	var id: String = await chose
	return id


func current_line() -> int:
	return _i



func is_choice_open() -> bool:
	return _choice_win.visible




func choice_tap(gp: Vector2) -> bool:
	if not _choice_win.visible:
		return false
	var i: = _choice.index_at(gp)
	if i < 0:
		return false
	_choice.index = i
	_choice.confirm()
	return true


func line_complete() -> bool:
	return _complete


func _apply_title_margin() -> void :
	var sb: = StyleBoxFlat.new()
	sb.bg_color = Color("#fbfbf4")
	sb.border_color = Color("#d9d1c1")
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 4
	sb.set_corner_radius_all(20)
	sb.shadow_color = Color(0.03, 0.06, 0.13, 0.28)
	sb.shadow_size = 16
	sb.shadow_offset = Vector2(0, 6)
	sb.content_margin_left = 30
	sb.content_margin_right = 30
	sb.content_margin_top = 20 if title != "" else 14
	sb.content_margin_bottom = 12
	sb.anti_aliasing = true
	add_theme_stylebox_override("panel", sb)


func _fit_height() -> void :
	if anchor_top < 0.99 or anchor_bottom < 0.99:
		return
	var text_str: = _label.text
	var font: = UiKit.body_font()
	var fs: = BODY_FONT_SIZE
	var card_w: = size.x
	if is_equal_approx(anchor_left, 0.5) and is_equal_approx(anchor_right, 0.5) and not Controls.is_touch():
		var max_line_w: = 0.0
		for raw in text_str.split("\n"):
			if not raw.is_empty():
				max_line_w = maxf(max_line_w, font.get_string_size(raw, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		var min_w: = 640.0 if _face.visible else 540.0
		var max_w: = 740.0
		card_w = clampf(max_line_w + 220.0, min_w, max_w)
		offset_left = -card_w * 0.5
		offset_right = card_w * 0.5
	var avail_w: = maxf(card_w - 60.0, 440.0)
	var line_count: = 0
	for raw in text_str.split("\n"):
		if raw.is_empty():
			line_count += 1
			continue
		var w: = font.get_string_size(raw, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		line_count += maxi(1, int(ceil(w / avail_w)))
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER if line_count <= 1 else VERTICAL_ALIGNMENT_TOP
	var target_h: float
	if line_count <= 1:
		target_h = 84.0
	elif line_count == 2:
		target_h = 116.0
	elif line_count == 3:
		target_h = 148.0
	else:
		target_h = minf(198.0, 76.0 + float(line_count) * 30.0)
	offset_top = offset_bottom - target_h
	pivot_offset = Vector2(card_w * 0.5, target_h)


func _open(speaker: String, lines: Array) -> void :
	var was_visible: = visible
	_lines = PackedStringArray(lines) if not lines.is_empty() else PackedStringArray(["..."])
	_i = 0
	_asking = false
	_choice_win.visible = false
	_choice.active = false
	# Default rival BLUE is a person here. Never translate custom names as colours.
	if Game.state != null and speaker == Game.state.rival_name \
			and speaker == GameState.DEFAULT_RIVAL_NAME and TranslationServer.get_locale() == "zh_CN":
		title = LocalLanguage.text("Blue")
	elif Game.state != null and (speaker == Game.state.rival_name or speaker == Game.state.player_name):
		title = speaker
	else:
		title = preload("res://scripts/coast/cast_names.gd").speaker(speaker)
	visible = true
	_open_frame = Engine.get_process_frames()
	_show_line()
	if not was_visible and is_inside_tree():
		pivot_offset = Vector2(size.x * 0.5, size.y)
		scale = Vector2(0.98, 0.96)
		modulate.a = 0.0
		var tw: = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(self, "scale", Vector2.ONE, 0.11)
		tw.tween_property(self, "modulate:a", 1.0, 0.11)


func _show_line() -> void :
	_label.text = LocalLanguage.dialogue(_lines[_i])
	_fit_height()
	_label.visible_characters = 0
	_chars = 0.0
	_blip = 0
	_complete = false
	_done_t = 0.0
	if Settings.text_instant():
		_finish_line()




func _show_choice_if_done() -> void :
	if _complete and not _choice_win.visible:
		_show_choice()


func _finish_line() -> void :
	_label.visible_characters = -1
	_complete = true
	_done_t = 0.0
	line_done.emit()
	if _asking:
		_show_choice()


func _show_choice() -> void :
	_choice_win.reset_size()
	var w: = _choice_win.get_combined_minimum_size()
	_choice_win.global_position = global_position + Vector2(size.x - w.x - 12, - w.y - 10)
	_choice.index = 0
	_choice_win.visible = true
	_choice.active = true
	UiKit.pop_in(_choice_win)


func _pick(id: String) -> void :
	_choice.active = false
	close()
	if _yesno:
		answered.emit(id == "yes")
	else:
		chose.emit(id)


func _cancel() -> void :
	if _yesno:
		_pick("no")
	else:
		_choice.active = false
		close()
		chose.emit("")


func advance() -> void :
	if not visible:
		return
	if not _complete:
		_finish_line()
		return
	if _asking:
		return
	_i += 1
	Audio.play_exact("sfx/ui/cursor", -14.0, 1.0, "UI")
	if _i >= _lines.size():
		close()
		finished.emit()
	else:
		_show_line()


func close() -> void :
	visible = false
	_face.visible = false
	_choice_win.visible = false
	_asking = false




func skip() -> void :
	if not visible:
		return
	if _asking:
		_cancel()
	else:
		close()
		finished.emit()


func _process(delta: float) -> void :
	_t += delta
	if not visible:
		if _face.visible:
			_face.visible = false
		return
	if _face.visible:
		_place_face()
	if not _complete:
		_chars += delta * Settings.text_cps()
		_label.visible_characters = int(_chars)
		if _label.visible_characters - _blip >= 4:
			_blip = _label.visible_characters
			Audio.play_exact("sfx/ui/text_blip", -20.0, 1.0, "UI")
		if _label.visible_characters >= _label.get_total_character_count():
			_finish_line()
	else:
		var auto: = auto_advance if auto_advance > 0.0 else (0.4 if Debug.auto_dialog else 0.0)
		if auto > 0.0:
			_done_t += delta
			if _done_t >= auto:
				if _asking and _choice_win.visible:
					_choice.index = 0
					_choice.confirm()
				elif not _asking:
					advance()
	queue_redraw()


func _unhandled_input(e: InputEvent) -> void :
	if not visible or _choice_win.visible or Engine.get_process_frames() == _open_frame:
		return
	if e.is_action_pressed("interact") or e.is_action_pressed("pk_ok") or e.is_action_pressed("pk_back"):
		advance()
		get_viewport().set_input_as_handled()





func continue_hint() -> String:
	if not visible or not _complete:
		return ""
	var glyph: = Controls.key_label("pk_ok" if Battle.in_battle else "interact")
	return glyph if glyph != "" else "TAP"


func _pill_colors() -> Dictionary:
	if UiKit.version() == "green":
		return {
			"fill": Color("#177e5b"),
			"rim": Color("#47c698"),
			"accent": Color("#1a936f"),
		}
	return {
		"fill": Color("#d44e3f"),
		"rim": Color("#f28b7e"),
		"accent": Color("#d95748"),
	}


func _draw() -> void :
	var pal: = _pill_colors()
	# Bespoke warm-amber Switch RPG accent line along the top edge + soft inner gleam
	draw_line(Vector2(22.0, 2.5), Vector2(size.x - 22.0, 2.5), Color(0.91, 0.65, 0.27, 0.84), 2.5, true)
	draw_line(Vector2(24.0, 5.2), Vector2(size.x - 24.0, 5.2), Color(1.0, 0.99, 0.94, 0.92), 1.2, true)
	draw_line(Vector2(24.0, size.y - 5.0), Vector2(size.x - 24.0, size.y - 5.0), Color(0.86, 0.82, 0.74, 0.6), 1.0, true)

	# Clean Switch-era speaker nameplate pill (bold white text, generous horizontal padding)
	if title != "":
		var hf: = UiKit.header_font()
		var fs: = UiKit.SIZE_SMALL
		var translated: = title
		var tw: = hf.get_string_size(translated, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var pad_x: = 22.0
		var pill_w: = tw + pad_x * 2.0
		var pill_h: = 34.0
		var pill_rect: = Rect2(Vector2(24.0, -18.0), Vector2(pill_w, pill_h))
		var pill_sb: = StyleBoxFlat.new()
		pill_sb.bg_color = pal.fill
		pill_sb.border_color = pal.rim
		pill_sb.border_width_left = 1
		pill_sb.border_width_top = 2
		pill_sb.border_width_right = 1
		pill_sb.border_width_bottom = 2
		pill_sb.set_corner_radius_all(15)
		pill_sb.shadow_color = Color(0.06, 0.05, 0.1, 0.24)
		pill_sb.shadow_size = 6
		pill_sb.shadow_offset = Vector2(0, 3)
		pill_sb.anti_aliasing = true
		draw_style_box(pill_sb, pill_rect)
		# Speaker name centered with subtle drop shadow for crisp legibility
		var txt_y: = pill_rect.position.y + pill_h * 0.5 + fs * 0.34
		draw_string(hf, Vector2(pill_rect.position.x, txt_y + 1.2), translated, HORIZONTAL_ALIGNMENT_CENTER, pill_w, fs, Color(0.08, 0.04, 0.06, 0.32))
		draw_string(hf, Vector2(pill_rect.position.x, txt_y), translated, HORIZONTAL_ALIGNMENT_CENTER, pill_w, fs, UiKit.WHITE)

	var hint: = continue_hint()
	if hint == "":
		return
	var font: = UiKit.header_font()
	var key_fs: = 16
	var key_h: = 28.0
	var width: = maxf(32.0, font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, key_fs).x + 18.0)
	var rect: = Rect2(size.x - width - 20.0, size.y - key_h - 11.0, width, key_h)
	# Lively animated bouncing advance chevron to the left of the keycap
	var bob: = sin(_t * 6.5) * 3.0
	var cx: = rect.position.x - 18.0
	var cy: = rect.position.y + rect.size.y * 0.5 + bob
	var chev: = PackedVector2Array([
		Vector2(cx - 7.5, cy - 4.0),
		Vector2(cx + 7.5, cy - 4.0),
		Vector2(cx, cy + 5.8),
	])
	var chev_shadow: = PackedVector2Array([
		Vector2(cx - 7.5, cy - 2.4),
		Vector2(cx + 7.5, cy - 2.4),
		Vector2(cx, cy + 7.4),
	])
	draw_colored_polygon(chev_shadow, Color(0.08, 0.1, 0.16, 0.2))
	draw_colored_polygon(chev, pal.accent)
	# Crisp 28px tactile Switch-style keycap pill with subtle inner top gleam
	var key_sb: = StyleBoxFlat.new()
	key_sb.bg_color = Color("#f2efe6")
	key_sb.border_color = Color("#c8c0b0")
	key_sb.border_width_left = 1
	key_sb.border_width_top = 1
	key_sb.border_width_right = 1
	key_sb.border_width_bottom = 3
	key_sb.set_corner_radius_all(10)
	key_sb.shadow_color = Color(0.14, 0.12, 0.09, 0.18)
	key_sb.shadow_size = 4
	key_sb.shadow_offset = Vector2(0, 2)
	key_sb.anti_aliasing = true
	draw_style_box(key_sb, rect)
	draw_line(rect.position + Vector2(6.0, 2.5), rect.position + Vector2(width - 6.0, 2.5), Color(1.0, 1.0, 1.0, 0.85), 1.0, true)
	draw_string(font, rect.position + Vector2(0, key_h * 0.5 + key_fs * 0.34), hint,
		HORIZONTAL_ALIGNMENT_CENTER, width, key_fs, Color("#242d3e"))
