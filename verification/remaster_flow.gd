extends SceneTree

var _failed := false


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		printerr("CHECK FAILED: ", message)


func _shot(name: String) -> void:
	if not OS.get_cmdline_user_args().has("screenshot"):
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("/tmp/pba-remaster2-" + name + ".png")


func _run() -> void:
	var game = root.get_node("Game")
	var battle = root.get_node("Battle")
	var debug = root.get_node("Debug")
	debug.fps_on = false
	debug.no_encounters = true
	debug.no_trainers = true
	var visual := load("res://scripts/aipro_model_visual.gd")
	var bird: float = visual.pokemon_height("Pidgey", 0.3)
	var starter: float = visual.pokemon_height("Bulbasaur", 0.6)
	var large: float = visual.pokemon_height("Lapras", 1.2)
	_check(bird > 0.62 and bird < starter and starter < large, "small, medium and large models keep distinct scale")
	print("MODEL HEIGHTS Pidgey=", bird, " Bulbasaur=", starter, " Lapras=", large)
	await game.start_checkpoint("route19_surf")
	var player = game.get_player()
	game.biking = true
	await process_frame
	await process_frame
	var bicycle := player.get_node_or_null("Sprite3D/AIPROModel/Bicycle") as Node3D
	_check(is_instance_valid(bicycle) and bicycle.is_visible_in_tree(), "bicycle renders a 3D rider and frame")
	game.biking = false
	await process_frame
	await process_frame
	_check(not is_instance_valid(bicycle) or not bicycle.visible, "dismount hides the bicycle")
	_check(player.mount_up(0), "original Lapras mount works")
	player.debug_move = Vector2(0, 1)
	var wake_seen := false
	for i in range(55):
		await create_timer(0.1).timeout
		if is_instance_valid(player.mount) and player.mount.water_contact():
			var wake := player.mount.get_node_or_null("SurfWake") as MultiMeshInstance3D
			if is_instance_valid(wake) and wake.multimesh.visible_instance_count >= 3:
				wake_seen = true
				break
	player.debug_move = Vector2.ZERO
	_check(wake_seen, "Lapras enters original water and emits a multi-sample world wake")
	if OS.get_cmdline_user_args().has("screenshot"):
		player.debug_move = Vector2(0, 1)
		await create_timer(0.7).timeout
		player.debug_move = Vector2.ZERO
	await _shot("surf")
	await game.start_checkpoint("vid_misty")
	var settings = root.get_node("Settings")
	var previous_first_mon: bool = settings.first_mon
	settings.first_mon = true
	var leader: Node3D
	for actor: Node3D in get_nodes_in_group("npc"):
		if "trainer_id" in actor and actor.get("trainer_id") == "misty":
			leader = actor
			break
	_check(is_instance_valid(leader), "original Misty trainer is present")
	if not is_instance_valid(leader):
		quit(1)
		return
	var leader_model: Node = leader.get_node_or_null("Sprite3D/AIPROModel")
	_check(is_instance_valid(leader_model) and leader_model.visible, "Misty uses 3D field model")
	player = game.get_player()
	var opts: Dictionary = leader._battle_opts(player)
	battle.start_trainer_battle(leader, leader.npc_name, leader._mons(), opts)
	for i in range(45):
		await create_timer(0.12).timeout
		if current_scene.find_child("GymStageLight", true, false) != null and game.get_camera_rig()._gym_shot > 0.1:
			break
	var light := current_scene.find_child("GymStageLight", true, false)
	_check(battle.in_battle and is_instance_valid(light), "original gym battle creates the 3D stage")
	_check(game.get_camera_rig()._gym_shot > 0.1, "gym camera blends in")
	for i in range(55):
		if not battle._intro:
			break
		await create_timer(0.12).timeout
	_check(battle.in_battle and not battle._intro, "gym intro reaches real-time combat")
	settings.first_mon = previous_first_mon
	if OS.get_cmdline_user_args().has("screenshot"):
		await create_timer(0.55).timeout
	await _shot("gym")
	print("REMASTER FLOW wake=", wake_seen, " gym=", is_instance_valid(light), " zone=", game.event_zone(player))
	await preload("compact.gd").settle(self)
	quit(1 if _failed else 0)
