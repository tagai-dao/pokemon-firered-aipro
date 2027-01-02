extends SceneTree
## HOME="$(mktemp -d)" godot --headless --fixed-fps 60 --path project --script ../verification/battle_pause.gd
## Auto-advance dialogue only. Drive the pause menu through ordinary keyboard events.

var failed := false
var game: Node
var battle: Node
var results: Array[String] = []


func _initialize() -> void:
	ProjectSettings.set_setting("aipro/league_online_enabled", false)
	create_timer(600.0).timeout.connect(_timeout)
	call_deferred("_run")


func _timeout() -> void:
	printerr("BATTLE PAUSE timed out")
	quit(1)


func _check(ok: bool, detail: String) -> void:
	if not ok:
		printerr("BATTLE PAUSE FAIL ", detail)
		failed = true


func _tap(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame
	await process_frame


func _pause_and_resume(trainer: bool) -> void:
	var hud = game.get_hud()
	var menu = hud.pause_menu
	var marker = hud.battle_hud.controlled_marker
	var kind := "trainer" if trainer else "wild"
	await process_frame
	await process_frame
	_check(battle.in_battle and battle.trainer_battle.is_empty() != trainer, kind + " encounter")
	_check(marker.is_visible_in_tree(), kind + " initial marker")
	var layout = hud.battle_hud
	for plate in [layout._player_card, layout._foe_card]:
		if not plate.is_visible_in_tree():
			continue
		var bounds: Rect2 = plate.get_global_rect()
		var damage: Vector2 = layout.clear_callout(bounds.get_center(), 55.0, 30.0, true)
		var move_label: Vector2 = layout.clear_callout(bounds.get_center(), 90.0)
		var number_rect := Rect2(damage - Vector2(54, 29), Vector2(108, 58))
		var move_rect := Rect2(move_label - Vector2(89, 23), Vector2(178, 46))
		for other in [layout._player_card, layout._foe_card]:
			if other.is_visible_in_tree():
				_check(not number_rect.intersects(other.get_global_rect()), kind + " damage clears HP")
				_check(not move_rect.intersects(other.get_global_rect()), kind + " move clears HP")
	# Exercise the actual popup's process order through the first zoom frames.
	var vfx = root.get_node("Vfx")
	vfx.popup(battle.partner.model_nameplate_anchor(), "Hydro Pump", Color.SKY_BLUE,
			1.0, "move", 1, str(battle.partner.get_instance_id()))
	var cast = vfx._fx._root.get_child(-1)
	var checked := 0
	for frame in 12:
		await process_frame
		if not is_instance_valid(cast) or not cast.is_visible_in_tree() or cast.modulate.a <= 0:
			continue
		var half: Vector2 = Vector2(cast.callout_half_width, 18.0) * cast._scale() * cast.scale_k
		var text_bounds := Rect2(cast.global_position - half, 2.0 * half)
		for other in [layout._player_card, layout._foe_card]:
			if other.is_visible_in_tree():
				_check(not text_bounds.intersects(other.get_global_rect()), kind + " live cast clears name")
		checked += 1
	_check(checked > 0, kind + " visible move sample")
	print(kind, " live samples ", checked)
	await _tap(KEY_ESCAPE)
	_check(menu.is_open and battle._battle_paused and game.menu_open, kind + " Esc pauses")
	_check(not marker.is_visible_in_tree(), kind + " marker hidden")
	var choices: Array = menu._list.items.map(func(item): return item.id)
	print(kind, " choices ", choices)
	_check(menu._list.selected_id() == "resume", kind + " defaults to Resume")
	_check(choices.has("run") != trainer, kind + " Run availability")
	if trainer:
		_check(menu._footer_hints._spec == [["pk_ok", "RESUME"]], "single action hint")
	await _tap(KEY_S)
	_check(battle.in_battle and not menu.is_open and not battle._battle_paused and not game.menu_open,
			kind + " S resumes")
	_check(marker.is_visible_in_tree(), kind + " marker restored")


# Damage is rendered above Pop.position. Measure the number, not the empty Control.
func _damage_bounds(pop) -> Rect2:
	var fs: int = pop._style_fs()
	var scale: float = pop._scale() * pop.scale_k
	var center: Vector2 = pop.global_position - Vector2(0,
			pop.MARGIN + scale * (fs * 0.36 + pop.heavy_font().get_descent(fs)))
	var half := Vector2(pop.callout_half_width, fs * 0.36 + pop.OUTLINE_NUM * 0.5) * scale
	return Rect2(center - half, half * 2.0)


func _hits_and_switch() -> void:
	var layout = game.get_hud().battle_hud
	var moves = root.get_node("Moves")
	var vfx = root.get_node("Vfx")
	var outgoing = battle.partner
	var id: int = outgoing.get_instance_id()
	var before: int = outgoing.hp
	# Fixed damage avoids critical rolls while running the normal hit and popup paths.
	var move: Dictionary = load("res://scripts/dex.gd").move("dragon_rage")
	var direction: Vector3 = (outgoing.global_position - battle.wild.global_position).normalized()
	# Contact effects may appear before damage in the same simulation tick.
	load("res://scripts/abilities.gd").show(outgoing, "STATIC!", "electric")
	var ability = vfx._fx._root.get_child(-1)
	_check(ability.hit_id == id, "ability follows its source")
	var numbers: Array = []
	for i in 2:
		var first: int = vfx._fx._root.get_child_count()
		_check(moves.hit(battle.wild, outgoing, move, direction), "damage hit %d" % i)
		for j in range(first, vfx._fx._root.get_child_count()):
			var pop = vfx._fx._root.get_child(j)
			if pop.style == "damage" and pop.hit_id == id:
				_check(pop.text == "40", "damage number matches fixed hit")
				numbers.append(pop)
	_check(before - outgoing.hp == 80, "two real hits remove 80 HP")
	_check(numbers.size() == 2, "both numbers bound to the injured fighter")
	if numbers.size() != 2:
		return
	var samples := 0
	for frame in 8:
		await process_frame
		if not numbers.all(func(p): return is_instance_valid(p) and p.is_visible_in_tree() and p.modulate.a > 0.0):
			continue
		var a := _damage_bounds(numbers[0])
		var b := _damage_bounds(numbers[1])
		_check(not a.intersects(b), "same fighter damage numbers separated")
		var message := _damage_bounds(ability)
		_check(not message.intersects(a) and not message.intersects(b), "ability clears damage")
		for bounds in [a, b, message]:
			_check(root.get_visible_rect().encloses(bounds), "damage inside viewport")
			for plate in [layout._player_card, layout._foe_card]:
				_check(not plate.get_global_rect().intersects(bounds), "live damage clears HP")
		samples += 1
	_check(samples >= 6, "simultaneous visible damage samples")
	vfx.popup(outgoing.model_nameplate_anchor(), "Hydro Pump", Color.SKY_BLUE, 1.0, "move", 1, str(id))
	var cast = vfx._fx._root.get_child(-1)
	# A previous cast by this fighter may own the label for its 0.1 s fade.
	for frame in 12:
		await process_frame
		if is_instance_valid(cast) and cast.is_visible_in_tree() and cast.modulate.a > 0.0:
			break
	_check(is_instance_valid(cast) and cast.is_visible_in_tree() and cast.modulate.a > 0.0,
			"move visible before switch")
	var hydro: Dictionary = load("res://scripts/dex.gd").move("hydro_pump")
	var jet = vfx.style_a_stream_art(outgoing, battle.wild, -direction, hydro.style_a.stream_art, 8.0, 0.2, 1.0, 0.25)
	await process_frame
	_check(is_instance_valid(jet) and jet.is_visible_in_tree(), "active water stream")
	await _tap(KEY_C)
	await _tap(KEY_2)
	_check(battle._switching, "second slot starts switch")
	var stale_stream := 0
	var stale_hits := 0
	var stale_casts := 0
	for frame in 180:
		await process_frame
		if is_instance_valid(jet) and jet.is_visible_in_tree():
			stale_stream += 1
		for pop in numbers + [ability]:
			if is_instance_valid(pop) and pop.is_visible_in_tree() and pop.modulate.a > 0.0:
				stale_hits += 1
		if is_instance_valid(cast) and cast.is_visible_in_tree() and cast.modulate.a > 0.0:
			stale_casts += 1
		if not battle._switching and is_instance_valid(battle.partner):
			break
	print("BATTLE STREAM stale=", stale_stream)
	_check(stale_stream == 0, "recall removes water stream")
	_check(stale_hits == 0, "outgoing hit labels hidden during switch")
	_check(stale_casts == 0, "outgoing move hidden during switch")
	_check(is_instance_valid(battle.partner) and battle.partner.mon == game.party[1]
			and battle.partner.get_instance_id() != id, "second fighter takes control")
	print("BATTLE HITS samples=", samples, " stale_hits=", stale_hits, " stale_casts=", stale_casts)


func _run() -> void:
	# Hold the world scene while checkpoint dependencies load in headless mode.
	var _world_scene = load("res://scenes/world/overworld.tscn")
	# The WebGL fixture runs in a disposable loopback browser profile.
	var browser_fixture: bool = OS.has_feature("web") and "user://proof" in OS.get_cmdline_user_args() and \
			JavaScriptBridge.get_interface("window").location.hostname == "127.0.0.1"
	if DisplayServer.get_name() != "headless" and not browser_fixture:
		printerr("Use --headless or the offline loopback browser fixture.")
		quit(1)
		return
	game = root.get_node("Game")
	battle = root.get_node("Battle")
	var transitions = root.get_node("Transitions")
	var debug = root.get_node("Debug")
	debug.save_slot = 0
	debug.auto_dialog = true
	debug.no_encounters = true
	load("res://scripts/state/save_game.gd").enabled = false
	game.battle_ended.connect(func(result): results.append(result))
	game.state.reset_new_game()
	game.state.add_starter("Blastoise", 62)
	await transitions.go_to("res://scenes/world/overworld.tscn", "start", true)
	var at: Vector3 = game.get_player().global_position + Vector3.RIGHT
	var wild = root.get_node("Encounters").spawn_creature({"species":"Pidgey", "level":2}, current_scene, at)
	await battle.start_battle(wild)
	await _pause_and_resume(false)
	await _tap(KEY_ESCAPE)
	await _tap(KEY_DOWN)
	_check(game.get_hud().pause_menu._list.selected_id() == "run", "Down selects Run")
	await _tap(KEY_S)
	_check(results == ["fled"] and not battle.in_battle and not game.menu_open, "wild escape")
	if failed:
		quit(1)
		return
	await game.start_checkpoint("league_final")
	await transitions.go_to("res://scenes/interiors/indigo_plateau_interiors.tscn", "ip_arena_in", true)
	while not battle.in_battle or battle._intro or not is_instance_valid(battle.partner):
		await process_frame
	await _pause_and_resume(true)
	await _tap(KEY_C)
	await process_frame
	_check(battle._ring_open() and not game.get_hud().battle_hud.visible, "wheel owns combat overlay")
	await _tap(KEY_C)
	await process_frame
	_check(not battle._ring_open() and game.get_hud().battle_hud.visible, "combat overlay restored")
	await _hits_and_switch()
	_check(results == ["fled"], "trainer fight still active")
	print("BATTLE PAUSE ", "failed" if failed else "passed")
	await preload("compact.gd").settle(self)
	quit(1 if failed else 0)
