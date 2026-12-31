extends SceneTree
## HOME=$(mktemp -d) godot --headless --fixed-fps 60 --path project --script ../verification/badge_league_chain.gd
## One party and save. Skip travel, puzzles, signup and combat difficulty by using
## room spawns, non-badge prerequisites, direct challenges and lethal test damage.
const GYMS := ["gym", "cerulean_gym_misty", "vermilion_gym", "celadon_gym",
	"fuchsia_gym", "saffron_gym", "cinnabar_gym", "viridian_gym"]
const BADGES := ["boulder", "cascade", "thunder", "rainbow", "soul", "marsh", "volcano", "earth"]
const HALL := "res://scenes/interiors/indigo_plateau_interiors.tscn"
var game: Node
var battle: Node
var transitions: Node
var stage := "setup"
var frames := 0
var before_title := -1

func _initialize() -> void:
	# This run skips badge prerequisites and uses lethal damage. Never submit it.
	ProjectSettings.set_setting("aipro/league_online_enabled", false)
	call_deferred("_run")

func _process(_delta: float) -> bool:
	frames += 1
	if frames > 72000:
		_fail("timeout")
	if battle != null and battle.in_battle and not battle._intro and not battle._ending:
		for foe in battle.foes():
			if is_instance_valid(foe) and foe.hp > 0:
				foe.take_damage(99999, Vector3.ZERO, 0.0)
	return false

func _fail(reason: String) -> void:
	printerr("CHAIN FAILED ", stage, " ", reason)
	quit(1)

func _earned(count: int) -> bool:
	if game.state.badges.size() != count:
		return false
	for i in BADGES.size():
		if game.flags.get(BADGES[i] + "_badge", false) != (i < count) or game.state.badges.has(BADGES[i]) != (i < count):
			return false
	return true

func _roundtrip(save, count: int) -> bool:
	var scene := current_scene.scene_file_path
	var money: int = game.state.money
	var party := []
	for mon in game.state.party:
		party.append([mon.species, mon.level])
	if not save.save_now():
		return false
	game.state.badges.clear()
	game.flags.erase(BADGES[count - 1] + "_badge")
	game.state.money = -1
	for key in ["league_champion", "league_titles", "hall_of_fame"]:
		game.flags.erase(key)
	if not await save.restore():
		return false
	save.enabled = false
	for tick in 60:
		await process_frame
	if current_scene.scene_file_path != scene or game.state.money != money or game.state.party.size() != party.size():
		return false
	for i in party.size():
		var mon = game.state.party[i]
		if [mon.species, mon.level] != party[i]:
			return false
	return _earned(count)

func _run() -> void:
	game = root.get_node("Game")
	battle = root.get_node("Battle")
	transitions = root.get_node("Transitions")
	var debug := root.get_node("Debug")
	debug.auto_dialog = true
	debug.auto_test_party = false
	debug.no_encounters = true
	debug.no_trainers = true
	battle.autopilot = true
	root.get_node("Settings").battle_tips = false
	var save = load("res://scripts/state/save_game.gd")
	save.enabled = false
	save.path = "user://chain-%s.json" % Time.get_ticks_usec()
	save.legacy_path = ""
	seed(811)
	game.state.reset_new_game()
	game._apply_checkpoint({"party": game.CHECKPOINTS.league.party, "trainer_level": 15})
	for i in GYMS.size():
		stage = GYMS[i]
		var cp: Dictionary = game.CHECKPOINTS[stage]
		for flag in cp.flags:
			if not flag.ends_with("_badge"):
				game.flags[flag] = true
		if i == 0:
			await transitions.go_to("res://scenes/interiors/pewter_city_interiors.tscn", "pw_gym_in", true)
		else:
			await transitions.go_to(cp.scene, cp.spawn, true)
		for tick in 30:
			await process_frame
		if not _earned(i):
			return _fail("unexpected prior badges")
		var leader: Node
		for n in current_scene.find_children("*", "", true, false):
			if n.get_script() == load("res://scripts/trainer.gd") and n._def.get("badge") == BADGES[i]:
				leader = n
				break
		if leader == null or not leader._gate_open():
			return _fail("leader unavailable")
		await leader.challenge(false)
		if not _earned(i + 1):
			return _fail("award")
		print("PASS badge ", BADGES[i])
		if i == 3:
			if not await _roundtrip(save, 4):
				return _fail("midpoint restore")
			print("PASS restored four badges and party")
	stage = "save"
	await transitions.go_to("res://scenes/interiors/route_22_interiors.tscn", "r22_gate_in", true)
	if not await _roundtrip(save, 8):
		return _fail("restore")
	print("PASS restored eight badges")
	stage = "north door"
	var door = current_scene.find_child("LeagueGate", true, false)
	if door == null:
		return _fail("missing gate")
	door = door.get_node("NorthDoor")
	for badge in BADGES:
		game.flags.erase(badge + "_badge")
		var unlocked: bool = door._flags_met()
		game.flags[badge + "_badge"] = true
		if unlocked:
			return _fail("passed without " + badge)
	if not door._flags_met():
		return _fail("locked with all badges")
	door._on_body_entered(game.get_player())
	await process_frame
	while transitions.busy():
		await process_frame
	if game.event_zone(game.get_player()) != "route_23":
		return _fail("wrong destination")
	print("PASS eight exclusions and Route 23 entry")
	await transitions.go_to(HALL, "ip_league_in", true)
	var league = load("res://scripts/league/league.gd")
	league.start_run()
	for r in 4:
		stage = "round %d" % r
		if not league.running() or league.round_i() != r:
			return _fail("wrong bracket")
		if r == 3:
			# Trainer payouts precede the separate championship award.
			game.battle_ended.connect(func(_result): before_title = game.state.money, CONNECT_ONE_SHOT)
		await transitions.go_to(HALL, "ip_arena_in", true)
		while league.running() and league.round_i() == r or root.get_node("Story").running or transitions.busy():
			await process_frame
		print("FINISHED ", stage)
	print("TITLE money ", before_title, " -> ", game.state.money, " titles=", game.flags.get("league_titles"))
	var hof: Array = game.flags.get("hall_of_fame", [])
	if not _earned(8) or not game.flags.get("league_champion", false) or league.running() or before_title < 0 or game.state.money != before_title + int(league.data().prize_first) or game.flags.get("league_titles") != 1 or hof.size() != 1 or hof[0].team.size() != 6:
		return _fail("championship settlement")
	print("PASS four rounds, prize and Hall of Fame")
	stage = "champion reload"
	# JSON reload represents integral numbers as floats. Compare parsed values.
	var record: Array = JSON.parse_string(JSON.stringify(hof))
	for attempt in 2:
		if not await _roundtrip(save, 8):
			return _fail("champion save, party or money")
		if league.running() or not game.flags.get("league_champion", false) or game.flags.get("league_titles") != 1:
			return _fail("champion title")
		var restored: Array = JSON.parse_string(JSON.stringify(game.flags.get("hall_of_fame", [])))
		if restored != record:
			print("HOF expected ", record, " got ", restored)
			return _fail("Hall of Fame changed")
		print("PASS champion restore ", attempt + 1, " without duplicate payout or title")
	# The second restore can still have portrait requests and fades in flight.
	# Drain them before SceneTree releases the autoloads and resource cache.
	unload_current_scene()
	await process_frame
	await load("res://scripts/async_assets.gd").release_abandoned()
	await preload("compact.gd").settle(self)
	quit()
