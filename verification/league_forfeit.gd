extends SceneTree
## HOME="$(mktemp -d)" godot --headless --fixed-fps 60 --path project --script ../verification/league_forfeit.gd
## Only the fight outcome is forced. The arena, payout, healing and score UI run normally.

const ARENA := "res://scenes/interiors/indigo_plateau_interiors.tscn"
const TRAINER := "GREEN" # Also a translatable colour in the Chinese catalogue.
var game: Node
var battle: Node
var story: Node
var transitions: Node
var debug: Node
var league: GDScript
var win := false
var knocked_out := 0
var failed := false


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, detail: String) -> void:
	if not ok:
		failed = true
		printerr("LEAGUE FAIL ", detail)


func _process(_delta: float) -> bool:
	if battle != null and battle.in_battle and not battle._intro and not battle._ending:
		var targets: Array = battle.foes() if win else [battle.partner]
		for target in targets:
			if is_instance_valid(target) and target.hp > 0:
				knocked_out += 1
				target.take_damage(99999, Vector3.ZERO, 0.0)
	return false


func _run() -> void:
	var _world = load("res://scenes/world/overworld.tscn")
	var _arena = load(ARENA)
	if DisplayServer.get_name() != "headless":
		printerr("Use --headless for offline League verification.")
		quit(1)
		return
	game = root.get_node("Game")
	battle = root.get_node("Battle")
	story = root.get_node("Story")
	transitions = root.get_node("Transitions")
	debug = root.get_node("Debug")
	league = load("res://scripts/league/league.gd")
	debug.save_slot = 0
	debug.auto_test_party = false
	debug.no_encounters = true
	debug.no_trainers = true
	load("res://scripts/state/save_game.gd").enabled = false
	TranslationServer.set_locale("zh_CN")
	game.state.reset_new_game()
	for cash in [101, 10001]:
		await _match(true, cash)
	await _match(false, 3000)
	win = true
	await _match(true, 3000)
	await _match(true, game.state.money)
	print("LEAGUE SETTLEMENT ", "FAILED" if failed else "passed")
	await preload("compact.gd").settle(self)
	quit(1 if failed else 0)


func _match(final_round: bool, cash: int) -> void:
	debug.auto_dialog = true
	battle.autopilot = true
	await game.start_checkpoint("league_final" if final_round else "league")
	if not final_round:
		league.start_run()
	game.state.player_name = TRAINER
	game.state.money = cash
	var titles: int = game.flags.get("league_titles", 0)
	var before: int = game.whiteout_count
	var opponent: String = league.opponent()
	var team: Array = league.mons(opponent, league.round_i())
	var fee: int = game.state.trainer_payout("rival" if opponent == "blue" else "cooltrainer", team.back().level)
	var expected := cash - mini(cash, fee)
	if final_round:
		_check(opponent == ("blue" if titles == 0 else "leroy"), "final opponent " + opponent)
		var prize := int(league.data()["prize_first" if titles == 0 else "prize_repeat"])
		expected = cash + fee + prize if win else cash - floori(cash / 2.0)
	var amounts := [cash]
	var played := false
	var settled := false
	var hall_ack := false
	var score_ack := false
	knocked_out = 0
	await transitions.go_to(ARENA, "ip_arena_in", true)
	for frame in 18000:
		await process_frame
		if transitions.busy():
			OS.delay_msec(1)
		if game.state.money != amounts.back():
			amounts.append(game.state.money)
		played = played or battle.in_battle
		if win and not score_ack and frame % 6 == 0:
			for menu in get_nodes_in_group("touch_menu"):
				if menu.get_script() == null:
					continue
				var path: String = menu.get_script().resource_path
				if path.ends_with("/hall_of_fame.gd") and not hall_ack:
					debug.auto_dialog = false
					if _has_text(menu, "宝可梦联盟冠军"):
						_check(_has_text(menu, TRAINER), "Hall of Fame trainer name")
						hall_ack = true
						await _confirm()
				elif path.ends_with("/league_score.gd") and _has_text(menu, "继续"):
					_check(_has_text(menu, "冠军积分"), "localized score")
					_check(_has_text(menu, TRAINER), "offline trainer name")
					_check(_has_text(menu, "第 %d 次夺冠" % (titles + 1)), "offline title number")
					score_ack = true
					await _confirm()
		var player: Node = game.get_player()
		if played and not league.running() and not story.running and not game.is_busy() \
				and is_instance_valid(player) and player.controls_enabled:
			# The story briefly releases control between its final dialogue and the warp.
			if not win and final_round and game.whiteout_count == before:
				continue
			for i in 30:
				await process_frame
			if not game.is_busy() and is_instance_valid(player) and player.controls_enabled:
				settled = true
				break
	print("LEAGUE ", opponent, " win=", win, " KOs=", knocked_out, " money=", amounts,
		" whiteouts=", game.whiteout_count - before)
	_check(settled and not game.flags.get("league_arena_open", false), "arena closed and control restored")
	_check(knocked_out == (6 if final_round else 3), "battle roster")
	_check(game.state.money == expected, "expected balance %d, got %d" % [expected, game.state.money])
	_check(game.whiteout_count - before == int(final_round and not win), "whiteout count")
	var records: Array = game.flags.get("hall_of_fame", [])
	_check(game.flags.get("league_titles", 0) == titles + int(win) and records.size() == titles + int(win), "title count")
	if win:
		_check(hall_ack and score_ack, "Hall of Fame and score confirmation")
		_check(not records.is_empty() and records.back().trainer == TRAINER and records.back().team.size() == 6, "champion record")
	else:
		_check(amounts == [cash, expected], "a defeat must charge exactly once")
		if final_round:
			_check(current_scene.scene_file_path == game.state.heal_point().scene, "return to the last healing point")
			for mon in game.state.party:
				_check(mon.hp == mon.max_hp, "healed " + str(mon.species))
		else:
			_check(game.state.party.filter(func(m): return m.hp > 0).size() == 3, "three healthy reserves")


func _has_text(menu: Node, needle: String) -> bool:
	for label in menu.find_children("*", "Label", true, false):
		if needle in label.text and label.is_visible_in_tree():
			return label.get_viewport_rect().has_point(label.get_global_rect().get_center())
	return false


func _confirm() -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_S
		event.physical_keycode = KEY_S
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame
