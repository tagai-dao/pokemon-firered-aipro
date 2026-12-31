extends SceneTree
## Exercise the actual final, coronation, 3D Hall of Fame and return to reception.
var game: Node
var battle: Node
var story: Node
var frames := 0
var fallback_frames := 0

func _initialize() -> void:
	# A local regression run must never submit a championship.
	ProjectSettings.set_setting("aipro/league_online_enabled", false)
	call_deferred("_run")

func _process(_delta: float) -> bool:
	if game == null:
		return false
	var player: Node = game.get_player()
	if is_instance_valid(player):
		frames += 1
		var sprite := player.get_node("Sprite3D") as Sprite3D
		if sprite.get_node_or_null("AIPROModel") == null or sprite.layers != 0:
			fallback_frames += 1
	if battle.in_battle and not battle._intro and not battle._ending:
		for foe in battle.foes():
			if is_instance_valid(foe) and foe.hp > 0:
				foe.take_damage(99999, Vector3.ZERO, 0.0)
	return false

func _run() -> void:
	game = root.get_node("Game")
	battle = root.get_node("Battle")
	story = root.get_node("Story")
	var debug := root.get_node("Debug")
	debug.auto_dialog = true
	debug.auto_test_party = false
	debug.no_encounters = true
	debug.no_trainers = true
	battle.autopilot = true
	await game.start_checkpoint("league_final")
	load("res://scripts/state/save_game.gd").enabled = false
	var money: int = game.state.money
	await root.get_node("Transitions").go_to("res://scenes/interiors/indigo_plateau_interiors.tscn", "ip_arena_in", true)
	var elapsed := 0.0
	while elapsed < 180.0:
		await process_frame
		elapsed += root.get_process_delta_time()
		if game.flags.get("league_champion", false) and not story.running and not root.get_node("Transitions").busy():
			var hof: Array = game.flags.get("hall_of_fame", [])
			var ok: bool = hof.size() == 1 and hof[0].team.size() == 6 and game.state.money > money and not game.flags.get("league_running", false) and fallback_frames == 0
			print("LEAGUE STORY 0.7.2 ", "passed" if ok else "FAILED", "; player frames=", frames, "; sprite fallback=", fallback_frames, "; Hall of Fame=", hof.size())
			unload_current_scene()
			await process_frame
			await load("res://scripts/async_assets.gd").release_abandoned()
			await preload("compact.gd").settle(self)
			quit(0 if ok else 1)
			return
	printerr("LEAGUE STORY timed out; running=", story.running, "; battle=", battle.in_battle, "; flags=", game.flags)
	quit(1)
