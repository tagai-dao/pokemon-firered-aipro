extends SceneTree
## Local test of a direct area request after the shared world is mounted.
const WORLD := "res://scenes/world/overworld.tscn"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if not OS.has_feature("web") or JavaScriptBridge.get_interface("window").location.hostname != "127.0.0.1":
		quit(1)
		return
	var target := ""
	var gate := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--arrival="):
			target = arg.trim_prefix("--arrival=")
		if arg.begins_with("--gate="):
			gate = arg.trim_prefix("--gate=")
	var spawn := ""
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	for zone in world.zones:
		if zone.id == target and not zone.spawns.is_empty():
			spawn = zone.spawns[1] if zone.spawns.size() > 1 else zone.spawns[0]
	if spawn == "" or not WebRegion.available("zone-" + target):
		print("FAIL unknown arrival ", target)
		quit(1)
		return
	load("res://scripts/state/save_game.gd").enabled = false
	root.get_node("Debug").no_encounters = true
	root.get_node("Debug").no_trainers = true
	var game = root.get_node("Game")
	var counter := gate == "sz_gate" and "--safari-counter" in OS.get_cmdline_user_args()
	seed(4448)
	game._apply_checkpoint(game.CHECKPOINTS.safari_entrance if counter else game.CHECKPOINTS.pallet)
	game.flags.starter_chosen = true
	game.flags.wounded_tutorial_potions = true
	if gate == "sz_gate" and not counter:
		load("res://scripts/safari_game.gd").start()
	await process_frame
	print("ARRIVAL_START ", target)
	var started := Time.get_ticks_msec()
	if gate != "":
		# The door and its landing are in different packs. Do not mount the
		# destination here. The transition must wait for it, even on retry.
		spawn = gate
	else:
		# Older exports returned void. Check the engine's mount table on both.
		await WebRegion.ensure("zone-" + target)
		if not WebRegion.mounted.get("zone-" + target, false):
			print("FAIL failed to mount ", target)
			quit(1)
			return
		print("ARRIVAL_MOUNT ", target, " elapsed_ms=", Time.get_ticks_msec() - started)
	if counter:
		# Use the real attendant, including the payment and the scripted
		# control lock. Retry must not restart the transaction.
		root.get_node("Debug").auto_dialog = true
		root.get_node("Settings").text_speed = 2
		var hall: Dictionary = game.CHECKPOINTS.safari_entrance
		await WebRegion.ensure("town-fuchsia")
		await root.get_node("Transitions").go_to(hall.scene, hall.spawn, true)
		var cash: int = game.state.money
		var safari = load("res://scripts/safari_game.gd")
		print("GATE_COUNTER start=", cash)
		await root.get_node("Story").safari_entry()
		print("GATE_PAYMENT fee=", cash - game.state.money, " balls=", safari.balls_left())
		if game.state.money != cash - safari.FEE or not safari.active() or safari.balls_left() != safari.BALLS or game.cutscene:
			print("FAIL safari admission")
			quit(1)
			return
	else:
		await root.get_node("Transitions").go_to(WORLD, spawn, true)
	var streamer = get_first_node_in_group("zone_streamer")
	var player = game.get_player()
	if gate != "" and player and streamer:
		var physical: String = streamer._zone_at(player.global_position, 0.0)
		print("GATE_RETURN ", gate, " active=", streamer.active, " ready=", streamer._collision_ready(target),
				" physical=", physical, " controls=", player.controls_enabled)
		if physical != target or not player.controls_enabled or not WebRegion.mounted.get("zone-" + target, false):
			print("FAIL premature gate arrival ", gate)
			quit(1)
			return
	if not player or not streamer or streamer.active != target or not streamer._collision_ready(target):
		print("FAIL wrong area or terrain ", target)
		quit(1)
		return
	for i in 30:
		await process_frame
	var start: Vector3 = player.global_position
	var distance := 0.0
	if gate != "":
		var direction := Vector2.DOWN if gate == "r2n_gate_door" else Vector2.UP
		player.debug_move = direction
		for i in 18:
			await physics_frame
		player.debug_move = Vector2.ZERO
		distance = (player.global_position.z - start.z) * direction.y
		var safari_ok: bool = gate != "sz_gate" or game.flags.get("safari_in_zone", false)
		print("GATE_WALK ", gate, " distance=", distance, " area=", streamer.active, " controls=", player.controls_enabled)
		quit(0 if safari_ok and player.controls_enabled and distance > 0.35 and streamer.active == target else 1)
		return
	for dir in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
		player.debug_move = dir
		for i in 12:
			await physics_frame
		player.debug_move = Vector2.ZERO
		distance = maxf(distance, start.distance_to(player.global_position))
		if distance > 0.35:
			break
	print("ARRIVAL_READY ", target, " controls=", player.controls_enabled, " distance=", distance, " area=", streamer.active)
	quit(0 if player.controls_enabled and distance > 0.35 and streamer.active == target else 1)
