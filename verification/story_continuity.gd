extends SceneTree
## Walks the original Oak gate and parcel route. Pass "route3" to continue through Pewter Gym.

var _checks := 0
var _players := {}
var _story_frames := 0
var _faults := {}
var _last := ""
var _last_zone := ""
var _walking_segment := false
var _extend_to_route3 := OS.get_cmdline_user_args().has("route3")
var _checkpoints: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var game = root.get_node("Game")
	var story = root.get_node("Story")
	var debug = root.get_node("Debug")
	var settings = root.get_node("Settings")
	debug.fps_on = false
	debug.auto_test_party = false
	debug.auto_dialog = true
	debug.no_encounters = true
	# Take the original loss branch consistently instead of waiting for both AI
	# combatants to exhaust PP. The game still runs the battle and its exit.
	debug.autoplay_force_lose = true
	settings.battle_tips = false
	seed(4646)
	settings.first_mon = true
	game.state.reset_new_game()
	# The built-in story autoplay begins at Oak's gate after the opening.
	game.flags["night_prologue_done"] = true
	story._auto_went_out = true
	var gender := "green" if OS.get_cmdline_user_args().has("green") else "red"
	game.state.player_gender = gender
	var save = load("res://scripts/state/save_game.gd")
	save.enabled = false
	await root.get_node("Transitions").go_to("res://scenes/world/overworld.tscn", "start", true)
	var gate := current_scene.find_child("OakStopTrigger", true, false) as Area3D
	if gate == null or not gate.ready_to_fire():
		printerr("Oak gate unavailable: ", game.flags)
		quit(1)
		return
	var start_player: Node3D = game.get_player()
	start_player.global_position = gate.global_position + Vector3(0, 0.05, 1.9)
	root.get_node("Transitions").reset_interp(start_player)
	await physics_frame
	await physics_frame
	start_player.debug_move = Vector2(0, -1)
	var autoplay_started := false
	var route_started := false
	var return_started := false
	var pewter_started := false
	var east_started := false
	var started_at := Time.get_ticks_msec()
	var frame := 0
	# Retain the 30-minute simulation ceiling, even during a full mesh audit
	# that competes for CPU and extends the wall time of the long walk.
	var wall_limit:=1200000 if _extend_to_route3 else 300000
	while frame < 60 * 1800 and Time.get_ticks_msec() - started_at < wall_limit:
		frame += 1
		await process_frame
		var dialog = get_first_node_in_group("hud")
		if dialog != null and dialog.is_choice_open():
			dialog._dlg._choice.confirm()
		if frame % 24 == 0 and dialog != null and game.state.talking:
			var confirm := InputEventAction.new()
			confirm.action = "pk_ok"
			confirm.pressed = true
			Input.parse_input_event(confirm)
			var release := InputEventAction.new()
			release.action = "pk_ok"
			release.pressed = false
			Input.parse_input_event(release)
		if not route_started and game.flags.get("rival_battle_done", false) and not story.running:
			route_started = true
			story.debug_autoplay = false
			debug.autoplay_force_lose = false
			_walking_segment = true
			_walk_to_mart(story, game)
		if not return_started and game.flags.get("has_parcel", false) and not story.running and not _walking_segment:
			return_started = true
			_walking_segment = true
			_walk_to_lab(story, game)

		if _extend_to_route3 and not pewter_started and game.flags.get("parcel_delivered", false) and not _walking_segment:
			pewter_started = true
			_walking_segment = true
			_walk_to_pewter(story, game)

		if _extend_to_route3 and not east_started and not _walking_segment and game.flags.get("boulder_badge", false) and not game.is_busy():
			east_started = true
			story._auto_busy = true
			_walking_segment = true
			_walk_to_route_three(story, game)

		for key in ["oak_stopped", "starter_chosen", "rival_battle_done", "has_parcel",
				"parcel_delivered", "has_pokedex", "trainer_camper_liam", "trainer_hiker_dudley", "boulder_badge"]:
			if not _checkpoints.has(key) and game.flags.get(key, false):
				_checkpoints.append(key)
				print("STORY BEAT ", key)
		var player: Node3D = game.get_player()
		if is_instance_valid(player):
			var scene_path := String(current_scene.scene_file_path)
			if scene_path != _last:
				_last = scene_path
				print("STORY SCENE ", scene_path)
			var current_zone: String = game.event_zone(player)
			if not current_zone.is_empty() and current_zone != _last_zone:
				_last_zone = current_zone
				print("STORY ZONE ", current_zone)
			var during_story: bool = game.state.cutscene or game.state.talking
			if during_story:
				_story_frames += 1
			if OS.get_cmdline_user_args().has("models"):
				var sprite := player.get_node("Sprite3D") as Sprite3D
				var model := sprite.get_node_or_null("AIPROModel") as Node3D
				_checks += 1
				_players[player.get_instance_id()] = true
				if model == null or not model.visible or sprite.layers != 0:
					var key := "%s cutscene=%s talking=%s" % [scene_path, game.state.cutscene, game.state.talking]
					if not _faults.has(key):
						printerr("VISUAL FALLBACK ", key)
					_faults[key] = true
		if is_instance_valid(start_player) and story.running:
			start_player.debug_move = Vector2.ZERO
		if not autoplay_started and game.flags.get("oak_stopped", false) and not story.running:
			autoplay_started = true
			story.debug_autoplay = true
		if route_started and not _walking_segment and not story.debug_autoplay and (
			not game.flags.get("has_parcel", false) or (return_started and (not _extend_to_route3 or east_started or not pewter_started or story._auto_failed != ""))):
			break
		if not is_instance_valid(player):
			# Threaded scene loaders need wall-clock time under --fixed-fps.
			OS.delay_msec(1)
		if frame == 300 and not story.running and not game.flags.get("oak_stopped", false):
			printerr("Oak gate did not fire")
			break
	var names: Array[String] = []
	for key in ["night_prologue_done", "oak_stopped", "starter_chosen", "rival_battle_done", "has_parcel",
			"parcel_delivered", "has_pokedex", "trainer_camper_liam", "trainer_hiker_dudley", "boulder_badge"]:
		if game.flags.get(key, false):
			names.append(key)
	var zone: String = game.event_zone(game.get_player())
	print("STORY RESULT ", JSON.stringify({"flags": names, "zone": zone, "money": game.state.money,
		"bag": game.bag, "gender": gender}))
	print("VISUAL CHECK ", _checks, " frames, ", _story_frames, " dialogue/cutscene frames, ",
		_players.size(), " player instances, ", _faults.size(), " fallback contexts; autoplay failure=", story._auto_failed)
	var complete: bool = game.flags.get("has_pokedex", false) and game.flags.get("parcel_delivered", false)
	if _extend_to_route3:
		complete = complete and story._auto_failed == "" and names.size() == 10 and zone == "route_3" and not story.debug_autoplay
	var visual_ok: bool = not OS.get_cmdline_user_args().has("models") or (
		_story_frames > 0 and _players.size() >= 2 and _faults.is_empty())
	print("STORY ACCEPTANCE full=", complete, " visual=", visual_ok)
	unload_current_scene()
	await process_frame
	await load("res://scripts/async_assets.gd").release_abandoned()
	await preload("compact.gd").settle(self)
	quit(0 if complete and visual_ok else 1)


func _walk_to_mart(story: Node, game: Node) -> void:
	var actor: Node3D = game.get_player()
	if has_group("coast_gallery") and actor and absf(actor.global_position.y)>.1:
		_faults["rival battle ended on the gallery stairs"] = true
		printerr("LAB LANDING ",actor.global_position)
	await story._leave_room("Lab")
	await story._await_transition()
	var p: Node3D = game.get_player()
	if is_instance_valid(p):
		await story._walk_chain(story.W_SPINE_TO_VIRIDIAN)
		var door := current_scene.find_child("Door_pokemart", true, false) as Area3D
		if is_instance_valid(door):
			var x := door.global_position.x
			var z := door.global_position.z
			await story._walk_chain([Vector2(0.0, z + 2.8), Vector2(x, z + 2.8), Vector2(x, z)])
		else:
			printerr("Could not find Viridian Poké Mart door")
	await story._await_transition()
	await story._wait_flag("has_parcel", 10.0)
	_walking_segment = false


func _walk_to_lab(story: Node, game: Node) -> void:
	await story._leave_room("PokeMart")
	await story._await_transition()
	if is_instance_valid(game.get_player()):
		var door := current_scene.find_child("Door_pokemart", true, false) as Area3D
		var chain: Array = [Vector2(door.global_position.x, door.global_position.z + 2.8), Vector2(0.0, door.global_position.z + 2.8)]
		chain.append_array(story._reversed(story.W_SPINE_TO_VIRIDIAN))
		await story._walk_chain(chain)
		var lab_door := current_scene.find_child("Door_lab", true, false) as Area3D
		if is_instance_valid(lab_door):
			var x := lab_door.global_position.x
			var z := lab_door.global_position.z
			await story._walk_chain([Vector2(0, z + 3.1), Vector2(x, z + 3.1), Vector2(x, z)])
	await story._await_transition()
	await story._wait_flag("parcel_delivered", 20.0)
	_walking_segment = false


func _walk_to_pewter(story: Node, game: Node) -> void:
	await story._leave_room("Lab")
	await story._await_transition()
	var debug := root.get_node("Debug")
	# Autoplay boost requires the flag. Hold the existing autoplay dispatcher
	# while the test takes the current west trail around the Route 2 clearing.
	story._auto_busy = true
	story.debug_autoplay = true
	debug.autoplay_boost(18)
	story._auto_boost_level = 18
	var chain: Array = story.W_SPINE_TO_VIRIDIAN.duplicate()
	chain.append_array([Vector2(0, -145), Vector2(0, -188), Vector2(0, -202.5),
		Vector2(-5.4, -202.5), Vector2(-5.4, -211.5), Vector2(-5.5, -222.0), Vector2(-5.5, -230),
		Vector2(-6.4, -230), Vector2(-6.4, -246), Vector2(-6, -247.7)])
	# Optional roadside battles can displace the player behind a ledge.
	# Keep the fixed traversal reproducible and re-enable trainers for the gym.
	var previous_no_trainers: bool = debug.no_trainers
	debug.no_trainers = true
	if is_instance_valid(game.get_player()) and await story._walk_chain(chain):
		await story._await_transition()
		var north := story._room_child("ForestSouthGate", "NorthDoor") as Node3D
		if is_instance_valid(north):
			await story._walk_chain([Vector2(north.global_position.x, north.global_position.z)])
			await story._await_transition()
			var forest := [
				Vector2(9, -271.5), Vector2(9, -275), Vector2(-2, -286.5), Vector2(-2, -291),
				Vector2(6, -295), Vector2(8, -303), Vector2(8, -308), Vector2(4, -311.5),
				Vector2(-22, -311.5), Vector2(-26.5, -313.5), Vector2(-48, -320), Vector2(-48, -324), Vector2(-43, -330),
				Vector2(-30.5, -341), Vector2(-23.5, -340.5), Vector2(-14.5, -331), Vector2(-11, -331),
				Vector2(-6, -336.5), Vector2(-6, -353.2),
			]
			if await story._walk_chain(forest):
				await story._await_transition()
				var exit := story._room_child("ForestNorthGate", "NorthDoor") as Node3D
				if is_instance_valid(exit):
					await story._walk_chain([Vector2(exit.global_position.x, exit.global_position.z)])
					await story._await_transition()
					await story._walk_chain([Vector2(-6, -368.5), Vector2(0, -368.5),
						Vector2(0, -378), Vector2(0, -386), Vector2(0, -401)])
	debug.no_trainers = previous_no_trainers
	story._auto_busy = false
	_walking_segment = false
	story.debug_autoplay = game.event_zone(game.get_player()) == "pewter_city"


func _walk_to_route_three(story: Node, game: Node) -> void:
	if game.event_zone(game.get_player()) == "pewter_gym":
		await story._leave_room("PewterGym")
		await story._await_transition()
	if game.event_zone(game.get_player()) == "pewter_city":
		await story._walk_chain([Vector2(0, -429), Vector2(44, -429), Vector2(52, -428)])
	_walking_segment = false
	story.debug_autoplay = false
	story._auto_busy = false
