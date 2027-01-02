extends Control





const FrontEnd: = preload("res://scripts/front/front_end.gd")
const CreatureDef: = preload("res://scripts/creature.gd")
const PicnicScript: = preload("res://scripts/world/picnic.gd")
const Dex: = preload("res://scripts/dex.gd")
const StudioStage := preload("res://scripts/ui/portrait_studio.gd")
const BOOT: = "res://scenes/front/boot.tscn"

var is_open: = false
var _win: PkWindow
var _list: PkMenuList
var _card: TrainerCard
var _dialog: PkDialogBox
var _options: OptionsScreen
var _watching: Control
var _map: TownMapPanel
var _scrim: ColorRect
var _showcase: PartnerShowcase
var _showcase_idx: = 0
var _footer_pill: PanelContainer
var _footer_hints: PkHintBar
var _compact_resume := false

const BACKDROP := preload("res://shaders/coast_projection.gdshader")


class PartyOrbBar extends Control:
	signal orb_picked(idx: int)
	signal step_requested(delta: int)

	var active_idx: = 0
	var count: = 0
	var hp_ratios: Array[float] = []
	var _orb_centers: Array[Vector2] = []
	var _left_rect: Rect2
	var _right_rect: Rect2

	func _init() -> void:
		custom_minimum_size = Vector2(0, 28)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_STOP

	func sync_party(idx: int) -> void:
		active_idx = idx
		count = Game.party.size()
		hp_ratios.clear()
		for i in count:
			var m = Game.party[i]
			var r := 1.0 if m.egg else clampf(float(m.hp) / maxf(float(m.max_hp), 1.0), 0.0, 1.0)
			hp_ratios.append(r)
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if count > 1 and _left_rect.has_point(event.position):
				step_requested.emit(-1)
				accept_event()
				return
			if count > 1 and _right_rect.has_point(event.position):
				step_requested.emit(1)
				accept_event()
				return
			for i in _orb_centers.size():
				if i < count and event.position.distance_to(_orb_centers[i]) <= 13.0:
					orb_picked.emit(i)
					accept_event()
					return

	func _draw() -> void:
		_orb_centers.clear()
		var slots := 6
		var spacing := 28.0
		var total_w := float(slots - 1) * spacing
		var start_x := (size.x - total_w) * 0.5
		var cy := size.y * 0.5
		if count > 1:
			_left_rect = Rect2(start_x - 36.0, 0.0, 24.0, size.y)
			_right_rect = Rect2(start_x + total_w + 12.0, 0.0, 24.0, size.y)
			var f := UiKit.header_font()
			draw_string(f, Vector2(_left_rect.position.x, cy + 5.0), "◀", HORIZONTAL_ALIGNMENT_CENTER, _left_rect.size.x, 14, UiKit.SLATE_500)
			draw_string(f, Vector2(_right_rect.position.x, cy + 5.0), "▶", HORIZONTAL_ALIGNMENT_CENTER, _right_rect.size.x, 14, UiKit.SLATE_500)
		else:
			_left_rect = Rect2()
			_right_rect = Rect2()
		for i in slots:
			var p := Vector2(start_x + float(i) * spacing, cy)
			_orb_centers.append(p)
			if i >= count:
				draw_circle(p, 4.5, Color(UiKit.SLATE_300, 0.7))
				continue
			var is_sel := (i == active_idx)
			var r := 8.5 if is_sel else 6.0
			var hp_r := hp_ratios[i] if i < hp_ratios.size() else 1.0
			var top_col := UiKit.SLATE_500 if hp_r <= 0.0 else (UiKit.accent() if is_sel else Color("ef4444").lerp(UiKit.SLATE_500, 0.25))
			if is_sel:
				draw_circle(p, r + 3.5, Color(UiKit.accent().r, UiKit.accent().g, UiKit.accent().b, 0.24))
			# Pokéball orb
			draw_circle(p, r, UiKit.WHITE)
			draw_arc(p, r, PI, TAU, 20, top_col, r, true)
			draw_line(Vector2(p.x - r, p.y), Vector2(p.x + r, p.y), UiKit.SLATE_800, 1.5, true)
			draw_arc(p, r, 0.0, TAU, 24, UiKit.SLATE_800 if is_sel else UiKit.SLATE_500, 1.5, true)
			draw_circle(p, 2.4 if is_sel else 1.8, UiKit.WHITE)
			draw_arc(p, 2.4 if is_sel else 1.8, 0.0, TAU, 12, UiKit.SLATE_800, 1.2, true)


class PartnerShowcase extends PanelContainer:
	signal party_picked(idx: int)
	signal party_stepped(delta: int)

	var _sb: StyleBoxFlat
	var _tag_lbl: Label
	var _shiny_lbl: Label
	var _lv_badge: PkBadge
	var _stage: StudioStage
	var _name_lbl: Label
	var _gender_lbl: Label
	var _types_box: HBoxContainer
	var _hp_val_lbl: Label
	var _hp_bar: PkStatBar
	var _orb_bar: PartyOrbBar

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		_sb = StyleBoxFlat.new()
		_sb.bg_color = Color(0.988, 0.982, 0.955, 0.93)
		_sb.border_color = Color(0.84, 0.87, 0.90, 0.95)
		_sb.set_border_width_all(2)
		_sb.set_corner_radius_all(22)
		_sb.shadow_color = Color(0.05, 0.07, 0.14, 0.24)
		_sb.shadow_size = 18
		_sb.shadow_offset = Vector2(0, 8)
		_sb.content_margin_left = 18
		_sb.content_margin_right = 18
		_sb.content_margin_top = 14
		_sb.content_margin_bottom = 12
		_sb.anti_aliasing = true
		add_theme_stylebox_override("panel", _sb)

		var root := VBoxContainer.new()
		root.add_theme_constant_override("separation", 10)
		add_child(root)

		# Header strip: PARTNER tag + shiny + Lv badge
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		root.add_child(top)
		_tag_lbl = Label.new()
		_tag_lbl.text = LocalLanguage.text("PARTNER")
		_tag_lbl.add_theme_font_override("font", UiKit.header_font())
		_tag_lbl.add_theme_font_size_override("font_size", 19)
		_tag_lbl.add_theme_color_override("font_color", UiKit.SLATE_500)
		_tag_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(_tag_lbl)

		_shiny_lbl = Label.new()
		_shiny_lbl.text = "★"
		_shiny_lbl.add_theme_font_override("font", UiKit.header_font())
		_shiny_lbl.add_theme_font_size_override("font_size", 16)
		_shiny_lbl.add_theme_color_override("font_color", UiKit.AMBER)
		_shiny_lbl.visible = false
		top.add_child(_shiny_lbl)

		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(sp)

		_lv_badge = PkBadge.new()
		_lv_badge.kind = &"level"
		_lv_badge.compact = true
		top.add_child(_lv_badge)

		# Live 3D Studio Stage
		_stage = StudioStage.new()
		root.add_child(_stage)

		# Name + Gender + Type badges
		var info := VBoxContainer.new()
		info.add_theme_constant_override("separation", 6)
		root.add_child(info)

		var name_row := HBoxContainer.new()
		name_row.add_theme_constant_override("separation", 6)
		info.add_child(name_row)

		_name_lbl = Label.new()
		_name_lbl.add_theme_font_override("font", UiKit.header_font())
		_name_lbl.add_theme_font_size_override("font_size", 24)
		_name_lbl.add_theme_color_override("font_color", UiKit.INK)
		_name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_row.add_child(_name_lbl)

		_gender_lbl = Label.new()
		_gender_lbl.add_theme_font_override("font", UiKit.header_font())
		_gender_lbl.add_theme_font_size_override("font_size", 20)
		_gender_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		name_row.add_child(_gender_lbl)

		_types_box = HBoxContainer.new()
		_types_box.add_theme_constant_override("separation", 6)
		name_row.add_child(_types_box)

		# HP readout + bar
		var hp_row := HBoxContainer.new()
		hp_row.add_theme_constant_override("separation", 6)
		info.add_child(hp_row)
		var hp_tag := Label.new()
		hp_tag.text = LocalLanguage.text("HP")
		hp_tag.add_theme_font_override("font", UiKit.header_font())
		hp_tag.add_theme_font_size_override("font_size", 19)
		hp_tag.add_theme_color_override("font_color", UiKit.SLATE_500)
		hp_row.add_child(hp_tag)

		_hp_val_lbl = Label.new()
		_hp_val_lbl.add_theme_font_override("font", UiKit.body_font())
		_hp_val_lbl.add_theme_font_size_override("font_size", 20)
		_hp_val_lbl.add_theme_color_override("font_color", UiKit.SLATE_700)
		_hp_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_hp_val_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hp_row.add_child(_hp_val_lbl)

		_hp_bar = PkStatBar.new()
		_hp_bar.custom_minimum_size = Vector2(0, 10)
		info.add_child(_hp_bar)

		# Party orb switcher
		_orb_bar = PartyOrbBar.new()
		_orb_bar.orb_picked.connect(func(i: int): party_picked.emit(i))
		_orb_bar.step_requested.connect(func(d: int): party_stepped.emit(d))
		root.add_child(_orb_bar)

	func show_party_index(idx: int) -> void:
		if Game.party.is_empty():
			return
		var i := clampi(idx, 0, Game.party.size() - 1)
		var mon = Game.party[i]
		_tag_lbl.text = LocalLanguage.text("LEAD" if i == 0 else "PARTNER")
		_shiny_lbl.visible = bool(mon.shiny) and not bool(mon.egg)
		_lv_badge.visible = not bool(mon.egg)
		_lv_badge.text = "Lv.%d" % int(mon.level)
		_name_lbl.text = LocalLanguage.text(String(mon.display_name))
		var g := String(mon.gender) if not bool(mon.egg) else ""
		if g == "M":
			_gender_lbl.text = "♂"
			_gender_lbl.add_theme_color_override("font_color", Color("3b82f6"))
			_gender_lbl.visible = true
		elif g == "F":
			_gender_lbl.text = "♀"
			_gender_lbl.add_theme_color_override("font_color", Color("ec4899"))
			_gender_lbl.visible = true
		else:
			_gender_lbl.visible = false

		for child in _types_box.get_children():
			child.queue_free()
		var types: Array = mon.types if not bool(mon.egg) else []
		for t in types:
			var badge := PkBadge.new()
			badge.kind = &"type"
			badge.compact = true
			badge.color = Dex.type_color(String(t))
			badge.text = String(t).to_upper()
			_types_box.add_child(badge)

		var accent: Color = Dex.type_color(String(types[0])) if not types.is_empty() else UiKit.accent()
		_sb.border_color = Color(0.84, 0.87, 0.90, 0.95).lerp(accent, 0.35)

		if bool(mon.egg):
			_hp_val_lbl.text = LocalLanguage.text("EGG")
			_hp_bar.set_value(1.0, 1.0, UiKit.AMBER)
		else:
			var cur_hp := maxi(int(mon.hp), 0)
			var max_hp := maxi(int(mon.max_hp), 1)
			var ratio := float(cur_hp) / float(max_hp)
			_hp_val_lbl.text = "%d / %d" % [cur_hp, max_hp]
			_hp_bar.set_value(float(cur_hp), float(max_hp), UiKit.hp_color(ratio))

		_stage.show_mon(mon)
		_orb_bar.sync_party(i)


func _init() -> void :
	theme = UiKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.setup_input()
	_scrim = ColorRect.new()
	_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scrim.color = Color(0.06, 0.10, 0.18, 0.36)
	var scrim_mat := ShaderMaterial.new()
	scrim_mat.shader = BACKDROP
	scrim_mat.set_shader_parameter("pause_panel", true)
	_scrim.material = scrim_mat
	_scrim.visible = false
	add_child(_scrim)

	_showcase = PartnerShowcase.new()
	_showcase.anchor_left = 0.0
	_showcase.anchor_right = 0.0
	_showcase.anchor_top = 0.5
	_showcase.anchor_bottom = 0.5
	_showcase.offset_left = 44.0
	_showcase.offset_right = 408.0
	_showcase.offset_top = -270.0
	_showcase.offset_bottom = 242.0
	_showcase.visible = false
	_showcase.party_picked.connect(_set_showcase_index)
	_showcase.party_stepped.connect(_step_showcase)
	add_child(_showcase)

	_footer_pill = PanelContainer.new()
	_footer_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_footer_pill.anchor_left = 0.0
	_footer_pill.anchor_right = 0.0
	_footer_pill.anchor_top = 1.0
	_footer_pill.anchor_bottom = 1.0
	_footer_pill.offset_left = 44.0
	_footer_pill.offset_bottom = -24.0
	_footer_pill.offset_top = -24.0
	_footer_pill.offset_right = 44.0
	_footer_pill.grow_horizontal = Control.GROW_DIRECTION_END
	_footer_pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var pill_sb := StyleBoxFlat.new()
	pill_sb.bg_color = Color(0.08, 0.11, 0.17, 0.86)
	pill_sb.border_color = Color(1.0, 1.0, 1.0, 0.16)
	pill_sb.set_border_width_all(1)
	pill_sb.set_corner_radius_all(18)
	pill_sb.content_margin_left = 16
	pill_sb.content_margin_right = 16
	pill_sb.content_margin_top = 6
	pill_sb.content_margin_bottom = 6
	pill_sb.shadow_color = Color(0.02, 0.04, 0.09, 0.34)
	pill_sb.shadow_size = 10
	pill_sb.shadow_offset = Vector2(0, 4)
	pill_sb.anti_aliasing = true
	_footer_pill.add_theme_stylebox_override("panel", pill_sb)
	_footer_pill.visible = false
	add_child(_footer_pill)

	_footer_hints = PkHintBar.new()
	_footer_hints.show_background = false
	_footer_hints.light_theme = false
	_footer_hints.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_footer_hints.child_entered_tree.connect(_style_resume_hint)
	_footer_pill.add_child(_footer_hints)
	_win = PkWindow.new()
	_win.custom_minimum_size = Vector2(260, 0)
	_win.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_win.offset_left = -290
	_win.offset_top = 24
	_win.offset_right = -24
	add_child(_win)
	_list = PkMenuList.new()
	_list.active = false
	_list.chosen.connect(_on_chosen)
	_list.cancelled.connect(close)
	_list.moved.connect( func(_i): _card.visible = false)
	_win.add_child(_list)
	_card = TrainerCard.new()
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card.visible = false
	_card.closed.connect( func():
		if _from_watch:
			close()
			return
		_win.visible = true
		_win.modulate.a = 1.0
		_list.active = true
		_sync_showcase_visibility(true))
	add_child(_card)
	_dialog = PkDialogBox.new()
	_dialog.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_dialog.offset_left = 120
	_dialog.offset_right = -120
	_dialog.offset_top = -190
	_dialog.offset_bottom = -30
	add_child(_dialog)
	_options = OptionsScreen.new()
	_options.closed.connect( func():
		_list.active = true
		_sync_showcase_visibility(true))
	_options.reset_confirmed.connect(_on_reset_confirmed)
	add_child(_options)
	visible = false


var _from_watch := false


func open_from_watch(page: String) -> void:
	if not can_open() or Battle.in_battle or Game.daily_build:
		return
	if page not in ["pokedex","map","bag","pokemon","trainer","save"]:
		return
	if (page == "pokedex" and not Game.flags.get("has_pokedex",false)) or (page == "map" and Game.item_count("town_map") < 1):
		return
	if (page == "save" and not SaveGame.enabled) or (page == "pokemon" and Game.party.is_empty()):
		return
	_from_watch = page != "save"
	open()
	_on_chosen(page)


func can_open() -> bool:
	if is_open or Game.get_player() == null or not Game._evolving.is_empty() or Game.night_prologue_active():
		return false
	if Battle.in_battle:
		return Battle.can_pause_menu()
	return not Game.is_busy()


func _unhandled_input(e: InputEvent) -> void :
	var battle_pause := Battle.in_battle and e.is_action_pressed("pause")
	if not is_open and e.is_action_pressed("pk_pause") and Game.show_night_path(true):
		get_viewport().set_input_as_handled()
		return
	if is_open and _list.active and Battle.in_battle and (battle_pause or e.is_action_pressed("pk_pause")):
		get_viewport().set_input_as_handled()
		close()
		return
	if not is_open and (e.is_action_pressed("pk_pause") or battle_pause) and can_open():
		get_viewport().set_input_as_handled()
		open()
		return
	if is_open and _list.active and _showcase != null and _showcase.visible and Game.party.size() > 1:
		if e.is_action_pressed("pk_left", true):
			_step_showcase(-1)
			get_viewport().set_input_as_handled()
		elif e.is_action_pressed("pk_right", true):
			_step_showcase(1)
			get_viewport().set_input_as_handled()


func open() -> void :
	if Battle.in_battle and not Battle.can_pause_menu():
		return
	is_open = true
	Game.menu_open = true
	var p: = Game.get_player()
	if p:
		p.controls_enabled = false
	if Game.daily_build and not Battle.in_battle:

		_win.visible = false
		visible = true
		_options.closed.connect(close, CONNECT_ONE_SHOT)
		_options.open()
		return
	var items: Array = []
	if Battle.in_battle:
		if Battle.online or Battle.online_guest:
			items = _online_items()
		else:
			Battle.set_paused(true)
			items = _battle_items()
	else:
		if Game.flags.get("has_pokedex", false):
			items.append({"id": "pokedex", "label": "POKÉDEX"})
		if Game.item_count("town_map") > 0:
			items.append({"id": "map", "label": "TOWN MAP"})
		items.append_array([
			{"id": "pokemon", "label": "POKÉMON", "disabled": Game.party.is_empty()},
			{"id": "bag", "label": "BAG"}, 

			{"id": "picnic", "label": "START PICNIC", "disabled": not _can_picnic()}, 
			{"id": "trainer", "label": Game.state.player_name, "literal": true},
			{"id": "save", "label": "SAVE PROGRESS", "disabled": not SaveGame.enabled},
		])
		if OS.has_feature("web"):
			var collection_label := "Renaiss 收藏伙伴" if TranslationServer.get_locale() == "zh_CN" else "RENAISS COLLECTION"
			items.append({"id":"collection","label":collection_label,"disabled":not SaveGame.enabled or Game.daily_build or BattleTower.story_state != null})
			items.append({"id": "wallet", "label": "WALLET"})
		items.append_array([
			{"id": "options", "label": "OPTIONS"}, 

			{"id": "online", "label": "ONLINE", "disabled": not SaveGame.enabled}, 
			{"id": "title", "label": "TITLE"}, 
		])
	_list.set_items(items)
	_card.visible = false
	_win.visible = true
	_win.modulate.a = 1.0
	_place()
	visible = true
	_showcase_idx = 0
	_sync_showcase_visibility(true)
	UiKit.sfx("menu_open")
	if not Battle.in_battle and Touch.visible:
		_fit_menu()
	else:
		UiKit.pop_in(_win)
		if _showcase != null and _showcase.visible:
			UiKit.pop_in(_showcase)
	_list.active = true


func close(restore_controls: = true) -> void :
	if not is_open:
		return
	is_open = false
	_from_watch = false
	Battle.set_paused(false)
	_watching = null
	_list.active = false
	_card.active = false
	_card.visible = false
	if _scrim != null:
		_scrim.visible = false
	if _footer_pill != null:
		_footer_pill.visible = false
	if _showcase != null:
		_showcase.visible = false
	visible = false
	UiKit.sfx("menu_close")
	Game.menu_open = false
	var p: = Game.get_player()


	if restore_controls and p and not Game.cutscene and not Battle.in_battle:
		p.controls_enabled = true


func _on_chosen(id: String) -> void :
	var menu_of: = {"pokedex": "dex", "pokemon": "party", "bag": "bag", 
		"trainer": "trainer_card", "save": "save", "options": "options"}
	if menu_of.has(id):
		Analytics.track("menu_opened", {"menu": menu_of[id]})
	match id:
		"abandon_challenge":
			_list.active = false
			if await _dialog.ask_yes_no("", "Abandon this challenge? This attempt will not enter the leaderboard."):
				close(false)
				Battle.end_battle("aborted")
			else:
				_list.active = true
		"ally_mode":
			Battle.cycle_ally_mode()
			_list.set_items(_battle_items())
		"control_other":
			Battle.swap_control()
			close()
		"run":
			await _run()
		"forfeit":
			await _forfeit()
		"resume":
			close()
		"pokedex":
			_open_sub("pokedex", Game.get_hud().open_pokedex)
		"map":
			_open_map()
		"pokemon":
			_open_sub("pokemon", Game.get_hud().open_party)
		"bag":
			_open_sub("bag", Game.get_hud().open_bag)
		"picnic":
			_start_picnic()
		"trainer":
			_list.active = false
			_win.visible = false
			_sync_showcase_visibility()
			_card.open_card()
		"collection":
			_list.active = false
			_win.hide()
			_sync_showcase_visibility()
			var partners := preload("res://scripts/collection/partners.gd")
			var card := await partners.choose(self, _dialog, Game.state.flags.get("collection_memories", {}))
			if not card.is_empty():
				await _dialog.say("Renaiss", [await partners.live_claim(card, _dialog)])
			_win.show()
			_list.active = true
			_sync_showcase_visibility(true)
		"wallet":
			_list.active = false
			_win.hide()
			_sync_showcase_visibility()
			await preload("res://scripts/ui/wallet_assets.gd").show_assets(self)
			_win.show()
			_list.active = true
			_sync_showcase_visibility(true)
		"save":
			await _save()
		"online":
			_open_club()
		"options":
			_list.active = false
			_options.open()
			_sync_showcase_visibility()
		"title":
			_list.active = false
			if await _dialog.ask_yes_no("", "Save progress and return to the title screen?"):
				if not SaveGame.save_on_exit():
					await _dialog.say("", ["The game could not be saved."])
					_list.active = true
					return
				close(false)
				SaveGame.enabled = false
				FrontEnd.boot_to_menu = true
				Transitions.go_to(BOOT, "", true)
			else:
				_list.active = true



func _on_reset_confirmed(home: bool) -> void :
	_options.visible = false
	close(false)
	Game.reset_position(home)



func _can_picnic() -> bool:
	if get_tree().get_first_node_in_group("picnic") != null:
		return false
	var p: = Game.get_player()
	if p == null:
		return false

	if Game._indoors(p):
		return false
	for mon in Game.party:
		if mon.hp > 0:
			return Game.surface_at(p.global_position.x, p.global_position.z) == Water.Surface.GROUND
	return false



func _start_picnic() -> void :
	var p: = Game.get_player()
	if p == null:
		return
	close()
	var pic: = PicnicScript.new()
	p.get_parent().add_child(pic)
	pic.begin(p)
	Game.picnic_breeder_xp()


func _ally_role_name() -> String:
	var a: = Battle.ai_ally()
	return String(a.combat.role).to_upper() if a else "-"



func _battle_items() -> Array:
	if Battle.challenge:
		return [{"id": "resume", "label": "RESUME"}, {"id": "abandon_challenge", "label": "ABANDON CHALLENGE"}]
	var items: Array = [{"id": "resume", "label": "RESUME"}]
	if Battle.ai_ally() != null:
		items.append({"id": "ally_mode", "label": "ALLY ROLE: %s" % _ally_role_name()})
	if Battle.allies.size() >= 2:
		items.append({"id": "control_other", "label": "CONTROL OTHER FIGHTER"})
	if Battle.trainer_battle.is_empty():
		items.append({"id": "run", "label": "RUN", "disabled": not Battle.can_flee()})
	return items



func _run() -> void :
	if not Battle.can_flee():
		return
	if not Battle.trainer_battle.is_empty():
		Game._msg("No! There's no running from a trainer battle!", 1.5)
		return
	close(false)
	Battle.flee()



func _online_items() -> Array:
	return [{"id": "forfeit", "label": "FORFEIT"}, {"id": "resume", "label": "BACK"}]



func _forfeit() -> void :
	_list.active = false
	if await _dialog.ask_yes_no("", "Forfeit the battle?"):
		var ob: = get_tree().get_first_node_in_group("online_battle")
		if ob != null and ob.has_method("forfeit"):
			ob.forfeit()
		close(false)
	else:
		_list.active = true


const Cloud := preload("res://scripts/state/cloud_saves.gd")

func _save() -> void :
	if not SaveGame.enabled:
		return
	if not SaveGame.save_now():
		Game.get_hud().show_toast("The game could not be saved.")
		return
	close()
	var hud = Game.get_hud()
	hud.show_toast("Saved on this device.")
	if Cloud.account.is_empty():
		return
	var slot := SaveGame.slot
	Cloud.set_option("last_slot", slot)
	if not Cloud.automatic():
		return
	if not Cloud.enqueue(slot, SaveGame.peek_slot(slot)):
		hud.show_toast("Saved locally. Could not queue cloud backup.")
		return
	if not Cloud.local_only():
		hud.show_toast("Saved locally. Cloud backup pending.")
	var result := await Cloud.flush(slot)
	if is_instance_valid(hud):
		if result == 200:
			hud.show_toast(Cloud.completed_notice(), 4)
		elif result not in [0, 202, 503]:
			hud.show_toast(Cloud.error_text(result), 4)


func _open_sub(id: String, open_fn: Callable) -> void :
	_list.active = false
	Game.menu_open = false
	var opened: bool = open_fn.call()
	Game.menu_open = true
	if not opened:
		_list.active = true
		return
	_watching = Game.get_hud().sub_panel(id)
	if _watching == null:
		_list.active = true
	_sync_showcase_visibility()




func _open_map() -> void :
	if _map == null:
		_map = TownMapPanel.new()

		var layer: = CanvasLayer.new()
		layer.layer = 10
		Game.get_hud().add_child(layer)
		layer.add_child(_map)
		_map.travel_requested.connect(_on_map_travel)
		_map.closed.connect( func(): Game.menu_open = false)
	_list.active = false
	_win.visible = false
	_sync_showcase_visibility()
	var streamer: = get_tree().get_first_node_in_group("zone_streamer")
	var here: String = String(streamer.active) if streamer != null else ""
	if here != "":
		Game.flags["visited_" + here] = true
	_map.open(TownMapPanel.visited_from(Game.flags, _map.places), here)
	_watching = _map




func _on_map_travel(place: Dictionary) -> void :
	_watching = null
	_map.close()
	close(false)
	Transitions.go_to(Game.WORLD_SCENE, String(place.spawn), true)





func _open_club() -> void :
	_list.active = false
	_win.visible = false
	_sync_showcase_visibility()
	Game.menu_open = false
	var hud: = Game.get_hud()
	hud.open_cable_club()
	Game.menu_open = true
	var opened: Control = hud.sub_panel("club")
	if opened == null or not opened.visible:
		_win.visible = true
		_list.active = true
		return
	_watching = opened


var _fitted := false

func _fit_menu() -> void:
	var touch := not Battle.in_battle and Touch.visible
	_footer_pill.visible = _scrim.visible and not touch
	if Battle.in_battle or (not touch and size.y <= size.x):
		if _fitted:
			_fitted = false
			for panel in [_showcase, _win, _footer_pill]:
				panel.scale = Vector2.ONE
			_showcase.position = Vector2(44, size.y * 0.5 - 270)
			_footer_pill.position = Vector2(44, size.y - 24 - _footer_pill.size.y)
			_place()
		return
	_fitted = true
	# Touch has first claim on the D-pad and A/B hit targets. Keep the list
	# between them in landscape and above them in portrait, even after rotation.
	var bottom := size.y
	if touch:
		var inset := 20.0
		if size.x >= size.y:
			var left := Touch.dpad_rect(3).end.x + inset
			var right := Touch.b_rect().position.x - inset
			var gap_x := inset if _showcase.visible else 0.0
			var extent := _win.size
			if _showcase.visible:
				extent.x += _showcase.size.x
				extent.y = maxf(extent.y, _showcase.size.y)
			var factor := minf(1.25, (size.y - 2.0 * inset) / maxf(1.0, extent.y))
			factor = minf(factor, (right - left - gap_x) / extent.x)
			var x := (left + right - gap_x - extent.x * factor) * 0.5
			for panel in [_showcase, _win]:
				if panel.visible:
					_fit_panel(panel, factor, Vector2(x, (size.y - panel.size.y * factor) * 0.5))
					x += panel.size.x * factor + gap_x
			return
		bottom = minf(Touch.dpad_rect(0).position.y, Touch.a_rect().position.y)
	# Use the final translated row widths, including any extra online actions.
	var gap := bottom * 0.014
	var hints := 0.0 if touch else minf(3.2, size.x * 0.95 / maxf(1.0, _footer_pill.size.x))
	var room := bottom - gap * 4.0 - _footer_pill.size.y * hints
	var share := 0.57 if _showcase.visible else 1.0
	var menu := minf(size.x * 0.90 / maxf(1.0, _win.size.x), room * share / maxf(1.0, _win.size.y))
	var card := minf(size.x * 0.76 / _showcase.size.x, (room - _win.size.y * menu) / _showcase.size.y)
	if not _showcase.visible:
		card = 0.0
	var y := gap + (room - _win.size.y * menu - _showcase.size.y * card) * 0.5
	for panel in [_showcase, _win, _footer_pill]:
		if not panel.visible:
			continue
		var factor := card if panel == _showcase else (menu if panel == _win else hints)
		_fit_panel(panel, factor, Vector2((size.x - panel.size.x * factor) * 0.5, y))
		y += panel.size.y * factor + gap

func _fit_panel(panel: Control, factor: float, at: Vector2) -> void:
	panel.oversampling_with_scale = Control.OVERSAMPLING_WITH_SCALE_ENABLED
	panel.pivot_offset = Vector2.ZERO
	panel.scale = Vector2.ONE * factor
	panel.position = at

func _process(_delta: float) -> void :
	if is_open and _win.visible:
		_fit_menu()
	if _watching != null and not _watching.visible:
		_rearm()
	if _showcase != null:
		var want := _showcase_should_show()
		var want_chrome := _scrim_should_show()
		if _showcase.visible != want or (_scrim != null and _scrim.visible != want_chrome):
			_sync_showcase_visibility(want or want_chrome)


func _showcase_should_show() -> bool:
	return (is_open
		and visible
		and _win != null and _win.visible
		and not Battle.in_battle
		and not Game.party.is_empty()
		and (_card == null or not _card.visible)
		and (_options == null or not _options.visible)
		and _watching == null)


func _scrim_should_show() -> bool:
	return (is_open
		and visible
		and _win != null and _win.visible
		and (_card == null or not _card.visible)
		and (_options == null or not _options.visible)
		and _watching == null)


func _refresh_footer_hints() -> void:
	if _footer_hints == null:
		return
	var hints: Array = [
		[["pk_up", "pk_down"], "MOVE"],
		["pk_ok", "CONFIRM"],
		["pk_back", "BACK"],
	]
	if Battle.in_battle and _list.items.size() == 1:
		hints = [["pk_ok", "RESUME"]]
	elif not Battle.in_battle and Game.party.size() > 1:
		hints.insert(1, [["pk_left", "pk_right"], "PARTY"])
	_footer_hints.set_hints(hints)


func _sync_showcase_visibility(refresh_model: = false) -> void:
	var show_chrome := _scrim_should_show()
	if _scrim != null:
		_scrim.visible = show_chrome
	if _footer_pill != null:
		_footer_pill.visible = show_chrome and (Battle.in_battle or not Touch.visible)
		if show_chrome and refresh_model:
			_refresh_footer_hints()
	if _showcase == null:
		return
	var show_it := _showcase_should_show()
	_showcase.visible = show_it
	if show_it and refresh_model:
		_showcase_idx = clampi(_showcase_idx, 0, maxi(Game.party.size() - 1, 0))
		_showcase.show_party_index(_showcase_idx)


func _set_showcase_index(idx: int) -> void:
	if Game.party.is_empty():
		return
	var clamped := clampi(idx, 0, Game.party.size() - 1)
	if clamped == _showcase_idx:
		return
	_showcase_idx = clamped
	UiKit.sfx("cursor")
	if _showcase != null:
		_showcase.show_party_index(_showcase_idx)


func _step_showcase(delta: int) -> void:
	var n := Game.party.size()
	if n <= 1:
		return
	_showcase_idx = posmod(_showcase_idx + delta, n)
	UiKit.sfx("cursor")
	if _showcase != null:
		_showcase.show_party_index(_showcase_idx)






func _style_resume_hint(child: Node) -> void:
	# PkHintBar rebuilds its key and translated label on device changes.
	if not _compact_resume or not child is Control:
		return
	child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	child.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if child is Label:
		child.add_theme_font_size_override("font_size", UiKit.SIZE_BODY - 2)
		child.add_theme_color_override("font_color", UiKit.WHITE)


func _place_resume() -> void:
	# Keep the real menu row as the hit target. Its shortcut and caption share
	# the same centre, including the 12 px title inset added by PkWindow.
	_win.title = "PAUSE"
	_win.custom_minimum_size.x = 280
	_win.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_win.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_win.grow_vertical = Control.GROW_DIRECTION_BOTH
	_list._rows[0].custom_minimum_size.y = 60
	_list._labels[0].hide()
	_footer_pill.self_modulate.a = 0.0
	_footer_pill.z_index = 1
	_footer_pill.set_anchors_preset(Control.PRESET_CENTER)
	_footer_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_footer_pill.grow_vertical = Control.GROW_DIRECTION_BOTH
	_footer_pill.offset_left = 6
	_footer_pill.offset_right = 6
	_footer_pill.offset_top = 6
	_footer_pill.offset_bottom = 6


func _place() -> void :
	var single := Battle.in_battle and _list.items.size() == 1 and _list.selected_id() == "resume"
	if _compact_resume and not single:
		_win.title = ""
		_win.custom_minimum_size.x = 260
		_win.grow_vertical = Control.GROW_DIRECTION_END
		_footer_pill.self_modulate.a = 1.0
		_footer_pill.z_index = 0
		_footer_pill.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		_footer_pill.grow_horizontal = Control.GROW_DIRECTION_END
		_footer_pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_footer_pill.offset_left = 44
		_footer_pill.offset_right = 44
		_footer_pill.offset_top = -24
		_footer_pill.offset_bottom = -24
	_compact_resume = single
	if single:
		_place_resume()
		return
	if Battle.in_battle:
		var top: = 24.0
		var t: = get_node_or_null("/root/Touch")
		if t != null and t.visible and t.has_method("pause_rect"):
			top = t.pause_rect().end.y + 12.0
		var p: = get_parent()
		var log: Control = p.get("battle_log") if p != null else null
		if log != null and log.visible:
			top = maxf(top, log.position.y + log.size.y + 10.0)
		_win.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_win.anchor_left = 0.5
		_win.anchor_right = 0.5
		_win.anchor_top = 0.0
		_win.anchor_bottom = 0.0
		_win.offset_left = - _win.custom_minimum_size.x * 0.5
		_win.offset_right = _win.custom_minimum_size.x * 0.5
		_win.offset_top = top
		_win.offset_bottom = top
		return
	_win.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_win.anchor_left = 1.0
	_win.anchor_right = 1.0
	_win.anchor_top = 0.0
	_win.anchor_bottom = 0.0
	_win.offset_left = -290.0
	_win.offset_right = -24.0
	_win.offset_top = 24.0
	_win.offset_bottom = 24.0




func _rearm() -> void :
	var panel: = _watching
	if panel == null or panel.visible or not is_open:
		return
	_watching = null



	if panel.has_method("battle_started") and bool(panel.battle_started()):
		Game.menu_open = false
		is_open = false
		visible = false
		return
	if Game.menu_open:
		is_open = false
		_from_watch = false
		visible = false
		return
	if _from_watch:
		close()
		return
	Game.menu_open = true
	_win.visible = true
	var p: = Game.get_player()
	if p:
		p.controls_enabled = false
	_list.active = true
	_sync_showcase_visibility(true)
