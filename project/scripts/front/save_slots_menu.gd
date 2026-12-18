extends "res://scripts/front/portrait_menu.gd"










signal picked(id: String, slot: int)
signal focus_changed(can_start: bool)

const SLOTS := SaveGame.SLOTS
const SIDE_ITEMS: = [
	{"id": "language", "label": "English / 简体中文"},
	{"id": "local_backup", "label": "DEVICE BACKUP"},
	{"id": "nft_shop", "label": "NFT SHOP"},
	{"id": "options", "label": "OPTIONS"},
	{"id": "gift", "label": "MYSTERY GIFT"}, 
	{"id": "quit", "label": "QUIT"}, 
]

const PANEL_Y := 238.0
const SLOTS_X := 38.0
const SLOTS_W := 424.0
const PANEL_GAP := 20.0
const SIDE_MIN_W := 224.0

var slots: PkMenuList
var side: PkMenuList
var pane: = 0
var _win: PkWindow
var _side_win: PkWindow
var _slot_meta: Label
var _slot_hint: Label
var _saves: Array = []


class _RpgGlassWindow extends PkWindow:
	var focused_pane := false:
		set(v):
			focused_pane = v
			queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		# Soft warm-gold top interior sheen for translucent console RPG glass depth
		var sheen_h := minf(42.0, size.y * 0.28)
		var sheen_a := 0.085 if focused_pane else 0.045
		draw_polygon(
			PackedVector2Array([
				Vector2(6.0, 6.0),
				Vector2(size.x - 6.0, 6.0),
				Vector2(size.x - 6.0, 6.0 + sheen_h),
				Vector2(6.0, 6.0 + sheen_h),
			]),
			PackedColorArray([
				Color(1.0, 0.88, 0.64, sheen_a),
				Color(1.0, 0.88, 0.64, sheen_a),
				Color(1.0, 0.82, 0.52, 0.0),
				Color(1.0, 0.82, 0.52, 0.0),
			])
		)
		# Subtle inner champagne hairline frame
		var inset_r := r.grow(-5.5)
		var inner_sb := StyleBoxFlat.new()
		inner_sb.bg_color = Color.TRANSPARENT
		inner_sb.border_color = Color(0.98, 0.84, 0.54, 0.24 if focused_pane else 0.13)
		inner_sb.set_border_width_all(1)
		inner_sb.set_corner_radius_all(10)
		draw_style_box(inner_sb, inset_r)
		# Subtle bottom-corner gold diamond pips
		var pip_col := Color(0.96, 0.80, 0.48, 0.50 if focused_pane else 0.26)
		for pt in [Vector2(14.0, size.y - 12.0), Vector2(size.x - 14.0, size.y - 12.0)]:
			draw_colored_polygon(PackedVector2Array([
				pt + Vector2(0, -3.0),
				pt + Vector2(3.0, 0),
				pt + Vector2(0, 3.0),
				pt + Vector2(-3.0, 0),
			]), pip_col)
		super._draw()


static func _dark_glass_panel(has_title: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.06, 0.15, 0.82)
	sb.border_color = Color(0.95, 0.78, 0.46, 0.62)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 3
	sb.set_corner_radius_all(14)
	sb.shadow_color = Color(0.03, 0.01, 0.06, 0.52)
	sb.shadow_size = 20
	sb.shadow_offset = Vector2(0, 8)
	sb.content_margin_left = 16.0
	sb.content_margin_right = 16.0
	sb.content_margin_top = 24.0 if has_title else 16.0
	sb.content_margin_bottom = 20.0
	return sb


func _init() -> void :
	theme = UiKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_win = _RpgGlassWindow.new()
	_win.position = Vector2(SLOTS_X, PANEL_Y)
	_win.custom_minimum_size = Vector2(SLOTS_W, 0)
	_win.size = Vector2(SLOTS_W, 240)
	_win.clip_contents = false
	_win.title = "SAVE FILES"
	_win.add_theme_stylebox_override("panel", _dark_glass_panel(true))
	add_child(_win)

	var slots_box := VBoxContainer.new()
	slots_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slots_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	slots_box.add_theme_constant_override("separation", 8)
	_win.add_child(slots_box)

	slots = PkMenuList.new()
	slots.cancellable = true
	slots.cancelled.connect(_close_menu)
	slots.dark_glass = true
	slots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slots.add_theme_constant_override("separation", 8)
	slots.chosen.connect(_on_slot_chosen)
	slots.moved.connect(_on_slot_moved)
	slots_box.add_child(slots)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slots_box.add_child(spacer)

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(0, 1)
	divider.color = Color(0.96, 0.80, 0.48, 0.24)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slots_box.add_child(divider)

	var footer := VBoxContainer.new()
	footer.add_theme_constant_override("separation", 4)
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slots_box.add_child(footer)

	_slot_meta = Label.new()
	_slot_meta.add_theme_font_size_override("font_size", 20)
	_slot_meta.add_theme_color_override("font_color", Color(0.99, 0.92, 0.76, 0.95))
	_slot_meta.add_theme_color_override("font_shadow_color", Color(0.05, 0.02, 0.08, 0.55))
	_slot_meta.add_theme_constant_override("shadow_offset_y", 1)
	_slot_meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slot_meta.clip_text = true
	_slot_meta.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	footer.add_child(_slot_meta)

	_slot_hint = Label.new()
	_slot_hint.add_theme_font_size_override("font_size", 20)
	_slot_hint.add_theme_color_override("font_color", Color(0.94, 0.91, 0.98, 1.0))
	_slot_hint.add_theme_color_override("font_shadow_color", Color(0.05, 0.02, 0.08, 0.55))
	_slot_hint.add_theme_constant_override("shadow_offset_y", 1)
	_slot_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_child(_slot_hint)

	_side_win = _RpgGlassWindow.new()
	_side_win.position = Vector2(SLOTS_X + SLOTS_W + PANEL_GAP, PANEL_Y)
	_side_win.custom_minimum_size = Vector2(SIDE_MIN_W, 0)
	_side_win.size = Vector2(SIDE_MIN_W, 240)
	_side_win.clip_contents = false
	_side_win.title = "MENU"
	_side_win.add_theme_stylebox_override("panel", _dark_glass_panel(true))
	add_child(_side_win)
	side = PkMenuList.new()
	side.cancellable = true
	side.cancelled.connect(_close_menu)
	side.dark_glass = true
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	side.add_theme_constant_override("separation", 6)
	side.chosen.connect( func(id: String) -> void : picked.emit(id, clampi(slots.index, 0, SLOTS - 1) if id in ["cloud","local_backup"] else -1))
	_side_win.add_child(side)
	visible = false



func open(peeks: Array) -> void :
	var items := SIDE_ITEMS.duplicate()
	if OS.has_feature("web") and str(JavaScriptBridge.get_interface("window").aiproPlayer if JavaScriptBridge.get_interface("window").aiproPlayer != null else "").length() == 64:
		items.insert(1, {"id":"trial","label":"OFFICIAL TRIAL"})
		items = items.filter(func(item): return item.id != "local_backup")
		items.insert(1, {"id": "cloud", "label": "OTHER SAVES"})
	side.set_items(items.filter(func(item): return item.id != "quit" or not OS.has_feature("web")))
	_saves = peeks.duplicate()
	var rows: Array = []
	for i in SLOTS:
		rows.append({"id": str(i), "label": _row_label(i, peeks[i] if i < peeks.size() else {})})
	rows.append({"id": "cancel", "label": "CLOSE"})
	slots.set_items(rows)
	# The longest legal names must not resize the save panel over the side menu.
	for label in slots._labels:
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	slots.index = clampi(SaveGame.slot, 0, SLOTS - 1)
	side.index = 0
	_refresh_slot_footer(slots.index)
	var base_side_sep := 6
	side.add_theme_constant_override("separation", base_side_sep)
	_win.custom_minimum_size = Vector2(SLOTS_W, 0)
	_side_win.custom_minimum_size = Vector2(SIDE_MIN_W, 0)
	var slots_h := maxf(236.0, _win.get_combined_minimum_size().y)
	var side_min := _side_win.get_combined_minimum_size()
	var side_w := maxf(SIDE_MIN_W, side_min.x)
	var side_h := maxf(236.0, side_min.y)
	var shared_h := maxf(slots_h, side_h)
	var side_count := side.get_child_count()
	if side_count > 1:
		var extra_h := maxf(0.0, shared_h - side_min.y)
		var balanced_sep := clampi(base_side_sep + int(floor(extra_h / float(side_count - 1))), base_side_sep, 28)
		side.add_theme_constant_override("separation", balanced_sep)
	_win.position = Vector2(SLOTS_X, PANEL_Y)
	_side_win.position = Vector2(SLOTS_X + SLOTS_W + PANEL_GAP, PANEL_Y)
	_win.custom_minimum_size = Vector2(SLOTS_W, shared_h)
	_side_win.custom_minimum_size = Vector2(side_w, shared_h)
	_win.size = Vector2(SLOTS_W, shared_h)
	_side_win.size = Vector2(side_w, shared_h)
	visible = true
	UiKit.pop_in(_win)
	UiKit.pop_in(_side_win)
	_set_pane(0)


func update_cloud_slots(peeks: Array) -> void:
	_saves = peeks.duplicate()
	for i in SLOTS:
		slots._labels[i].text = _row_label(i, peeks[i])
	_refresh_slot_footer(slots.index)


func close() -> void :
	visible = false
	slots.active = false
	side.active = false



static func _row_label(i: int, d: Dictionary) -> String:
	var num: = "%02d" % (i + 1)
	if d.has("cloud_status"):
		var zh := TranslationServer.get_locale().begins_with("zh")
		match d.cloud_status:
			"checking": return num + ("  正在核对云存档…" if zh else "  CHECKING CLOUD…")
			"retry": return num + ("  云端未连接 · 重试" if zh else "  RETRY CLOUD")
		return num + ("  继续云存档 · " if zh else "  CLOUD · ") + LocalLanguage.text(d.location)
	if d.is_empty():
		if TranslationServer.get_locale() == "zh_CN":
			return "%s  空存档  ·  新游戏" % num
		return "%s  EMPTY  ·  NEW GAME" % num
	var st: Dictionary = d.get("state", {})
	var who: = str(st.get("player_name", GameState.DEFAULT_PLAYER_NAME)).to_upper().substr(0, 8)
	var time: = GameState.format_time(float(st.get("play_time", 0.0)))
	var place := LocalLanguage.text(str(d.get("location", "?"))).to_upper()
	return "%s  %s  %s · %s" % [num, who, time, place]



static func _badge_dots(badges) -> String:
	var n: int = badges.size() if badges is Array else 0
	var out: = ""
	for k in 8:
		out += "●" if k < n else "○"
	return out


func _set_pane(p: int) -> void :
	pane = p
	focus_changed.emit(p == 0 and slots.index < SLOTS)
	slots.active = p == 0
	side.active = p == 1
	if _win is _RpgGlassWindow:
		_win.focused_pane = p == 0
	if _side_win is _RpgGlassWindow:
		_side_win.focused_pane = p == 1


func _refresh_slot_footer(i: int) -> void:
	if _slot_meta == null or _slot_hint == null:
		return
	var is_zh := TranslationServer.get_locale() == "zh_CN"
	if i >= SLOTS:
		_slot_meta.text = "返回标题画面" if is_zh else "RETURN TO TITLE SCREEN"
		_slot_hint.text = "← → 切换面板   ·   确认返回" if is_zh else "← → MENU  ·  CONFIRM TO CLOSE"
		return
	var d: Dictionary = _saves[i] if i < _saves.size() and _saves[i] is Dictionary else {}
	if d.has("cloud_status"):
		_slot_meta.text = _row_label(i, d)
		_slot_hint.text = "确认查看账号存档" if is_zh else "SELECT TO CHECK ACCOUNT SAVE"
		return
	if d.is_empty():
		_slot_meta.text = "槽位 %02d  ·  开启全新关都冒险" % (i + 1) if is_zh else "SLOT %02d  ·  NEW KANTO ADVENTURE" % (i + 1)
		_slot_hint.text = "← → 菜单 · 选择槽位开始游戏" if is_zh else "← → MENU  ·  SELECT TO START"
	else:
		var st: Dictionary = d.get("state", {})
		var dots := _badge_dots(st.get("badges", []))
		var place := LocalLanguage.text(str(d.get("location", "KANTO"))).to_upper()
		_slot_meta.text = ("徽章 %s  ·  %s" if is_zh else "BADGES %s  ·  %s") % [dots, place]
		_slot_hint.text = "← → 菜单 · 确认继续 · 次键新游戏" if is_zh else "← → MENU  ·  SELECT TO CONTINUE"


func _on_slot_moved(i: int) -> void :
	focus_changed.emit(pane == 0 and i < SLOTS)
	UiKit.sfx("cursor")
	_refresh_slot_footer(i)


func _close_menu() -> void:
	picked.emit("close", -1)


func _on_slot_chosen(id: String) -> void :
	if id == "cancel":
		picked.emit("close", -1)
		return
	var i: = int(id)
	var full: bool = i < _saves.size() and not (_saves[i] as Dictionary).is_empty()
	picked.emit("continue" if full else "new_game", i)


func _unhandled_input(e: InputEvent) -> void :
	if not visible or not (slots.active or side.active):
		return
	if e.is_action_pressed("pk_left"):
		_set_pane(0)
		get_viewport().set_input_as_handled()
	elif e.is_action_pressed("pk_right"):
		_set_pane(1)
		get_viewport().set_input_as_handled()
	elif e.is_action_pressed("pk_alt") and pane == 0:

		var i: int = slots.index
		if i < SLOTS:
			picked.emit("continue" if _saves[i].has("cloud_status") else "new_game", i)
			get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	_fit_panels(_win, _side_win)
