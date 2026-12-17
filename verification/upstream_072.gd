extends SceneTree
## Run with: Godot --headless --path project --script ../verification/upstream_072.gd

var failed := false
var checked := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, what: String) -> void:
	checked += 1
	if not ok:
		failed = true
		printerr("FAIL ", what)

func scripts_in(folder: String) -> Array[String]:
	var result: Array[String] = []
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			result.append(folder.path_join(file))
	for child in DirAccess.get_directories_at(folder):
		result.append_array(scripts_in(folder.path_join(child)))
	return result

func _run() -> void:
	TranslationServer.set_locale("zh_CN")
	var game := root.get_node("Game")
	load("res://scripts/state/save_game.gd").enabled = false
	root.get_node("Debug").auto_dialog = true
	for path in scripts_in("res://scripts"):
		var script := load(path) as GDScript
		check(script != null and script.can_instantiate(), "script compiles: " + path)

	var mon_script = load("res://scripts/stats/mon.gd")
	var mon = mon_script.create("Charmander", 12)
	mon.card_epoch = 123
	mon.card_revision = 2
	mon.pp_ups = 2
	mon.moves2 = ["ember"]
	mon.active_loadout = 1
	var restored = mon_script.from_dict(mon.to_dict())
	check(restored.card_epoch == 123 and restored.card_revision == 2, "preserve TagAI card identity")
	check(restored.pp_ups == 2 and restored.active_moves() == ["ember"], "PP upgrade and second loadout round trip")
	var compat = load("res://scripts/state/save_compat.gd")
	check(compat.compatible({"save_schema": 1, "game_version": "0.1.1"}), "load existing AIPRO saves")
	check(compat.compatible({"save_schema": 1, "game_version": "0.2.0"}), "load upgraded saves")

	var league = load("res://scripts/league/league.gd")
	game.state.reset_new_game()
	game.flags["rival_starter"] = "Squirtle"
	league.start_run()
	check(league.running() and league.lineup().size() == 16, "16-entrant league opens")
	check(league.run().boss == "blue", "first championship ends against Blue")
	for round in 4:
		check(league.round_i() == round, "league round " + str(round))
		var opponent: String = league.opponent()
		var party: Array = league.mons(opponent, round)
		check(not party.is_empty() and party.size() <= int(league.data().team_size[round]), "valid opponent roster")
		for member in party:
			check(not member.species.is_empty() and member.hp > 0, "healthy opponent")
		check(league.win_round(1000) == (round == 3), "league advances after round " + str(round))
	check(league.lineup().size() == 1 and league.lineup()[0] == "player", "champion wins bracket")
	league.end_run()
	game.flags["league_champion"] = true
	league.start_run()
	check(league.run().boss == "leroy", "repeat championship changes final opponent")
	league.end_run()

	var strength = load("res://scripts/world/strength_puzzle.gd")
	check(strength.can_push("Machamp") and not strength.can_push("Magikarp"), "strength species gates boulders")
	var classes = load("res://scripts/trainer_class_models.gd")
	for entrant in league.data().aces.values():
		var model: String = classes.for_sheet(String(entrant.sprite).get_file().get_basename())
		check(not model.is_empty() and ResourceLoader.exists("res://assets/aipro_3d/%s.glb" % model), "league entrant reuses 3D model")
	var world = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	var indigo := false
	for zone in world.zones:
		if zone.id == "indigo_plateau":
			indigo = true
			check(ResourceLoader.exists(zone.scene), "Indigo zone scene exists")
	check(indigo, "Indigo added to world streaming atlas")
	check(root.get_node("LocalLanguage").text("Welcome to INDIGO PLATEAU!") == "欢迎来到石英高原！", "new story is localized")
	check(root.get_node("LocalLanguage").text("You may use up to 3 POKéMON.") == "你最多可以派出3只宝可梦。", "formatted league rules are localized")
	print("UPGRADE 0.7.2: ", checked, " checks; ", "FAILED" if failed else "passed")
	quit(1 if failed else 0)
