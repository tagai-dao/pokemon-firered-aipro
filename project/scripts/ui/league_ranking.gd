extends CanvasLayer










signal closed

const ART: = "res://assets/ui/league_ranking.png"
const ART_SIZE: = Vector2(1536, 1024)
const LeagueNet: = preload("res://scripts/league/league_net.gd")
const TYPES: = ["offline", "online"]
const TAB_LABELS: = ["INDIGO LEAGUE", "MASTERS CUP"]
const GOLD: = Color(1.0, 0.84, 0.42)
const DIM: = Color(0.62, 0.58, 0.78)
const WHITE: = Color(1, 1, 1)
const ME: = Color(0.6, 1.0, 0.7)

const TABS: = [Rect2(364, 186, 382, 49), Rect2(791, 186, 380, 49)]
const SWITCH_RECT := Rect2(160, 893, 510, 61)
const BACK_RECT := Rect2(866, 893, 510, 61)
# Art rows 256..810 are fitted into 288..810 to make a legible header.
const ROW_Y: = [300, 352, 405, 457, 508, 559, 611, 661, 712, 762]
const ROW_H: = 39.0
const OWN_Y: = 848.0
const COL_RANK: = Rect2(107, 0, 57, 0)
const COL_NAME: = Rect2(186, 0, 790, 0)
const COL_SCORE: = Rect2(1005, 0, 200, 0)
const COL_TIME: = Rect2(1223, 0, 216, 0)
const STATUS_Y: = 242.0
const LIFT: = 3.0

var _tab: = 0
var _scale: = 1.0
var _origin: = Vector2.ZERO
var _board: Control
var _switch_hint: Label
var _back_hint: Label
var _layer_text: Control
var _tab_labels: Array[Label] = []
var _cache: = {}
var _busy: = false
var focus: = {}
var _played: = false


func _ready() -> void :
	layer = maxi(layer, 60)
	add_to_group("touch_menu")
	var dim: = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.75)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_board = Control.new()
	_board.size = ART_SIZE
	add_child(_board)
	_layout()
	get_viewport().size_changed.connect(_layout)
	var art := load(ART) as Texture2D
	# Preserve the crest, frame and controls at their original proportions.
	for band in [Vector4(0, 240, 0, 240), Vector4(240, 256, 240, 288), Vector4(256, 810, 288, 810), Vector4(810, 1024, 810, 1024)]:
		var region := AtlasTexture.new()
		region.atlas = art
		region.region = Rect2(0, band.x, ART_SIZE.x, band.y - band.x)
		var slice := TextureRect.new()
		slice.texture = region
		slice.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		slice.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slice.position.y = band.z
		slice.size = Vector2(ART_SIZE.x, band.w - band.z)
		_board.add_child(slice)
	for i in TABS.size():
		_tab_labels.append(_text(tr(TAB_LABELS[i]), TABS[i], 26, DIM, HORIZONTAL_ALIGNMENT_CENTER, _board))
	_switch_hint = _text("", SWITCH_RECT, 20, GOLD, HORIZONTAL_ALIGNMENT_LEFT, _board)
	_back_hint = _text("", BACK_RECT, 20, GOLD, HORIZONTAL_ALIGNMENT_RIGHT, _board)
	_update_hints(Controls.device())
	Controls.on_device_changed(_update_hints)
	_layer_text = Control.new()
	_board.add_child(_layer_text)
	_show(maxi(TYPES.find(String(focus.get("type", "offline"))), 0))


func _exit_tree() -> void:
	Controls.off_device_changed(_update_hints)


func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	_scale = minf(vp.x / ART_SIZE.x, vp.y / ART_SIZE.y) * 0.96
	_origin = (vp - ART_SIZE * _scale) * 0.5
	_board.position = _origin
	_board.scale = Vector2.ONE * _scale


func _update_hints(_device: String) -> void:
	var left := Controls.key_label("pk_left")
	var right := Controls.key_label("pk_right")
	var back := Controls.key_label("pk_back")
	_switch_hint.text = tr("Switch ranking")
	_back_hint.text = tr("Back")
	if not left.is_empty() and not right.is_empty():
		_switch_hint.text = "[%s / %s]  %s" % [left, right, _switch_hint.text]
	if not back.is_empty():
		_back_hint.text = "[%s]  %s" % [back, _back_hint.text]


func _show(tab: int) -> void :
	_tab = tab
	for i in _tab_labels.size():
		_tab_labels[i].add_theme_color_override("font_color", GOLD if i == _tab else DIM)
	for c in _layer_text.get_children():
		c.queue_free()
	var type: String = TYPES[_tab]
	if not _cache.has(type):
		_status(tr("Loading..."))
		if _busy:
			return
		_busy = true
		var reply: Dictionary = await LeagueNet.board(type)
		_busy = false
		if not is_inside_tree():
			return
		if int(reply.get("_status", 0)) == 200:
			_cache[type] = reply
		if _tab != tab:
			_show(_tab)
			return
		for c in _layer_text.get_children():
			c.queue_free()
		_fill(reply)
		return
	_fill(_cache[type])


func _fill(reply: Dictionary) -> void :
	if int(reply.get("_status", 0)) != 200:
		_notice(tr(TAB_LABELS[_tab]), tr("Can't reach the POKéMON LEAGUE network right now."))
		return
	var entries: Array = reply.get("entries", [])
	if not focus.is_empty() and not _played and String(focus.get("type", "")) == TYPES[_tab]:
		_played = true
		_status_line(reply, entries)
		_insert(entries)
		return
	for i in mini(entries.size(), ROW_Y.size()):
		_row(entries[i], float(ROW_Y[i]), false)
	var personal = reply.get("personal")
	if personal is Dictionary:
		var mine: Dictionary = personal.duplicate()
		mine["name"] = Game.state.player_name
		_row(mine, OWN_Y, true)
	else:
		var how: = "Win the INDIGO LEAGUE this week to enter this ranking!" if _tab == 0\
		else "Win the MASTERS CUP this week to enter this ranking!"
		if entries.is_empty():
			_notice(tr("No titles this week yet."), tr(how))
			return
		_text(tr(how), Rect2(COL_NAME.position.x, OWN_Y - LIFT, COL_NAME.size.x, ROW_H), 19, WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	_status_line(reply, entries)


func _notice(title: String, message: String) -> void:
	# The gold table rows are baked into the art. Cover them without covering the tabs.
	var inner := Panel.new()
	inner.position = Vector2(78, 246)
	inner.size = Vector2(1380, 647)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color("190d36")
	frame.border_color = Color("965a30")
	frame.set_border_width_all(2)
	frame.set_corner_radius_all(24)
	inner.add_theme_stylebox_override("panel", frame)
	_layer_text.add_child(inner)
	for y in [418, 694]:
		var rule := ColorRect.new()
		rule.position = Vector2(456, y)
		rule.size = Vector2(624, 2)
		rule.color = Color(GOLD, 0.48)
		_layer_text.add_child(rule)
	_text(title, Rect2(112, 466, 1312, 90), 36, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	var note := _text(message, Rect2(128, 563, 1280, 102), 24, WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	note.max_lines_visible = 2
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _status_line(reply: Dictionary, entries: Array) -> void :
	var week := String(reply.get("week", ""))
	var what := tr("Weekly ranking") if week.is_empty() else tr("Week of %s") % week
	if entries.is_empty() and String(focus.get("type", "")) != TYPES[_tab]:
		what = tr("No titles this week yet.")
	if reply.has("resets_at"):
		var days := maxi(0, ceili((float(reply.resets_at) - Time.get_unix_time_from_system()) / 86400.0))
		var reset := tr("New week in %d day") if days == 1 else tr("New week in %d days")
		what += "   ·   " + (reset % days)
	_status(what)


func _row(e: Dictionary, y: float, own: bool) -> Control:
	var row: = Control.new()
	_layer_text.add_child(row)
	var c: = ME if own else WHITE
	y -= LIFT
	var rk: = _text(str(int(e.get("rank", 0))), Rect2(COL_RANK.position.x, y, COL_RANK.size.x, ROW_H), 20, GOLD, HORIZONTAL_ALIGNMENT_CENTER, row)
	row.set_meta("rank_label", rk)
	# Public names are data, including names that happen to match a translation key.
	var player_name := String(e.get("name", "")).replace("\n", " ").replace("\r", " ").strip_edges()
	if player_name.is_empty():
		player_name = tr("TRAINER")
	if own:
		player_name = tr("(you)  %s") % player_name
	_text(player_name, Rect2(COL_NAME.position.x, y, COL_NAME.size.x, ROW_H), 22, c, HORIZONTAL_ALIGNMENT_LEFT, row)
	_text("%.1f" % float(e.get("score", 0)), Rect2(COL_SCORE.position.x, y, COL_SCORE.size.x, ROW_H), 22, GOLD, HORIZONTAL_ALIGNMENT_CENTER, row)
	_text(time_text(int(e.get("time_ms", 0))), Rect2(COL_TIME.position.x, y, COL_TIME.size.x, ROW_H), 21, c, HORIZONTAL_ALIGNMENT_CENTER, row)
	return row



func _is_other(entry: Dictionary) -> bool:
	var me := String(focus.get("player_id", ""))
	var id := String(entry.get("player_id", ""))
	if not me.is_empty() and not id.is_empty():
		return me != id
	# Anonymous rows only match when the full ranked result identifies this run.
	for key in ["rank", "name", "score", "time_ms"]:
		if not focus.has(key) or not entry.has(key) or entry[key] != focus[key]:
			return true
	return false


func _insert(entries: Array) -> void :
	var others := entries.filter(_is_other)
	var k: = maxi(int(focus.get("rank", 1)), 1)
	var rows: Array[Control] = []
	for i in mini(others.size(), ROW_Y.size()):
		var e: Dictionary = (others[i] as Dictionary).duplicate()
		e["rank"] = i + 1
		rows.append(_row(e, float(ROW_Y[i]), false))
	var mine: = {"name": focus.get("name", Game.state.player_name), "score": focus.get("score", 0), "time_ms": focus.get("time_ms", 0), "rank": k}
	var own_row: = _row(mine, OWN_Y, true)
	own_row.modulate.a = 0.0
	await get_tree().create_timer(0.7 if not _auto() else 0.01).timeout
	if not is_instance_valid(own_row) or own_row.is_queued_for_deletion():
		return
	var step: = float(ROW_Y[1]) - float(ROW_Y[0])
	if k <= ROW_Y.size():

		var tw: = own_row.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		for i in range(k - 1, rows.size()):
			tw.tween_property(rows[i], "position:y", step, 0.45)
			(rows[i].get_meta("rank_label") as Label).text = str(i + 2)
			if i == ROW_Y.size() - 1:
				tw.tween_property(rows[i], "modulate:a", 0.0, 0.45)
		if rows.size() >= k:
			Audio.play("sfx/battle/bars_slide", -4.0)
			await tw.finished
		else:
			tw.kill()
		var slot: = _glow(float(ROW_Y[k - 1]))
		var row: = _row(mine, float(ROW_Y[k - 1]), true)
		await _fly_in(row, ART_SIZE.x)
		_pulse(slot)
	else:
		var slot: = _glow(OWN_Y)
		var rl: = own_row.get_meta("rank_label") as Label
		own_row.position.x = ART_SIZE.x
		own_row.modulate.a = 1.0
		await _fly_in(own_row, ART_SIZE.x)
		var t: = 0.0
		var from: = k + 40
		while t < 1.0 and not _auto():
			await get_tree().process_frame
			if not is_instance_valid(rl) or rl.is_queued_for_deletion():
				return
			t += get_process_delta_time()
			rl.text = str(int(lerpf(from, k, ease(minf(t, 1.0), 0.3))))
			Audio.ui("sfx/ui/text_blip")
		rl.text = str(k)
		_pulse(slot)
		return
	own_row.position.x = ART_SIZE.x
	own_row.modulate.a = 1.0
	await _fly_in(own_row, ART_SIZE.x)


func _fly_in(row: Control, from_x: float) -> void :
	row.position.x = from_x
	Audio.play("sfx/evolution/evo_flash", -8.0)
	var tw: = row.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(row, "position:x", 0.0, 0.5 if not _auto() else 0.01)
	await tw.finished



func _glow(y: float) -> ColorRect:
	var g: = ColorRect.new()
	g.color = Color(GOLD, 0.0)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.position = Vector2(COL_RANK.position.x - 6, y - 4)
	g.size = Vector2(COL_TIME.end.x - COL_RANK.position.x + 12, ROW_H + 8)
	_layer_text.add_child(g)
	_layer_text.move_child(g, 0)
	return g


func _pulse(g: ColorRect) -> void :
	var tw: = g.create_tween()
	tw.tween_property(g, "color:a", 0.55, 0.15)
	tw.tween_property(g, "color:a", 0.18, 0.5)
	var loop: = g.create_tween().set_loops()
	loop.tween_property(g, "color:a", 0.32, 0.7)
	loop.tween_property(g, "color:a", 0.14, 0.7)


func _auto() -> bool:
	return bool(get_node("/root/Debug").get("auto_dialog"))



static func time_text(ms: int) -> String:
	var s: = ms / 1000
	if s >= 3600:
		return "%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]
	return "%d:%02d" % [s / 60, s % 60]


func _status(t: String) -> void :
	_text(t, Rect2(COL_NAME.position.x, STATUS_Y, COL_NAME.size.x, 46), 22, WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	_text(tr("SCORE"), Rect2(COL_SCORE.position.x, STATUS_Y, COL_SCORE.size.x, 46), 22, WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_text(tr("TIME"), Rect2(COL_TIME.position.x, STATUS_Y, COL_TIME.size.x, 46), 22, WHITE, HORIZONTAL_ALIGNMENT_CENTER)



func _text(t: String, r: Rect2, size: int, col: Color, align: int, parent: Node = null) -> Label:
	var l: = Label.new()
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.max_lines_visible = 1
	l.add_theme_font_override("font", UiKit.body_font())
	l.add_theme_font_size_override("font_size", roundi(size * 1.4))
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 3)
	l.text = t
	(parent if parent else _layer_text).add_child(l)
	l.position = r.position
	l.size = r.size
	return l



func _input(e: InputEvent) -> void :
	var at: = Vector2(-1, -1)
	if e is InputEventScreenTouch and e.pressed:
		at = e.position
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		at = e.position
	if at.x < 0 or e.device == InputEvent.DEVICE_ID_EMULATION:
		return
	at = (at - _origin) / _scale
	for i in TABS.size():
		if TABS[i].grow(12).has_point(at):
			get_viewport().set_input_as_handled()
			if i != _tab:
				_switch()
			return
	if SWITCH_RECT.grow(12).has_point(at):
		_switch()
	elif BACK_RECT.grow(12).has_point(at):
		_close()


func _switch() -> void:
	get_viewport().set_input_as_handled()
	Audio.ui("sfx/ui/cursor")
	_show(1 - _tab)


func _close() -> void:
	get_viewport().set_input_as_handled()
	if not is_queued_for_deletion():
		closed.emit()
		queue_free()


func _unhandled_input(e: InputEvent) -> void :
	if e.is_action_pressed("pk_left") or e.is_action_pressed("pk_right"):
		_switch()
	elif e.is_action_pressed("pk_ok") or e.is_action_pressed("pk_back") or e.is_action_pressed("ui_accept") or e.is_action_pressed("ui_cancel"):
		_close()
