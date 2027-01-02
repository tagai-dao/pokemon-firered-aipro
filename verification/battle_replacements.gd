extends SceneTree
## Follow each trainer's actual replacement path in a disposable test profile.
const Mon := preload("res://scripts/stats/mon.gd")
var result := ""
var checked := 0
var failures := 0
var outcomes: Array[String] = []


func _initialize() -> void:
	ProjectSettings.set_setting("aipro/league_online_enabled", false)
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	checked += 1
	if not ok:
		failures += 1
		printerr("FAIL replacement ", label)


func _begin(trainer: Node3D, mons: Array, opts: Dictionary) -> void:
	result = await root.get_node("Battle").start_trainer_battle(trainer, "Probe", mons, opts)


func _round(duo: bool, simultaneous := false) -> void:
	var game := root.get_node("Game")
	var battle := root.get_node("Battle")
	var sprites = load("res://scripts/pokemon_sprites.gd")
	var at: Vector3 = game.get_player().global_position + Vector3.RIGHT
	var trainer := Node3D.new()
	current_scene.add_child(trainer)
	trainer.global_position = at + Vector3.RIGHT * 3.0
	var opts := {"keep_spots": true, "center": at, "challenge": true}
	var mons := [Mon.create("Pidgey", 12), Mon.create("Eevee", 12, null, true)]
	var waves := [[mons[0]], [mons[1]]]
	if duo:
		var second := Node3D.new()
		trainer.add_child(second)
		second.position = Vector3.BACK * 1.5
		var team := [Mon.create("Bulbasaur", 12), Mon.create("Pidgey", 12, null, true)]
		opts["double"] = {"node": second, "name": "Probe B", "mons": team}
		# Two knockouts one frame apart leave no active targets while only
		# the second trainer has a reserve. Also exercise a shared hit.
		if simultaneous:
			waves = [[mons[0], team[0]], [mons[1], team[1]]]
		else:
			waves.append_array([[team[0]], [team[1]]])
	result = ""
	outcomes.clear()
	_begin(trainer, mons, opts)
	for wave in waves:
		var reached := false
		for i in 1800:
			await process_frame
			if result != "":
				break
			if not battle.in_battle or battle._intro or battle._ending:
				continue
			var targets: Array = []
			for expected in wave:
				for foe in battle.foes():
					if foe.mon == expected:
						targets.append(foe)
			if targets.size() != wave.size():
				continue
			if simultaneous:
				_check(targets.has(battle.wild) and targets.has(battle.partner.opponent), "live primary and ally target")
			for foe in targets:
				var expected = foe.mon
				var look: Dictionary = foe._pmd()
				_check(sprites.is_full(expected.species, expected.shiny) and look.has("Attack")
					and look.Attack.texture != null, "actions ready at entry " + expected.species)
				print("REPLACEMENT duo=", duo, " foe=", expected.species, " shiny=", expected.shiny)
				foe.take_damage(99999, Vector3.ZERO, 0.0)
			reached = true
			break
		_check(reached, "missing fighter " + wave[0].species)
		if not reached:
			break
	for i in 900:
		if result != "":
			break
		await process_frame
	_check(result == "won" and outcomes == ["won"] and not battle.in_battle and game.get_player().controls_enabled,
		"one victory and restored field controls")
	_check(not sprites.is_full("Eevee", true) and not sprites._full_loading.has("Eevee|shiny"), "release opponent")
	trainer.queue_free()
	await process_frame


func _interrupt_throw(remove_actor: bool) -> void:
	var game := root.get_node("Game")
	var battle := root.get_node("Battle")
	var at: Vector3 = game.get_player().global_position + Vector3.RIGHT
	var trainer := Node3D.new()
	var sprite := Sprite3D.new()
	sprite.name = "Sprite3D"
	sprite.hframes = 3
	trainer.add_child(sprite)
	current_scene.add_child(trainer)
	trainer.global_position = at + Vector3.RIGHT * 3.0
	var mons := [Mon.create("Pidgey", 12), Mon.create("Eevee", 12, null, true)]
	result = ""
	outcomes.clear()
	_begin(trainer, mons, {"keep_spots": true, "center": at, "challenge": true})
	var interrupted := false
	var reserve_entered := false
	for i in 1800:
		await process_frame
		if result != "":
			break
		if not battle.in_battle or battle._intro or battle._ending:
			continue
		if is_instance_valid(battle.wild) and battle.wild.alive():
			reserve_entered = reserve_entered or battle.wild.mon == mons[1]
			battle.wild.take_damage(99999, Vector3.ZERO, 0.0)
		if interrupted or battle.trainer_battle.index != 1:
			continue
		if remove_actor:
			# Removing only the visual actor must not strand its reserve.
			trainer.queue_free()
			interrupted = true
		elif sprite.frame == 1:
			interrupted = true
			await battle.end_battle("aborted")
			break
	await create_timer(0.6).timeout
	var expected := "won" if remove_actor else "aborted"
	_check(interrupted and reserve_entered == remove_actor and result == expected and outcomes == [expected],
		"single result after interrupted throw")
	_check(not battle.in_battle and game.get_player().controls_enabled and battle.foes().is_empty(),
		"late replacement never enters the field")
	if is_instance_valid(trainer):
		trainer.queue_free()


func _run() -> void:
	var isolated: bool = OS.has_feature("web") and "user://proof" in OS.get_cmdline_user_args() and \
		JavaScriptBridge.get_interface("window").location.hostname == "127.0.0.1"
	if DisplayServer.get_name() != "headless" and not isolated:
		quit(1)
		return
	var game := root.get_node("Game")
	var debug := root.get_node("Debug")
	debug.save_slot = 0
	debug.auto_dialog = true
	debug.no_encounters = true
	load("res://scripts/state/save_game.gd").enabled = false
	game.battle_ended.connect(func(outcome: String): outcomes.append(outcome))
	seed(371)
	game.state.reset_new_game()
	game.state.add_starter("Pikachu", 12)
	game.party.append(Mon.create("Charmander", 12))
	await root.get_node("Transitions").go_to("res://scenes/world/overworld.tscn", "start", true)
	await _round(false)
	if not failures:
		await _round(true)
	if not failures:
		await _round(true, true)
	if not failures:
		await _interrupt_throw(false)
	if not failures:
		await _interrupt_throw(true)
	print("REPLACEMENTS checks=", checked, " failures=", failures)
	await preload("compact.gd").settle(self)
	quit(1 if failures else 0)
