extends SceneTree
## Offline-only exercise of the gameplay paths. The host SDK is a recorder
## injected by the test harness, never part of the shipped game.
var battle
var settle := false

func _initialize() -> void:
	call_deferred("_run")

func _process(_delta: float) -> bool:
	if settle and battle.in_battle and not battle._intro and not battle._ending:
		for target in battle.foes():
			if is_instance_valid(target) and target.hp > 0:
				target.take_damage(99999, Vector3.ZERO, 0.0)
	return false

func _run() -> void:
	var game := root.get_node("Game")
	battle = root.get_node("Battle")
	var progression := root.get_node("Progression")
	root.get_node("Debug").auto_test_party = false
	root.get_node("Debug").auto_dialog = true
	root.get_node("Debug").no_encounters = true
	load("res://scripts/state/save_game.gd").enabled = false
	game.state.reset_new_game()
	game.moment("before_start", "标题", 2)
	await root.get_node("Transitions").go_to("res://scenes/world/overworld.tscn", "start", true)
	game.receive_starter("Charmander", 16)
	game.receive_starter("Charmander", 16)
	if game.party.size() != 1:
		quit(1)
		return
	var at: Vector3 = game.get_player().global_position + Vector3.RIGHT
	var foe = root.get_node("Encounters").spawn_creature({"species":"Pidgey","level":3}, current_scene, at)
	game.state.add_item("master_ball")
	game.state.mark_caught("Pidgey")
	await battle.start_battle(foe)
	await progression.throw_capture("master_ball")
	if game.party.size() != 2 or game.party[1].species != "Pidgey":
		quit(2)
		return
	print("MOMENT_FLOW captured")
	progression._evolve_in_ball(1, "Pidgeotto")
	progression._evolve_in_ball(-1, "Pidgeotto")
	if game.party[1].species != "Pidgeotto":
		quit(3)
		return
	print("MOMENT_FLOW evolved")
	var trainer := Node3D.new()
	current_scene.add_child(trainer)
	trainer.global_position = at + Vector3.RIGHT * 3.0
	var mon = preload("res://scripts/stats/mon.gd")
	settle = true
	var result: String = await battle.start_trainer_battle(trainer, "Probe", [mon.create("Snorlax", 8)],
		{"keep_spots":true, "center":at, "challenge":true})
	settle = false
	print("MOMENT_FLOW trainer ", result)
	game.moments_playing(false)
	game.moment("after_exit", "离开", 2)
	for i in 3:
		await process_frame
	quit(0 if result == "won" else 4)
