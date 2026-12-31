extends SceneTree
## Exercise the real interval between registering a companion and finishing its reveal.
var done := false
var result
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		printerr("DEPLOY FAIL ", why)

func deploy(game: Node) -> void:
	done = false
	result = await game.send_out(0)
	done = true

func _run() -> void:
	var game = root.get_node("Game")
	var debug = root.get_node("Debug")
	debug.no_encounters = true
	debug.no_trainers = true
	var world = load("res://scenes/world/overworld.tscn")
	await game.start_checkpoint("route1")
	check(await game.send_out(-1) == null and await game.send_out(game.party.size()) == null, "invalid indices rejected")
	var bars = load("res://scripts/ui/party_orbs.gd").new()
	root.add_child(bars)
	var tail = game.party.pop_back()
	bars._refresh(.016)
	check(bars._orbs.size() == game.party.size(), "slots shrink before party notification")
	game.party.append(tail)
	await process_frame
	check(bars._orbs.size() == game.party.size(), "slots grow before party notification")
	bars.queue_free()
	for action in ["swap", "recall", "despawn", "normal"]:
		if game.is_out(0):
			game.recall(0)
		await create_timer(.8).timeout
		var mon = game.party[0]
		deploy(game)
		for frame in 480:
			if game.is_out(0) or done: break
			await process_frame
		check(game.is_out(0) and not done, action + " entered reveal")
		if done or not game.is_out(0): break
		var actor = game.companions[0]
		match action:
			"swap": game.state.swap_party(0, 1)
			"recall": game.recall(0)
			"despawn": actor.queue_free()
		for frame in 180:
			if done: break
			await process_frame
		check(done and game._sending.is_empty(), action + " released send lock")
		if action == "swap":
			check(game.is_out(1) and result == actor and actor.follow_slot == 1 and game.party[1] == mon, "swap kept new slot")
			game.state.swap_party(0, 1)
		elif action == "normal":
			check(game.is_out(0) and result == actor and actor.follow_slot == 0 and actor.mon == mon, "redeploy")
		else:
			check(result == null and not game.companions.has(0), action + " cancelled stale reveal")
			if is_instance_valid(actor):
				check(actor.mode != actor.Mode.FOLLOW, "recall stayed inactive")
		print("DEPLOY ", action, " finished=", done)
	await preload("compact.gd").settle(self)
	print("DEPLOY_DONE failures=", failures)
	quit(int(failures != 0))
