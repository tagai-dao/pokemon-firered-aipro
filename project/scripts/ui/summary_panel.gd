extends PkWindow













const StatCalc: = preload("res://scripts/stats/stat_calc.gd")
const MonScript: = preload("res://scripts/stats/mon.gd")
const TrainerLevel: = preload("res://scripts/stats/trainer_level.gd")
const EvRespec: = preload("res://scripts/ui/ev_respec.gd")
const Dex: = preload("res://scripts/dex.gd")
const PokemonSprites: = preload("res://scripts/pokemon_sprites.gd")
const PpWarning: = preload("res://scripts/ui/pp_warning.gd")
const Cooking: = preload("res://scripts/world/cooking.gd")
const Items: = preload("res://scripts/items.gd")

const MAX_MOVES: = 4
const HEADER_H: = 34.0
const FOOTER_H: = 40.0

const PAD: = 16.0
const LEFT_W: = 511.0
const RIGHT_W: = 721.0
const COL_GAP: = 16.0
const BANNER_H: = 48.0
const MOVES_GAP: = 10.0
const ART_W: = 469.0
const ART_H: = 172.0


const SPRITE_PX: = 196
const MOVE_CARD_H: = 72.0
const MOVE_GRID_H: = MOVE_CARD_H * 2.0 + 12.0

var index: = 0

var mon_override: RefCounted
var footer: = ""

var read_only: = false

var move_index: = 0
var move_held: = -1

var stat_view: = 0
var show_iv_ev: bool:
	get: return stat_view != 0
	set(v): stat_view = 1 if v else 0
const STAT_VIEWS: = ["STATS", "IV", "EV"]
var _respec: Control
var _respec_layer: Control

var _bg: StyleBoxFlat
var _header: PkHeaderBar
var _footer_panel: PanelContainer
var _footer_text: Label
var _main: Control
var _left_card: PanelContainer
var _left_inner: VBoxContainer
var _right: VBoxContainer
var _banner: PanelContainer
var _team_value: Label

var _prev_btn: Button
var _next_btn: Button
var _moves_card: PanelContainer
var _moves_root: Control
var _moves_title: Label
var _moves_sub: Label
var _moves_rule: ColorRect
var _moves_grid: GridContainer
var _move_cards: Array = []
var _art_area: Control
var _name_row: Control
var _art_frame: ArtFrame
var _memo: VBoxContainer
var _stats_card: PanelContainer
var _stats_grid: GridContainer
var _stats_meta: Label
var _vitals_card: PanelContainer
var _hints: PkHintBar



class ArtFrame extends Control:
	const PokemonSprites: = preload("res://scripts/pokemon_sprites.gd")
	const Preview := preload("res://scripts/ui/pokemon_model_preview.gd")
	var _portrait: Control
	var tex: Texture2D
	var species: = ""
	var tint: = Color.WHITE
	var sprite_px: = 196

	func _init() -> void :
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		set_process(true)


	func show_model(name: String) -> void:
		_portrait = Preview.new()
		_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_portrait)
		_portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_portrait.offset_top = 8.0
		_portrait.offset_bottom = -8.0
		if _portrait.show_model(name):
			set_process(false)
			queue_redraw()

	func _process(_delta: float) -> void :
		if is_visible_in_tree():
			queue_redraw()


	func sprite_rect() -> Rect2:
		var r: = Rect2(Vector2(8, 6), size - Vector2(16, 12))
		var extent := minf(sprite_px, minf(r.size.x, r.size.y))
		return Rect2(r.get_center() - Vector2.ONE * extent * 0.5, Vector2.ONE * extent)

	func _draw() -> void :
		var r: = Rect2(Vector2(8, 6), size - Vector2(16, 12))
		UiKit.skew_rect(self, r, Color("eef1f6"), Color("dbe1ea"))
		var inner: = r.grow(-5.0)
		UiKit.skew_rect(self, inner, Color(1, 1, 1, 0.55), Color.TRANSPARENT)
		if (_portrait != null and is_instance_valid(_portrait._model)) or (tex == null and species == ""):
			return
		var dst: = sprite_rect()

		draw_set_transform(Vector2(dst.get_center().x, dst.end.y + 2.0), 0.0, Vector2(1.0, 0.24))
		draw_circle(Vector2.ZERO, sprite_px * 0.22, Color(0, 0, 0, 0.15))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


		if species != "" and PokemonSprites.draw_pmd(self, species, dst, 
				Time.get_ticks_msec() / 1000.0, tint):
			return
		if tex != null:
			draw_texture_rect(tex, dst, false, tint)


func _init() -> void :
	super ()
	title = ""
	z_index = 40
	_bg = StyleBoxFlat.new()
	add_theme_stylebox_override("panel", _bg)
	var shell: = Control.new()
	shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shell)

	_header = PkHeaderBar.new()
	_header.screen_title = "SUMMARY"
	_header.custom_minimum_size = Vector2(0, HEADER_H)
	_header.anchor_right = 1.0
	_header.offset_bottom = HEADER_H
	shell.add_child(_header)

	_main = Control.new()
	_main.anchor_right = 1.0
	_main.anchor_bottom = 1.0
	_main.offset_left = PAD
	_main.offset_right = - PAD
	_main.offset_top = HEADER_H + PAD
	_main.offset_bottom = - (FOOTER_H + PAD)
	shell.add_child(_main)
	var cols: = HBoxContainer.new()
	cols.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cols.add_theme_constant_override("separation", int(COL_GAP))
	_main.add_child(cols)
	_left_card = _panel(Color("ffffff"), UiKit.SLATE_200, 16, 12, 14)
	_left_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_left_card.size_flags_stretch_ratio = LEFT_W
	cols.add_child(_left_card)
	_right = VBoxContainer.new()
	_right.add_theme_constant_override("separation", int(MOVES_GAP))
	_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right.size_flags_stretch_ratio = RIGHT_W
	cols.add_child(_right)


	_banner = _panel(Color("ffffff"), UiKit.SLATE_200, 16, 8, 4)
	_banner.custom_minimum_size = Vector2(0, BANNER_H)
	_right.add_child(_banner)
	var bh: = HBoxContainer.new()
	bh.add_theme_constant_override("separation", 10)
	_banner.add_child(bh)
	var prev: = _nav_button("◄  PREV")
	_prev_btn = prev
	prev.pressed.connect( func() -> void : step(-1))
	bh.add_child(prev)
	var center: = HBoxContainer.new()
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_theme_constant_override("separation", 6)
	bh.add_child(center)
	center.add_child(_small("TEAM MEMBER", UiKit.SLATE_500, 13))
	_team_value = _small("[ 1 OF 6 ]", UiKit.INK, 18)
	_team_value.add_theme_font_override("font", UiKit.header_font())
	center.add_child(_team_value)
	var next: = _nav_button("NEXT  ►")
	_next_btn = next
	next.pressed.connect( func() -> void : step(1))
	bh.add_child(next)


	_moves_card = _panel(Color("ffffff"), UiKit.SLATE_200, 16, 0, 0)
	_moves_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right.add_child(_moves_card)
	_moves_root = Control.new()
	_moves_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_moves_card.add_child(_moves_root)
	_moves_title = _small("KNOWN MOVES (4)", UiKit.INK, 18)
	_moves_title.add_theme_font_override("font", UiKit.header_font())
	_moves_root.add_child(_moves_title)
	_moves_sub = _small("PP & POWER SPECS", UiKit.SLATE_500, 12)
	_moves_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_moves_root.add_child(_moves_sub)
	_moves_rule = ColorRect.new()
	_moves_rule.color = UiKit.SLATE_200
	_moves_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_moves_root.add_child(_moves_rule)
	_moves_grid = GridContainer.new()
	_moves_grid.columns = 2
	_moves_grid.add_theme_constant_override("h_separation", 10)
	_moves_grid.add_theme_constant_override("v_separation", 12)
	_moves_root.add_child(_moves_grid)
	_moves_root.resized.connect(_layout_moves)


	_footer_panel = PanelContainer.new()
	_footer_panel.add_theme_stylebox_override("panel", UiKit.header_box())
	_footer_panel.anchor_right = 1.0
	_footer_panel.anchor_top = 1.0
	_footer_panel.anchor_bottom = 1.0
	_footer_panel.offset_top = - FOOTER_H
	_footer_panel.offset_bottom = 0.0
	_footer_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_footer_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	shell.add_child(_footer_panel)
	var fm: = MarginContainer.new()
	fm.add_theme_constant_override("margin_left", 14)
	fm.add_theme_constant_override("margin_right", 14)
	fm.add_theme_constant_override("margin_top", 4)
	fm.add_theme_constant_override("margin_bottom", 4)
	_footer_panel.add_child(fm)
	var fh: = HBoxContainer.new()
	fh.add_theme_constant_override("separation", 12)
	fm.add_child(fh)
	_hints = PkHintBar.new()
	_hints.show_background = false
	fh.add_child(_hints)
	var fgap: = Control.new()
	fgap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fh.add_child(fgap)
	_footer_text = _small("", UiKit.SLATE_300, 13)
	_footer_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fh.add_child(_footer_text)

	UiKit.connect_version(_on_version)
	visible = false


func _ready() -> void :

	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Controls.on_device_changed(_on_device_changed)
	_refresh_nav_caps()
	_update_hints()


func _exit_tree() -> void :
	Controls.off_device_changed(_on_device_changed)


func _on_device_changed(_device: String) -> void :
	_refresh_nav_caps()




func _refresh_nav_caps() -> void :
	var left: = Controls.key_label("pk_prev")
	var right: = Controls.key_label("pk_next")
	if _prev_btn != null:
		_prev_btn.text = (tr("◄  PREV [%s]") % left) if left != "" else "◄  PREV"
	if _next_btn != null:
		_next_btn.text = (tr("NEXT [%s]  ►") % right) if right != "" else "NEXT  ►"


func _process(_delta: float) -> void :
	if respec_open():
		return

	if is_visible_in_tree() and Input.is_action_just_pressed("pk_alt"):
		toggle_iv_ev()
	elif is_visible_in_tree() and Input.is_action_just_pressed("pk_ok") and can_respec():
		_open_respec(_mon())



func can_respec() -> bool:
	var m = _mon()
	return m != null and not read_only and not Battle.in_battle\
	and TrainerLevel.respec_unlocked(Game.state.trainer_level())\
	and not m.ev_respec_used and m.ev_total() > 0


func respec_open() -> bool:
	return _respec != null and _respec.is_open()


func _open_respec(m: RefCounted) -> void :
	if _respec == null:
		_respec_layer = Control.new()
		_respec_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_respec_layer)
		_respec = EvRespec.new()
		_respec_layer.add_child(_respec)
		_respec.closed.connect(_on_respec_closed)
	_respec.open(m)
	_respec.set_anchors_and_offsets_preset.call_deferred(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	UiKit.sfx("confirm")


func _on_respec_closed(applied: bool) -> void :
	if applied:
		Audio.ui("sfx/ui/menu_open")
	refresh()


func _on_version() -> void :
	_apply_bg()
	queue_redraw()


func _apply_bg() -> void :
	_bg.bg_color = Color("f8fafc").lerp(UiKit.accent_light().darkened(0.06), 0.62)



func _draw() -> void :
	var band: = 90.0
	var i: = - int(size.y / band) - 1
	while i * band < size.x + size.y:
		var x: = i * band
		draw_colored_polygon(PackedVector2Array([
			Vector2(x, 0), Vector2(x + 26, 0), 
			Vector2(x + 26 - size.y, size.y), Vector2(x - size.y, size.y), 
		]), Color(UiKit.accent(), 0.03))
		i += 3






func open(i: = 0, ro: = false, _start_page: = -1) -> void :
	index = i
	mon_override = null
	footer = ""
	read_only = ro
	move_index = 0
	move_held = -1
	visible = true
	_apply_bg()
	refresh()



func show_mon(m: RefCounted, footer_text: = "", _start_page: = -1) -> void :
	mon_override = m
	footer = footer_text
	read_only = true
	move_index = 0
	move_held = -1
	visible = true
	_apply_bg()
	refresh()



func step(d: int) -> void :
	var n: int = Game.party.size()
	if n <= 0:
		return
	var i: = posmod(index + d, n)
	for _k in n:
		if not Game.party[i].egg:
			break
		i = posmod(i + d, n)
	if i != index and not Game.party[i].egg:
		index = i
		move_index = 0
		move_held = -1
		Audio.ui("sfx/ui/cursor")
	refresh()


func toggle_iv_ev() -> void :
	stat_view = (stat_view + 1) % STAT_VIEWS.size()
	refresh()



func move_selected(d: int) -> void :
	if read_only:
		return
	var m = _mon()
	if m == null or m.moves.is_empty():
		return
	var n: = mini(m.moves.size(), MAX_MOVES)
	if move_held >= 0:
		var to: = move_held + d
		if to < 0 or to >= n:
			return
		_swap_moves(m, move_held, to)
		move_held = to
		move_index = to
		UiKit.sfx("cursor")
	else:
		var i: = clampi(move_index + d, 0, n - 1)
		if i == move_index:
			return
		move_index = i
		UiKit.sfx("cursor")
	refresh()



func confirm_move() -> void :
	if read_only:
		return
	if _mon() == null:
		return
	move_held = -1 if move_held >= 0 else move_index
	UiKit.sfx("confirm")
	refresh()


func refresh() -> void :
	var m = _mon()
	if m == null:
		return
	var sp: = Dex.species(m.species)
	_team_value.text = tr("[ %d OF %d ]") % [index + 1, maxi(Game.party.size(), 1)]
	_footer_text.text = footer
	_footer_text.visible = footer != ""
	_build_left(m, sp)
	_build_moves(m)
	_update_hints()




func _build_left(m, sp: Dictionary) -> void :
	if _left_inner != null:
		_left_card.remove_child(_left_inner)
		_left_inner.queue_free()
	_left_inner = VBoxContainer.new()
	_left_inner.add_theme_constant_override("separation", 8)
	_left_card.add_child(_left_inner)


	var head: = HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.custom_minimum_size = Vector2(0, 31)
	_name_row = head
	_left_inner.add_child(head)
	var dex: = PkBadge.new()
	dex.kind = &"dex"
	dex.text = "#%03d" % int(sp.get("dex_no", 0))
	dex.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(dex)
	var name_l: = _small(String(m.display_name).to_upper(), UiKit.INK, 26)
	name_l.add_theme_font_override("font", UiKit.header_font())
	name_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(name_l)
	var hgap: = Control.new()
	hgap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hgap)
	var lv: = PkBadge.new()
	lv.kind = &"level"
	lv.text = "Lv. %d" % int(m.level)
	lv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(lv)
	if m.gender == "male" or m.gender == "female":
		var male: bool = m.gender == "male"
		var gl: = _small("♂" if male else "♀", UiKit.BLUE if male else UiKit.RED, 22)
		gl.add_theme_font_override("font", UiKit.header_font())
		gl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(gl)

	var rule: = ColorRect.new()
	rule.color = UiKit.SLATE_200
	rule.custom_minimum_size = Vector2(0, 1)
	_left_inner.add_child(rule)


	_art_area = Control.new()
	_art_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_art_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_art_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_inner.add_child(_art_area)
	_art_frame = ArtFrame.new()
	_art_frame.sprite_px = SPRITE_PX

	_art_frame.tex = PokemonSprites.icon_fitted(m.art_species, SPRITE_PX, 0.99)
	_art_frame.species = String(m.species)
	_art_frame.tint = PokemonSprites.tint(m.species)
	_art_area.add_child(_art_frame)
	_art_frame.show_model(String(m.art_species))
	_memo = VBoxContainer.new()
	_memo.add_theme_constant_override("separation", 1)
	_memo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art_area.add_child(_memo)
	var memo1: = _small("OT %s   ·   ID No. %s   ·   MET %s" % [_ot(m), _trainer_id(), _met_text(m)], 
		UiKit.SLATE_500, 11)
	memo1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_memo.add_child(memo1)

	var obey_cap: int = TrainerLevel.effective_cap(Game.state.trainer_level(), int(m.friend))
	var obey_txt: = "IGNORES YOU above Lv%d" % obey_cap if int(m.level) > obey_cap else "OBEYS up to Lv%d" % obey_cap
	var memo2: = _small("MOOD %s   ·   %s   ·   EVs %d / %d" % [
		MonScript.mood(int(m.friend)), obey_txt, m.ev_total(), StatCalc.EV_MAX_TOTAL], 
		UiKit.accent_dark() if int(m.level) > obey_cap else UiKit.SLATE_500, 11)
	memo2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_memo.add_child(memo2)
	_art_area.resized.connect(_layout_art)
	_layout_art.call_deferred()


	var types_row: = HBoxContainer.new()
	types_row.add_theme_constant_override("separation", 6)
	types_row.custom_minimum_size = Vector2(0, 20)
	_left_inner.add_child(types_row)
	for t in sp.get("types", []):
		var b: = _type_badge(String(t))
		b.custom_minimum_size = Vector2(b.custom_minimum_size.x, 18)
		types_row.add_child(b)
	var tgap: = Control.new()
	tgap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	types_row.add_child(tgap)
	types_row.add_child(_item_marker(m))
	if Cooking.active(m.meal_buff, Clock.minutes):
		var meal: = _small("MEAL · %s · %s" % [Cooking.description(m.meal_buff), Cooking.time_left(m.meal_buff, Clock.minutes)], UiKit.GREEN, 11)
		meal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_left_inner.add_child(meal)


	var nat: = _panel(Color("f9fafb"), UiKit.SLATE_200, 12, 8, 10)
	nat.custom_minimum_size = Vector2(0, 66)
	_left_inner.add_child(nat)
	var nv: = VBoxContainer.new()
	nv.add_theme_constant_override("separation", 1)
	nat.add_child(nv)
	nv.add_child(_kv_line("NATURE:", StatCalc.nature_label(m.nature)))
	nv.add_child(_kv_line("ABILITY:", m.ability_name if m.ability_name != "" else "—"))
	var desc: = _small(m.ability_desc, UiKit.SLATE_500, 11)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nv.add_child(desc)


	_stats_card = _panel(UiKit.SLATE_900, UiKit.SLATE_700, 14, 7, 8)
	_stats_card.custom_minimum_size = Vector2(0, 119)
	_left_inner.add_child(_stats_card)
	var sv: = VBoxContainer.new()
	sv.add_theme_constant_override("separation", 2)
	_stats_card.add_child(sv)
	var sh: = HBoxContainer.new()
	sv.add_child(sh)
	var st: = _small("BASE STATS", UiKit.SLATE_200, 15)
	st.add_theme_font_override("font", UiKit.header_font())
	sh.add_child(st)
	var sg: = Control.new()
	sg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh.add_child(sg)
	if can_respec():
		var tag: = _small("[RESPEC AVAILABLE]", UiKit.AMBER, 11)
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		sh.add_child(tag)
	_stats_meta = _small(["MAX 250", "IV · MAX 31", "EV · MAX 252"][stat_view], UiKit.SLATE_500, 11)
	_stats_meta.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sh.add_child(_stats_meta)
	_stats_grid = GridContainer.new()
	_stats_grid.columns = 2
	_stats_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stats_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stats_grid.add_theme_constant_override("h_separation", 14)
	_stats_grid.add_theme_constant_override("v_separation", 2)
	sv.add_child(_stats_grid)
	var marks: = stat_marks(m.nature)
	for s in StatCalc.STATS:
		var cell: = VBoxContainer.new()
		cell.add_theme_constant_override("separation", 2)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_stats_grid.add_child(cell)
		var ch: = HBoxContainer.new()
		ch.add_theme_constant_override("separation", 4)
		cell.add_child(ch)
		var nl: = RichTextLabel.new()
		nl.bbcode_enabled = true
		nl.fit_content = true
		nl.scroll_active = false
		nl.custom_minimum_size = Vector2(96, 0)
		nl.add_theme_color_override("default_color", UiKit.SLATE_300)
		nl.add_theme_font_override("normal_font", UiKit.header_font())
		nl.add_theme_font_size_override("normal_font_size", 11)
		var mark: = ""
		if marks.get(s, "") == "up":
			mark = "  [color=#f87171]↑[/color]"
		elif marks.get(s, "") == "down":
			mark = "  [color=#60a5fa]↓[/color]"
		nl.text = StatCalc.STAT_NAMES[s].to_upper() + mark
		ch.add_child(nl)
		var cg: = Control.new()
		cg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ch.add_child(cg)

		var val_txt: = str(int(m.stats.get(s, 0)))
		var val: = float(m.stats.get(s, 0))
		var vmax: = 250.0
		var bar_col: = Color.TRANSPARENT
		if stat_view == 1:
			val = float(m.ivs.get(s, 0))
			val_txt = str(int(val))
			vmax = 31.0
		elif stat_view == 2:
			var readable: bool = read_only or Game.state.ev_known().has(s)
			val = float(m.evs.get(s, 0)) if readable else 0.0
			val_txt = str(int(val)) if readable else "?"
			vmax = float(StatCalc.EV_MAX_STAT)
		var vl: = _small(val_txt, UiKit.WHITE, 14)
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		ch.add_child(vl)
		var bar: = PkStatBar.new()
		bar.dark = true
		bar.custom_minimum_size = Vector2(0, 4)
		bar.set_value(val, vmax, bar_col)
		cell.add_child(bar)


func _layout_art() -> void :
	if _art_area == null or _art_frame == null:
		return
	var w: = _art_area.size.x
	var x: = 9.0
	var art_space := maxf(0.0, _art_area.size.y - 42.0)
	var art_height := minf(ART_H, art_space)
	_art_frame.position = Vector2(x, roundf((art_space - art_height) * 0.5))
	_art_frame.size = Vector2(w - x * 2.0, art_height)
	if _memo != null:
		_memo.position = Vector2(0, _art_area.size.y - 38.0)
		_memo.size = Vector2(w, 36.0)




func _build_moves(m) -> void :
	for c in _moves_grid.get_children():
		_moves_grid.remove_child(c)
		c.queue_free()
	_move_cards.clear()
	_moves_title.text = tr("KNOWN MOVES (%d)") % mini(m.moves.size(), MAX_MOVES)
	for i in mini(m.moves.size(), MAX_MOVES):
		var card: = _move_card(m, i)
		_moves_grid.add_child(card)
		_move_cards.append(card)
	if _vitals_card != null:
		_moves_root.remove_child(_vitals_card)
		_vitals_card.queue_free()
	_vitals_card = _vitals(m)
	_moves_root.add_child(_vitals_card)
	_layout_moves.call_deferred()


func _layout_moves() -> void :
	if _moves_root == null or _moves_root.size.x <= 0.0:
		return
	var w: = _moves_root.size.x
	var h: = _moves_root.size.y
	_moves_title.position = Vector2(12, 10)
	_moves_title.size = Vector2(w - 24, 22)
	_moves_sub.position = Vector2(12, 12)
	_moves_sub.size = Vector2(w - 24, 18)
	_moves_rule.position = Vector2(12, 38)
	_moves_rule.size = Vector2(w - 24, 1)
	var grid_h: = MOVE_GRID_H
	var grid_y: = roundf((h - grid_h) * 0.5) + 10.0
	_moves_grid.position = Vector2(12, grid_y)
	_moves_grid.size = Vector2(w - 24, grid_h)
	var cw: = floorf((w - 24 - 10) * 0.5)
	for c in _move_cards:
		c.custom_minimum_size = Vector2(cw, MOVE_CARD_H)
	if _vitals_card != null:
		_vitals_card.position = Vector2(12, h - 12 - 58)
		_vitals_card.size = Vector2(w - 24, 58)



func _move_card(m, i: int) -> Control:
	var id: = String(m.moves[i])
	var mv: = Dex.move_for(id, String(m.species))
	var card: = _panel(Color("f9fafb"), UiKit.SLATE_200, 10, 6, 1)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.tooltip_text = String(mv.get("desc", ""))
	var col: = VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	card.add_child(col)
	var h: = HBoxContainer.new()
	col.add_child(h)
	var nm: = _small(String(mv.get("name", id)), UiKit.INK, 14)
	nm.add_theme_font_override("font", UiKit.header_font())
	h.add_child(nm)
	var gap: = Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(gap)
	var cost: = int(round(Dex.pp_cost(mv)))
	h.add_child(_small("PP COST %d" % cost, 
		_pp_color(m, cost), 14))
	var h2: = HBoxContainer.new()
	h2.add_theme_constant_override("separation", 5)
	col.add_child(h2)
	var tb: = _type_badge(String(mv.get("type", "normal")))
	tb.custom_minimum_size = Vector2(tb.custom_minimum_size.x, 20)
	h2.add_child(tb)
	var gap2: = Control.new()
	gap2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h2.add_child(gap2)
	var power: = int(mv.get("power", 0))
	var acc: = int(mv.get("accuracy", 0))
	h2.add_child(_small("%s · ACC %d%%" % ["—" if power <= 0 else "PWR %d" % power, acc], 
		UiKit.SLATE_500, 12))
	var h3: = HBoxContainer.new()
	h3.add_theme_constant_override("separation", 6)
	col.add_child(h3)
	var desc: = _small(String(mv.get("desc", "")), UiKit.SLATE_500, 11)
	desc.clip_text = true
	desc.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h3.add_child(desc)
	h3.add_child(_small("CD %.1fs · HIT %d" % [Dex.cooldown(mv), Dex.hit_count(mv)], UiKit.SLATE_500, 11))
	return card



func _vitals(m) -> Control:
	var card: = _panel(Color("f9fafb"), UiKit.SLATE_200, 10, 6, 8)
	var row: = HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)
	var hp_ratio: = clampf(float(m.hp) / maxf(float(m.max_hp), 1.0), 0.0, 1.0)
	var pp_state: = PpWarning.state(float(m.pp), float(m.pp_base), _move_costs(m))
	var pp_col: = UiKit.PP_BLUE
	if pp_state == PpWarning.LOW:
		pp_col = UiKit.AMBER
	elif pp_state == PpWarning.REST:
		pp_col = UiKit.RED
	row.add_child(_vital("HP", "%d / %d" % [maxi(m.hp, 0), m.max_hp], hp_ratio, 
		UiKit.hp_color(hp_ratio)))
	row.add_child(_vital("PP", "%d / %d" % [int(round(m.pp)), int(round(m.pp_base))], 
		PpWarning.pp_ratio(float(m.pp), float(m.pp_base)), pp_col))
	var sta: = _stamina()
	if sta < 0.0:
		row.add_child(_vital("STAMINA", "rests in ball", 0.0, UiKit.DIM))
	else:
		row.add_child(_vital("STAMINA", "%d / %d" % [int(round(sta)), int(round(m.pp_base))], 
			sta / maxf(float(m.pp_base), 1.0), UiKit.PP_BLUE))
	var span: = maxi(m.exp_next_level - m.exp_this_level, 1)
	var cur: = clampi(m.xp - m.exp_this_level, 0, span)
	var to_next: = maxi(m.exp_next_level - m.xp, 0)
	row.add_child(_vital("EXP", "%d · %d to Lv %d" % [m.xp, to_next, m.level + 1], 
		float(cur) / float(span), UiKit.PP_BLUE, 11))
	return card


func _vital(label: String, value: String, ratio: float, col: Color, fs: = 12) -> Control:
	var b: = VBoxContainer.new()
	b.add_theme_constant_override("separation", 2)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h: = HBoxContainer.new()
	b.add_child(h)
	var l: = _small(label, UiKit.accent_dark(), 11)
	l.add_theme_font_override("font", UiKit.header_font())
	h.add_child(l)
	var gap: = Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(gap)
	var v: = _small(value, UiKit.INK, fs)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(v)
	var bar: = PkStatBar.new()
	bar.custom_minimum_size = Vector2(0, 5)
	bar.set_value(ratio * 100.0, 100.0, col)
	b.add_child(bar)
	return b




func _mon() -> RefCounted:
	if mon_override != null:
		return mon_override
	if Game.party.is_empty():
		return null
	index = clampi(index, 0, Game.party.size() - 1)
	return Game.party[index]


func _stamina() -> float:
	if mon_override != null or index >= Game.party.size() or not Game.is_out(index):
		return -1.0
	var c = Game.companions.get(index)
	if c == null or not is_instance_valid(c):
		return -1.0
	return float(c.stamina)


func _pp_color(m, cost: int) -> Color:
	match PpWarning.state(float(m.pp), float(m.pp_base), [float(cost)]):
		PpWarning.LOW:
			return UiKit.AMBER
		PpWarning.REST:
			return UiKit.RED
		_:
			return UiKit.PP_BLUE


func _move_costs(m) -> Array:
	var costs: Array = []
	for id in m.moves:
		costs.append(Dex.pp_cost(Dex.move(String(id))))
	return costs


func _held_item_id(m) -> String:
	var v = m.get("held")
	if v == null:
		v = m.get("item")
	return "" if v == null else String(v)


func _item_marker(m) -> Control:
	var row: = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var l: = _small("ITEM", UiKit.SLATE_500, 11)
	l.add_theme_font_override("font", UiKit.header_font())
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	var id: = _held_item_id(m)
	if id == "":
		row.add_child(_small("—", UiKit.DIM, 12))
	else:
		var pill: = _panel(Color("f9fafb"), UiKit.accent_border(), 9, 3, 6)
		pill.add_child(_small(Items.item_name(id), UiKit.INK, 12))
		row.add_child(pill)
	return row


func _type_badge(t: String) -> PkBadge:
	var b: = PkBadge.new()
	b.kind = &"type"
	b.compact = true
	b.text = t.to_upper()
	b.color = Dex.type_color(t)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


func _nav_button(text: String) -> Button:
	var b: = Button.new()
	b.text = text
	b.add_theme_font_override("font", UiKit.header_font())
	b.add_theme_font_size_override("font_size", 13)
	b.custom_minimum_size = Vector2(0, 28)

	var sb: = UiKit.pill(UiKit.PAPER, UiKit.SLATE_300, 9)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, sb)
	return b


func _panel(bg: Color, border: Color, radius: int, margin_x: int, margin_y: int) -> PanelContainer:
	var p: = PanelContainer.new()
	var sb: StyleBoxFlat = UiKit.pill(bg, border, radius)
	sb.set_border_width_all(1)
	sb.content_margin_left = margin_x
	sb.content_margin_right = margin_x
	sb.content_margin_top = margin_y
	sb.content_margin_bottom = margin_y
	sb.anti_aliasing = true
	p.add_theme_stylebox_override("panel", sb)
	return p


func _small(text: String, col: = UiKit.INK, fs: = UiKit.SIZE_SMALL) -> Label:
	var l: = Label.new()
	l.add_theme_font_override("font", UiKit.small_font())
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.text = text
	return l


func _kv_line(key: String, value: String) -> Control:
	var row: = HBoxContainer.new()
	var k: = _small(key, UiKit.SLATE_500, 12)
	k.add_theme_font_override("font", UiKit.header_font())
	row.add_child(k)
	var gap: = Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	var v: = _small(value, UiKit.INK, 13)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(v)
	return row


func _ot(m) -> String:
	if m.owner != "" and m.owner != "player":
		return m.owner
	return Game.state.player_name


func _trainer_id() -> String:
	var id = Game.state.get("trainer_id")
	if id != null:
		return "%05d" % int(id)
	return "%05d" % (absi(Game.state.player_name.hash()) % 100000)


func _met_text(m) -> String:
	if m.met_zone == "":
		return "—"
	if m.met_level <= 0:
		return "In %s" % m.met_zone
	return "Lv %d in %s" % [m.met_level, m.met_zone]



func stat_marks(nature: String) -> Dictionary:
	var out: = {}
	var n: Array = StatCalc.NATURES.get(nature, [])
	if not n.is_empty():
		out[n[0]] = "up"
		out[n[1]] = "down"
	return out


func _swap_moves(m, a: int, b: int) -> void :
	var tmp = m.moves[a]
	m.moves[a] = m.moves[b]
	m.moves[b] = tmp
	Game.party_changed.emit()


func _update_hints() -> void :
	if _hints == null:
		return
	var hints: = [["pk_alt", "IV/EV"], [["pk_prev", "pk_next"], "Cycle Team"], ["pk_back", "Close"]]
	if can_respec():
		hints.insert(1, ["pk_ok", "Redistribute EVs"])
	_hints.set_hints(hints)
