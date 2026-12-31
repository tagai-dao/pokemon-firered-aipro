extends SceneTree
## Run with --headless --fixed-fps 60. Model a delayed pack at a real open
## border without replacing the player, scene, zone, or collision builder.
## Studio --delay-http requires the QA server to hold zone-route_1 until
## SPRINT_RELEASE. Otherwise simulate only the streamer's pending request.
## --continuous runs from the house door, with untouched loading and collision
## state, and records the time left between playable terrain and the border.
const WORLD := "res://scenes/world/overworld.tscn"
const NEXT := "route_1"
const EDGE := -19.5
var failures := 0
var delay_http := "--delay-http" in OS.get_cmdline_user_args()
var continuous := "--continuous" in OS.get_cmdline_user_args()
var load_start := -1
var playable := -1
var live_stream: Node

func _initialize() -> void:
	ProjectSettings.set_setting("aipro/league_online_enabled", false)
	call_deferred("_run")

func _hold_download(node: Node) -> void:
	if node.name == "Zones" and node.has_method("_in_flight"):
		if "--single-stream" in OS.get_cmdline_user_args():
			node._threads = false
		if continuous:
			live_stream = node
		elif not delay_http:
			node._web_pending[NEXT] = true

func _observe_load() -> void:
	if live_stream == null:
		return
	if load_start < 0 and (live_stream._in_flight(NEXT) or live_stream.loaded.has(NEXT)):
		load_start = Time.get_ticks_msec()
		print("SPRINT_PREFETCH")
	if playable < 0 and live_stream.loaded.has(NEXT):
		var zone = live_stream.loaded[NEXT]
		if zone.is_built and zone.get_node("World").terrain_complete:
			playable = Time.get_ticks_msec()
			print("SPRINT_TIMING prefetch_collision_ms=", playable - load_start)

func _continuous_run(stream: Node, p: Node) -> void:
	var start := Time.get_ticks_msec()
	var prior := start
	var worst := 0
	var worst_position: Vector3 = p.global_position
	var blocked := 0
	var crossing := -1
	var stage := 0
	print("SPRINT_RUN start=", p.global_position, " prefetch_started=", load_start >= 0,
		" collision_ready=", playable >= 0)
	Input.action_press("run")
	for i in 600:
		# Follow the path around the fence outside the house to the main road.
		var at: Vector3 = p.global_position
		if stage == 0 and at.z >= -2.0:
			stage = 1
		if stage == 1 and at.x >= -0.15:
			stage = 2
		if stage == 2 and at.z < EDGE and crossing < 0:
			crossing = Time.get_ticks_msec()
			print("SPRINT_TIMING crossing_ms=", crossing - start, " ready_lead_ms=", crossing - playable)
			check(playable >= 0 and playable <= crossing, "collision ready before crossing")
		if stage == 2 and at.z < EDGE - 3.0:
			check(stream.active == NEXT, "normal run entered Route 1")
			stage = 3
		if stage == 3 and at.z > EDGE + 2.0:
			stage = 4
			break
		if stream._waiting_zone == NEXT:
			blocked += 1
		p.debug_move = [Vector2.DOWN, Vector2.RIGHT, Vector2.UP, Vector2.DOWN][stage]
		await process_frame
		var now := Time.get_ticks_msec()
		if now - prior > worst:
			worst = now - prior
			worst_position = at
		prior = now
	Input.action_release("run")
	p.debug_move = Vector2.ZERO
	process_frame.disconnect(_observe_load)
	print("SPRINT_RUN finish=", p.global_position, " stage=", stage, " blocked_frames=", blocked,
		" max_frame_ms=", worst, " at=", worst_position)
	check(stage == 4 and crossing >= 0 and stream.active == "pallet_town", "normal run and return")
	if stream.loaded.has(NEXT):
		check_foliage(stream.loaded["pallet_town"], 4996)
		check_foliage(stream.loaded[NEXT], 21959)

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
	print("PASS " if ok else "FAIL ", message)

func frames(count: int) -> void:
	for i in count:
		await process_frame

func check_foliage(zone: Node, expected: int) -> void:
	var world = zone.get_node("World")
	var map: Dictionary = world.data
	var mobile: bool = root.get_node("Settings").mobile_web
	var source: String = map.get("mobile_foliage_file" if mobile else "foliage_file", "embedded")
	var cards: int = map.get("foliage_cards", []).size()
	if source.contains("mobile_foliage/"):
		expected = ceili(float(expected) / 5.0)
	var batch := zone.find_child("_FoliageCards", true, false)
	var rendered: int = batch.count if batch != null else 0
	print("SPRINT_FOLIAGE ", map.id, " source=", source, " cards=", cards, " placed=", rendered)
	check(cards == expected and rendered > 0, str(map.id) + " loaded and placed foliage")
	if "--compressed-foliage" in OS.get_cmdline_user_args():
		check(source.ends_with(".bin"), str(map.id) + " compressed foliage source")

func _run() -> void:
	print("SPRINT_BEGIN ", OS.get_cmdline_user_args())
	await frames(2)
	load("res://scripts/state/save_game.gd").enabled = false
	var game = root.get_node("Game")
	root.get_node("Settings").mobile_web = "--mobile-build" in OS.get_cmdline_user_args()
	root.get_node("Debug").no_encounters = true
	root.get_node("Debug").no_trainers = true
	game._apply_checkpoint(game.CHECKPOINTS.pallet)
	game.flags.starter_chosen = true
	game.flags.wounded_tutorial_potions = true
	node_added.connect(_hold_download)
	if continuous:
		process_frame.connect(_observe_load)
	var arrival := Time.get_ticks_msec()
	print("SPRINT_TRANSITION")
	await root.get_node("Transitions").go_to(WORLD, "start", true)
	print("SPRINT_TIMING pallet_arrival_ms=", Time.get_ticks_msec() - arrival)
	node_added.disconnect(_hold_download)
	var stream = get_first_node_in_group("zone_streamer")
	var p = game.get_player()
	if "--fixed-motion" in OS.get_cmdline_user_args():
		p.debug_physics_move = true
	print("Threaded=", stream._threads, " fixed motion=", p.debug_physics_move)
	if continuous:
		await _continuous_run(stream, p)
		await _finish()
		return
	check(stream.active == "pallet_town" and not stream.loaded.has(NEXT), "neighbour delayed")
	p.global_position = Vector3(0, 0.02, EDGE + 1.5)
	Input.action_press("run")
	p.debug_move = Vector2.UP
	await frames(36)
	print("After sprint ", p.global_position, " current=", stream.active, " phy=", p.is_physics_processing())
	check(p.global_position.z >= EDGE and p.global_position.z < EDGE + 1.45, "run up to border, do not enter unloaded geometry")
	check(stream.active == "pallet_town", "no false zone change while pending")
	var stop: float = p.global_position.z
	p.debug_move = Vector2.DOWN
	await frames(6)
	check(p.global_position.z > stop + 0.2, "reverse immediately while download is pending")
	p.global_position = Vector3(0, 0.02, EDGE + 1.5)
	if delay_http:
		p.debug_move = Vector2.UP
		await frames(20)
		check(p.global_position.z >= EDGE and stream._web_pending.has(NEXT), "actual pack pending at border")
	else:
		p.debug_move = Vector2.ZERO
		p.controls_enabled = false
		p.set_physics_process(false)
		stream._web_pending.erase(NEXT)
	var released := Time.get_ticks_msec()
	print("SPRINT_RELEASE")
	var instantiated := -1
	var terrain := -1
	var last := released
	var longest := 0
	var early := false
	var crossed := false
	for i in 1800:
		await process_frame
		var now := Time.get_ticks_msec()
		longest = maxi(longest, now - last)
		last = now
		var zone: Node = stream.loaded.get(NEXT)
		if instantiated < 0 and zone:
			instantiated = now - released
		if terrain < 0 and zone and zone.is_built and zone.get_node("World").terrain_complete:
			terrain = now - released
		if p.global_position.z < EDGE:
			early = early or terrain < 0
			if delay_http and not crossed:
				crossed = true
				print("SPRINT_TIMING pack_cross_ms=", now - released)
				p.debug_move = Vector2.ZERO
		if zone and zone.is_decorated and (not delay_http or crossed):
			print("SPRINT_TIMING instantiated_ms=", instantiated, " collision_ms=", terrain,
				" load_end_ms=", now - released, " frames=", i+1, " max_frame_ms=", longest)
			break
	if not stream.loaded.has(NEXT) or not stream.loaded[NEXT].is_decorated:
		push_error("Neighbour never finished loading")
		quit(1)
		return
	check_foliage(stream.loaded["pallet_town"], 4996)
	check_foliage(stream.loaded[NEXT], 21959)
	if delay_http:
		check(not early and crossed, "held input crosses only after streamed collisions")
		p.global_position = Vector3(0, 0.02, EDGE + 1.5)
	else:
		check(not p.controls_enabled and not p.is_physics_processing(), "loading did not re-enable controls held by menu")
	p.controls_enabled = true
	p.set_physics_process(true)
	var world = stream.loaded[NEXT].get_node("World")
	stream.loaded[NEXT].is_decorated = false
	world.terrain_complete = false
	p.debug_move = Vector2.UP
	await frames(35)
	print("Terrain delay ", p.global_position)
	check(p.global_position.z >= EDGE, "built but missing tree collisions stays gated")
	var ready_at := Time.get_ticks_msec()
	world.terrain_complete = true
	for i in 32:
		await process_frame
		if p.global_position.z < EDGE:
			print("SPRINT_TIMING terrain_cross_ms=", Time.get_ticks_msec() - ready_at, " frames=", i+1)
			await frames(31-i)
			break
	check(p.global_position.z < EDGE - 1.0 and stream.active == NEXT, "resume held run after collisions ready")
	stream.loaded[NEXT].is_decorated = true
	p.debug_move = Vector2.DOWN
	await frames(46)
	check(p.global_position.z > EDGE + 1.0 and stream.active == "pallet_town", "cross back after loading")
	Input.action_release("run")
	p.debug_move = Vector2.ZERO
	await frames(40)
	arrival = Time.get_ticks_msec()
	await root.get_node("Transitions").go_to_at(WORLD, Vector3(0, 0.02, -24))
	print("SPRINT_TIMING point_arrival_ms=", Time.get_ticks_msec() - arrival)
	stream = get_first_node_in_group("zone_streamer")
	check(stream._booted and stream.active == NEXT and stream.loaded.has(NEXT), "coordinate arrival prepares destination before control returns")
	await _finish()

func _finish() -> void:
	await frames(120)
	if not OS.has_feature("web"):
		await preload("compact.gd").settle(self)
	print("SPRINT_STREAM failures=", failures)
	quit(1 if failures else 0)
