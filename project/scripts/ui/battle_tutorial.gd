extends CanvasLayer













signal card_shown(id: String)
signal card_closed(id: String)

const Spotlight: = preload("res://scripts/ui/kit/pk_spotlight.gd")
const Dex: = preload("res://scripts/dex.gd")


const CARD_IDS: = ["start", "cooldown", "dodge", "stat", "stamina", "hp", 
	"catch_weaken", "catch_status", "catch_throw"]





const LESSON: = ["intro", "your_hp", "foe_hp", "moves", "stat", "attack"]
const LESSON_LIVE: = ["moves", "stat", "attack"]

const STAT_HOLD: = 3.5

const GRID_HOLD: = 1.6


const MIN_SHOW: = 0.35

const AUTO_DISMISS: = 1.0

const TITLES: = {
	"start": "Real-time battles", 
	"cooldown": "Stamina & cooldowns", 
	"dodge": "Dodge!", 
	"stat": "Stat changes", 
	"stamina": "Low stamina", 
	"hp": "Low HP", 
	"catch_weaken": "Weaken it first", 
	"catch_status": "Status helps", 
	"catch_throw": "Throw the ball", 
}
const BODIES: = {
	"start": "Battles happen in real time! Keep moving and use %s to choose a move.",
	"cooldown": "Every move spends stamina (the bright part of the PP bar), then cools down: its button stays dark until it's ready. After any move, all your moves rest for a moment, so you can't fire two at once. Spend too much and your Pokémon staggers!", 
	"dodge": "Press %s while moving to dodge. You get brief protection at the cost of one fifth of your stamina.",
	"stat": "▼ chips under the HP bar show lowered stats, ▲ raised ones. They reset when the battle ends.", 
	"stamina": "Your stamina is almost gone. Hold off for a moment and it refills by itself. Every dodge costs a fifth of it.", 
	"hp": "Your Pokémon is hurt! Hold %s and press the slot key to use a Potion from a quick slot.",
	"catch_weaken": "A Pokémon at full health breaks out of the ball. Knock its HP into the yellow or red — but don't make it faint!", 
	"catch_status": "A sleeping or paralysed Pokémon is much easier to catch. Moves like Sleep Powder or Thunder Wave are a trainer's best friends.", 
	"catch_throw": "Hold %s and press the slot key to throw a ball. Better balls improve your odds!",
}

const TOUCH_BODIES: = {
	"start": "Battles happen in real time! Drag the stick to move your Pokémon and keep your distance.\nTap a move button to use a move.", 
	"dodge": "Incoming! Tap the Dodge button while moving to dodge with brief protection. It costs a fifth of your stamina, so save it for the hits that matter.", 
	"hp": "Your Pokémon is hurt! Tap Items to open the quick slots, then tap the Potion to heal mid-battle.", 
	"catch_throw": "Pick a ball in a quick slot and tap it to throw. Better balls, better odds!", 
}


var shown: Array = []

var shown_at: Dictionary = {}

var _current: = ""
var _queue: Array = []
var _delays: = {}
var _elapsed: = 0.0
var _released: = false
var _active: = false
var _t0: = 0
var _open_ms: = 0
var _stat_name: = "a move"
var _moves: Node
var _dim: ColorRect
var _panel: PanelContainer
var _title: Label
var _body: Label
var _hint: Label



var _lesson: = -1
var _lesson_t: = 0.0
var _status_slot: = -1
var _wait_effect := -1.
var _before_stage := 0
var _attack_slot: = -1
var _lesson_done: = false
var _spot: Control
var _bubble: Control
var _bubble_body: Label
var _bubble_hint: Label

var _arrow: Label
var _arrow_at: = Vector2.ZERO
var _arrow_on: = false


func _ready() -> void :
	add_to_group("battle_tutorial")
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 60
	_t0 = Time.get_ticks_msec()
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.35)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.visible = false
	add_child(_dim)
	_panel = PkWindow.new()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = -400
	_panel.offset_right = 400
	_panel.offset_top = -190
	_panel.offset_bottom = -40
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	add_child(_panel)
	var v: = VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_panel.add_child(v)
	_title = Label.new()
	_title.theme_type_variation = "HeaderLabel"
	_title.add_theme_color_override("font_color", UiKit.BLUE)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_title)
	_body = Label.new()
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size = Vector2(0, 62)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_color_override("font_color", UiKit.INK)
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_body)
	var hint: = Label.new()
	hint.theme_type_variation = "SmallLabel"
	hint.text = _dismiss_hint()
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.add_theme_color_override("font_color", UiKit.DIM)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(hint)
	_hint = hint
	_moves = get_node_or_null("/root/Moves")
	if _moves:
		_moves.move_used.connect(_on_move_used)
		_moves.hit_landed.connect(_on_hit_landed)
	Game.battle_started.connect(_on_battle_started)
	Game.battle_ended.connect(_on_battle_ended)
	_build_lesson_ui()




func _build_lesson_ui() -> void :
	_spot = Spotlight.new()
	add_child(_spot)
	_bubble = preload("res://scripts/coast/lesson_panel.gd").new()
	_bubble.visible = false
	add_child(_bubble)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation",6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble.add_child(v)
	_bubble_body = Label.new()
	_bubble_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bubble_body.add_theme_font_size_override("font_size",21)
	_bubble_body.add_theme_color_override("font_color",Color("fff6df"))
	_bubble_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_bubble_body)
	_bubble_hint = Label.new()
	_bubble_hint.theme_type_variation = "SmallLabel"
	_bubble_hint.text = _dismiss_hint()
	_bubble_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_bubble_hint.add_theme_font_size_override("font_size",16)
	_bubble_hint.add_theme_color_override("font_color",Color("92ead8"))
	_bubble_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_bubble_hint)

	_arrow = Label.new()
	_arrow.text = "▼"
	_arrow.add_theme_font_size_override("font_size", 44)
	_arrow.add_theme_color_override("font_color", UiKit.AMBER)
	_arrow.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.0, 0.9))
	_arrow.add_theme_constant_override("outline_size", 8)
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow.visible = false
	add_child(_arrow)


func _exit_tree() -> void :
	if _moves:
		if _moves.move_used.is_connected(_on_move_used):
			_moves.move_used.disconnect(_on_move_used)
		if _moves.hit_landed.is_connected(_on_hit_landed):
			_moves.hit_landed.disconnect(_on_hit_landed)
	if Game.battle_started.is_connected(_on_battle_started):
		Game.battle_started.disconnect(_on_battle_started)
	if Game.battle_ended.is_connected(_on_battle_ended):
		Game.battle_ended.disconnect(_on_battle_ended)
	var t: = get_tree()
	if t and t.paused:
		t.paused = false





func show_card(id: String, force: = false) -> void :
	if not BODIES.has(id):
		return
	if _current == id or _queue.has(id):
		return
	if not force and _seen(id):
		return
	_delays.erase(id)
	if _current == "":
		_show(id)
	else:
		_queue.append(id)


func is_showing() -> bool:
	return _current != ""




func waiting_for_dismiss() -> bool:
	if _current != "":
		return true
	if _lesson >= 0:
		return not (String(LESSON[_lesson]) in LESSON_LIVE)
	return false



func show_cards(ids: Array) -> void :
	for id in ids:
		show_card(id, true)
	while _current != "" or not _queue.is_empty() or not _delays.is_empty():
		await get_tree().process_frame




func _on_battle_started(_fighter: Node, _wild: Node) -> void :
	_active = true
	_t0 = Time.get_ticks_msec()
	shown.clear()
	shown_at.clear()
	_queue.clear()
	_delays.clear()
	if _should_teach():
		_start_lesson()
		return
	_trigger("start", 1.3)


func _on_battle_ended(_result: String) -> void :
	_active = false
	_current = ""
	_lesson = -1
	_queue.clear()
	_delays.clear()
	_dim.visible = false
	_panel.visible = false
	if _spot:
		_spot.clear()
	if _bubble:
		_bubble.visible = false
	if _arrow:
		_arrow.visible = false
		_arrow_on = false
	Battle.clear_tut_lock()
	if get_tree().paused:
		get_tree().paused = false
	queue_free()


func _on_move_used(user: Node, move: Dictionary) -> void :
	if _lesson >= 0:


		var step: = String(LESSON[_lesson])
		if step == "moves" and is_instance_valid(Battle.partner) and user == Battle.partner\
		and _is_move(move, _status_slot):
			# The move signal is emitted on cast. A chip doesn't exist until
			# the effect reaches its target and the HUD draws the new value.
			_wait_effect = 0.
		return
	if not _active:
		return
	if is_instance_valid(Battle.partner) and user == Battle.partner:
		_trigger("cooldown", 0.8)
	elif is_instance_valid(Battle.wild) and user == Battle.wild:
		if float(move.get("power", 0)) > 0.0:
			_trigger("dodge")
		elif String(move.get("category", "")) == "status" and not _seen("stat"):
			_stat_name = String(move.get("name", "a move"))
			_trigger("stat")


func _on_hit_landed(user: Node, target: Node, _info: Dictionary) -> void :
	if _lesson >= 0:
		if String(LESSON[_lesson]) == "attack" and is_instance_valid(Battle.partner) and user == Battle.partner:
			_lesson_next()
		return
	if _active and is_instance_valid(Battle.partner) and target == Battle.partner:
		_trigger("dodge")



func _trigger(id: String, delay: = 0.0) -> void :
	if not Settings.battle_tips:
		return
	if _lesson_done and not id.begins_with("catch"):
		return
	if not BODIES.has(id) or _seen(id):
		return
	if id != "start" and _delays.has("start"):
		delay = maxf(delay, float(_delays["start"]) + 0.01)
	if delay <= 0.0:
		show_card(id)
	else:
		_delays[id] = delay


func _seen(id: String) -> bool:
	return bool(Game.flags.get("tut_" + id, false)) or shown.has(id) or _current == id or _queue.has(id) or _delays.has(id)




func _show(id: String) -> void :
	_current = id
	_elapsed = 0.0
	_released = false
	_open_ms = Time.get_ticks_msec()
	shown.append(id)
	shown_at[id] = maxf(0.0, (Time.get_ticks_msec() - _t0) / 1000.0)
	Game.flags["tut_" + id] = true
	_title.text = LocalLanguage.text(String(TITLES.get(id, "")))
	_body.text = _body_for(id)
	if _hint:
		_hint.text = _dismiss_hint()
	_dim.visible = true
	_panel.visible = true
	get_tree().paused = true
	print("[tutorial] ", id)
	card_shown.emit(id)


func _close() -> void :
	var id: = _current
	_current = ""
	_elapsed = 0.0
	_released = false
	_dim.visible = false
	_panel.visible = false
	Analytics.track("tutorial_card", {"id": id, "seconds_open": (Time.get_ticks_msec() - _open_ms) / 1000.0})
	card_closed.emit(id)
	if not _queue.is_empty():
		_show(_queue.pop_front())
	else:
		get_tree().paused = false


func _body_for(id: String) -> String:
	var body := LocalLanguage.text(String(BODIES.get(id, "")))
	if Controls.is_touch() and TOUCH_BODIES.has(id):
		return LocalLanguage.text(TOUCH_BODIES[id])
	match id:
		"start":
			return body % " / ".join([_move_key(0), _move_key(1), _move_key(2), _move_key(3)])
		"dodge":
			return body % Controls.key_label("sprint")
		"stat":
			var sp: String = Battle.wild.species if is_instance_valid(Battle.wild) else "The foe"
			return LocalLanguage.text("%s used %s!") % [LocalLanguage.text(sp), LocalLanguage.text(_stat_name)] + "\n" + body
		"hp":
			var q: Array = Game.quick_slots
			if Game.item_count("potion") > 0 and not q.is_empty() and String(q[0]) == "potion":
				return LocalLanguage.text("Hold %s and press %s to use a Potion. Items share a short cooldown.") % [Controls.key_label("items_page"), _move_key(0)]
			return body % Controls.key_label("items_page")
		"catch_throw":
			return body % Controls.key_label("items_page")
	return body


func _process(delta: float) -> void :
	if _lesson >= 0:
		_process_lesson(delta)
		return
	for id in _delays.keys():
		_delays[id] = float(_delays[id]) - delta
		if float(_delays[id]) <= 0.0:
			_delays.erase(id)
			show_card(id)
	if _current != "":
		_elapsed += delta
		if _released:
			if not _dismiss_held():
				_close()
		elif _elapsed >= MIN_SHOW and (_dismiss_pressed() or (Debug.auto_dialog and _elapsed >= AUTO_DISMISS)):
			_released = true
		return

	if get_tree().paused or not _active or not Battle.in_battle or not is_instance_valid(Battle.partner):
		return
	var p = Battle.partner
	if p.pp_max > 0.0 and float(p.stamina) < 0.3 * float(p.pp_max):
		_trigger("stamina")
	if p.max_hp > 0 and int(p.hp) < 0.5 * float(p.max_hp):
		_trigger("hp")


func _dismiss_pressed() -> bool:
	return Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("confirm") or Input.is_action_just_pressed("ui_accept")



func _dismiss_hint() -> String:
	if Controls.is_touch():
		return LocalLanguage.text("Tap A to continue")
	return LocalLanguage.text("[%s] OK") % Controls.key_label("confirm")






func _should_teach() -> bool:
	if not Settings.battle_tips or Debug.auto_dialog:
		return false
	var story: = get_node_or_null("/root/Story")
	if story != null and bool(story.debug_autoplay):
		return false
	if bool(Game.flags.get("tut_battle_lesson", false)) or bool(Game.flags.get("rival_battle_done", false)):
		return false
	return String(Battle.trainer_battle.get("class", "")) == "rival"


func _start_lesson() -> void :
	Game.flags["tut_battle_lesson"] = true
	Game.flags["tut_start"] = true
	_pick_lesson_moves()
	print("[tutorial] lesson start (status slot %d, attack slot %d)" % [_status_slot, _attack_slot])
	_lesson = 0
	_enter_lesson()




func _pick_lesson_moves() -> void :
	_status_slot = -1
	_attack_slot = -1
	if not is_instance_valid(Battle.partner):
		return
	var ids: Array = Battle.partner.moves
	for k in mini(ids.size(), 4):
		var mv: = Dex.move(String(ids[k]))
		if _status_slot < 0 and String(mv.get("category", "")) == "status" and int(mv.get("stages", 0)) < 0:
			_status_slot = k
		elif _attack_slot < 0 and float(mv.get("power", 0.0)) > 0.0:
			_attack_slot = k
	if _status_slot < 0:
		_status_slot = _attack_slot
	if _attack_slot < 0:
		_attack_slot = _status_slot








func _enter_lesson() -> void :
	var step: = String(LESSON[_lesson])
	var live: = step in LESSON_LIVE
	_lesson_t = 0.0
	_elapsed = 0.0
	_released = false
	get_tree().paused = false
	Battle.clear_tut_lock()
	Battle.tut_locked = true
	Battle.tut_hold_foe = true
	_wait_effect = -1.
	if step == "moves":
		Battle.tut_move = _status_slot
		if is_instance_valid(Battle.wild):
			_before_stage = int(Battle.wild.stages.get(_move_def(_status_slot).get("stat",""),0))
	elif step == "attack":
		Battle.tut_move = _attack_slot
		Battle.tut_walk = true
	_dim.visible = false
	_panel.visible = false
	var target: = _lesson_target(step)
	if step == "attack":
		_spot.clear()
	else:
		_spot.target(target)
	_set_arrow(step)
	_bubble_body.text = _lesson_line(step)
	_bubble_hint.text = _dismiss_hint()
	_bubble_hint.visible = not live
	_bubble.open(_lesson,LESSON.size())
	_bubble.visible = true
	_place_bubble(target)
	# After labels wrap, use the final size to avoid covering either fighter.
	_reflow.call_deferred(_lesson)
	print("[tutorial] lesson ", step)
	card_shown.emit("lesson_" + step)


func _lesson_next() -> void :
	_lesson += 1
	if _lesson >= LESSON.size():
		_end_lesson()
	else:
		_enter_lesson()



func _end_lesson() -> void :
	_lesson = -1
	_lesson_done = true
	_spot.clear()
	_bubble.visible = false
	_arrow.visible = false
	_arrow_on = false
	if get_tree().paused:
		get_tree().paused = false
	Battle.clear_tut_lock()
	print("[tutorial] lesson done")
	card_closed.emit("lesson")


func _process_lesson(delta: float) -> void :
	_lesson_t += delta
	_elapsed += delta
	_process_arrow()
	var step: = String(LESSON[_lesson])
	if step == "attack":
		return
	if step == "moves":


		if _wait_effect >= 0.:
			_wait_effect += delta
			var stat := str(_move_def(_status_slot).get("stat",""))
			var lowered: bool = is_instance_valid(Battle.wild) and int(Battle.wild.stages.get(stat,0)) < _before_stage
			if lowered and (_lesson_target("stat").has_area() or DisplayServer.get_name()=="headless"):
				_lesson_next()
			elif _wait_effect>2.4:
				# No drop (immunity, substituted moves, interrupted cast).
				# Don't announce a result that didn't happen or lock the player.
				_lesson=LESSON.find("attack")
				_enter_lesson()
			return
		if _lesson_t >= GRID_HOLD:
			var one: = _lesson_target("moves_one")
			if one.size.x > 0.0:
				_spot.target(one)
		return
	if step == "stat":


		var chips: = _lesson_target("stat")
		if chips.size.x > 0.0:
			_spot.target(chips)
	var done: = _lesson_t >= STAT_HOLD if step == "stat" else (_elapsed >= MIN_SHOW and _dismiss_pressed())
	if done or (Debug.auto_dialog and _lesson_t >= AUTO_DISMISS):
		_lesson_next()




func _lesson_target(step: String) -> Rect2:
	var hud: = Dialogue.hud()
	if hud == null or hud.battle_hud == null:
		return Rect2()
	var bh = hud.battle_hud
	match step:
		"your_hp":
			return bh.card_rect("you")
		"foe_hp":
			return bh.card_rect("foe")
		"moves":
			return bh.moves_rect()
		"moves_one":
			return bh.move_rect(_status_slot)
		"stat":
			return bh.foe_chips_rect()
		"attack":
			return bh.move_rect(_attack_slot)
	return Rect2()




func _set_arrow(step: String) -> void :
	var slot: = -1
	if step == "moves":
		slot = _status_slot
	elif step == "attack":
		slot = _attack_slot
	var r: = _move_button_rect(slot)
	if r.size.x <= 0.0:
		_arrow_on = false
		_arrow.visible = false
		return
	_arrow_on = true
	_arrow.visible = true
	_arrow_at = Vector2(r.get_center().x, r.position.y - 4.0)


func _move_button_rect(slot: int) -> Rect2:
	var hud: = Dialogue.hud()
	if hud == null or hud.battle_hud == null or slot < 0:
		return Rect2()
	return hud.battle_hud.move_rect(slot)



func _process_arrow() -> void :
	if not _arrow_on:
		return
	_arrow.reset_size()
	var m: = _arrow.get_combined_minimum_size()
	var bob: = sin(Time.get_ticks_msec() / 1000.0 * TAU * 1.1) * 4.0
	_arrow.position = Vector2(_arrow_at.x - m.x * 0.5, _arrow_at.y - m.y + bob)




func _lesson_line(step: String) -> String:
	match step:
		"intro":
			return LocalLanguage.text("Battles here happen in real time. You control how your Pokémon moves and when it attacks.")
		"your_hp":
			return LocalLanguage.text("This bar shows your Pokémon’s HP. If it runs out, your Pokémon faints.")
		"foe_hp":
			return LocalLanguage.text("This is your opponent’s HP. Bring it down to zero to win.")
		"moves":
			if _status_slot < 0:
				return LocalLanguage.text("Choose a move from the four slots below.")
			var move := _move_name(_status_slot)
			var prompt := LocalLanguage.text("Tap %s.") % move if Controls.is_touch() else LocalLanguage.text("Press %s to use %s.") % [_move_key(_status_slot), move]
			return prompt + " " + _stat_line(_status_slot)
		"stat":
			return LocalLanguage.text("See the ▼? Your opponent’s %s has dropped.") % _stat_word(_status_slot)
		"attack":
			if _attack_slot < 0:
				return LocalLanguage.text("Now hit it!")
			if Controls.is_touch():
				return LocalLanguage.text("Move closer, then tap %s to attack.") % _move_name(_attack_slot)
			return LocalLanguage.text("Move closer, then press %s to use %s.") % [_move_key(_attack_slot), _move_name(_attack_slot)]
	return ""


func _move_def(slot: int) -> Dictionary:
	if not is_instance_valid(Battle.partner) or slot < 0 or slot >= Battle.partner.moves.size():
		return {}
	return Dex.move(String(Battle.partner.moves[slot]))


func _move_name(slot: int) -> String:
	var mv: = _move_def(slot)
	return LocalLanguage.text(String(mv.get("name", "your move")))



func _stat_line(slot: int) -> String:
	var w: = _stat_word(slot)
	return LocalLanguage.text("It lowers your opponent’s %s.") % w if w != "" else LocalLanguage.text("It weakens your opponent.")


func _stat_word(slot: int) -> String:
	match String(_move_def(slot).get("stat", "")):
		"atk":
			return LocalLanguage.text("Attack")
		"def":
			return LocalLanguage.text("Defense")
		"spa":
			return LocalLanguage.text("Sp. Atk")
		"spd":
			return LocalLanguage.text("Sp. Def")
		"spe":
			return LocalLanguage.text("Speed")
	return ""


func _move_key(slot: int) -> String:
	if slot < 0 or slot >= 4:
		return "?"
	return Controls.key_label("move_%d" % (slot + 1))



func _is_move(move: Dictionary, slot: int) -> bool:
	var want: = _move_def(slot)
	if want.is_empty():
		return false
	var a: = String(move.get("id", move.get("name", "")))
	var b: = String(want.get("id", want.get("name", "")))
	return a != "" and a == b




func _reflow(page:int) -> void:
	if page==_lesson and page>=0 and _bubble.visible:
		_place_bubble(_lesson_target(LESSON[page]))

func _place_bubble(rect: Rect2) -> void:
	var screen := get_viewport().get_visible_rect().size
	var width := minf(476.,maxf(254.,screen.x-36.))
	_bubble_body.custom_minimum_size.x = width-127.
	_bubble.reset_size()
	var limit := _bubble.get_combined_minimum_size()
	_bubble.size = Vector2(maxf(limit.x,width),limit.y)
	var half := _bubble.size*.5
	var center := Vector2(screen.x*.5,half.y+77.)
	var fixed: Array[Rect2] = []
	if rect.has_area():
		fixed.append(rect.grow(18.))
		if _arrow_on:
			fixed.append(Rect2(_arrow_at-Vector2(32.,72.),Vector2(64.,84.)))
		if rect.position.y < screen.y*.6:
			center.x = lerpf(center.x,rect.get_center().x,.43)
		else:
			center=Vector2(rect.get_center().x,rect.position.y-half.y-86.)
	var layout := get_tree().get_first_node_in_group("battle_plate_layout")
	if is_instance_valid(layout):
		center=layout.clear_callout(center,half.x+16.,half.y+9.,false,fixed)
	_bubble.position=(center-half).round()

func _dismiss_held() -> bool:
	return Input.is_action_pressed("interact") or Input.is_action_pressed("confirm") or Input.is_action_pressed("ui_accept")
