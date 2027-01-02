extends SceneTree
## HOME="$(mktemp -d)" godot --headless --fixed-fps 60 --path project --script ../verification/combat_scale.gd
## A wild opponent stays in the world after fleeing, so we can check the same rig on exit.

var failed := false


func _initialize() -> void:
	ProjectSettings.set_setting("aipro/league_online_enabled", false)
	create_timer(300.0).timeout.connect(_timeout)
	call_deferred("_run")


func _timeout() -> void:
	printerr("COMBAT SCALE timed out")
	quit(1)


func _check(ok: bool, detail: String) -> void:
	if not ok:
		failed = true
		printerr("COMBAT SCALE FAIL ", detail)


func _check_body(body, k: float, stage: String) -> void:
	if not is_instance_valid(body) or not is_instance_valid(body._model_visual):
		_check(false, stage + " missing model")
		return
	var rig = body._model_visual
	var radius: float = load("res://scripts/combat/body_size.gd").radius(body.species)
	var sprite_height: float = load("res://scripts/pokemon_sprites.gd").spec(body.species).visible_m
	var base: float = load("res://scripts/aipro_model_visual.gd").pokemon_height(body.species, sprite_height)
	var height: float = base * k * absf(body.sprite.scale.y)
	var anchor: float = body.model_nameplate_anchor().y - body.sprite.global_position.y
	_check(is_equal_approx(rig.display_height, base), stage + " unscaled base height")
	_check(is_equal_approx(body.body_radius(), radius * k), stage + " collision radius")
	_check(rig.scale.is_equal_approx(rig._rest_scale * k), stage + " rendered scale")
	_check(is_equal_approx(anchor, height + 0.27), stage + " nameplate")
	print(stage, " ", body.species, " scale=", rig.scale.y / rig._rest_scale.y,
			" height=", height, " radius=", body.body_radius())


func _run() -> void:
	# Hold scene dependencies before threaded transitions on headless Godot.
	var _scene_overworld = load("res://scenes/world/overworld.tscn")
	if DisplayServer.get_name() != "headless":
		printerr("Use --headless for the offline combat check.")
		quit(1)
		return
	seed(1705)
	var game = root.get_node("Game")
	var battle = root.get_node("Battle")
	var debug = root.get_node("Debug")
	debug.auto_dialog = true
	debug.no_encounters = true
	load("res://scripts/state/save_game.gd").enabled = false
	game.state.reset_new_game()
	game.state.add_starter("Blastoise", 62)
	game.party.append(load("res://scripts/stats/mon.gd").create("Machamp", 60))
	await root.get_node("Transitions").go_to("res://scenes/world/overworld.tscn", "start", true)
	var at: Vector3 = game.get_player().global_position + Vector3.RIGHT
	await load("res://scripts/pokemon_sprites.gd").prepare_species("Pidgeot")
	var foe = root.get_node("Encounters").spawn_creature({"species":"Pidgeot", "level":59}, current_scene, at)
	_check_body(foe, 1.0, "field")
	if failed:
		quit(1)
		return
	foe.peace_timer = 10.0
	var original = foe._model_visual
	await battle.start_battle(foe)
	foe.hold_attacks(30.0)
	var k: float = battle.cast_scale_target()
	_check(k > 0.0 and k < 1.0, "arena must exercise shrinking")
	await create_timer(3.0).timeout
	_check_body(foe, k, "opponent")
	_check_body(battle.partner, k, "lead")
	if failed:
		quit(1)
		return
	foe._shrink_visual(0.5)
	_check(original.scale.is_equal_approx(original._rest_scale * k * 0.5), "combined fade")
	foe._shrink_visual(1.0)
	_check_body(foe, k, "fade restored")
	await battle._switch_fighter(1)
	await create_timer(0.5).timeout
	_check(is_instance_valid(battle.partner) and battle.partner.species == "Machamp", "switch")
	_check_body(battle.partner, k, "replacement")
	await battle.end_battle("fled")
	await create_timer(3.0).timeout
	_check(not battle.in_battle and is_instance_valid(foe) and foe._model_visual == original, "same rig after exit")
	_check_body(foe, 1.0, "exit")
	print("COMBAT SCALE ", "failed" if failed else "passed")
	await preload("compact.gd").settle(self)
	quit(1 if failed else 0)
