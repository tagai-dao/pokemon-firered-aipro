extends SceneTree
## Run with --headless --fixed-fps 60. Model a delayed pack at a real open
## border without replacing the player, scene, zone, or collision builder.
## Studio --delay-http requires the QA server to hold zone-route_1 until
## SPRINT_RELEASE. Otherwise simulate only the streamer's pending request.
## --continuous runs from the house door, with untouched loading and collision
## state, and records the time left between playable terrain and the border.
## Add --all-zones to visit a real spawn in every overworld region, using
## the same player, world, pack cache and streaming queues until the return.
## --repeat-atlas does three complete circuits in one session and checks
## the camera's object references after each map has settled. The Chromium
## --heap-check fixture extends that run to ten full circuits.
## --city-cycle repeats the dense-city route three times and audits faders.
## --detail-budget compares Web scenery at the same camera before moving.
## --stream-buildings with --profile-frames measures movement while loading
## the adjacent city or power plant, starting with an empty neighbor queue.
const WORLD := "res://scenes/world/overworld.tscn"
const NEXT := "route_1"
const EDGE := -19.5
var failures := 0
var delay_http := "--delay-http" in OS.get_cmdline_user_args()
var continuous := "--continuous" in OS.get_cmdline_user_args()
var load_start := -1
var playable := -1
var live_stream: Node
var profile := "--profile-frames" in OS.get_cmdline_user_args()
var _samples: Array[int] = []
var _last_us := 0
var trace_load := "--trace-load" in OS.get_cmdline_user_args()
var _last_node_us := 0
var _prior_node := ""
var _first_save := 0
var _last_scale := 0.0

# Track wall-clock time, including WebGL and JavaScript work between frames.
# The fixture can run with either fixed simulation steps or the browser clock.
func _sample() -> void:
	var now := Time.get_ticks_usec()
	if not is_equal_approx(_last_scale, root.scaling_3d_scale):
		_last_scale = root.scaling_3d_scale
		print("SPRINT_SCALE frame=", Engine.get_process_frames(), " scale=", _last_scale)
	if _last_us:
		_samples.append(now - _last_us)
		if trace_load and now - _last_us > 42000:
			print("SLOW_FRAME %d %dms previous=%s" % [Engine.get_process_frames(), (now - _last_us) / 1000, _prior_node])
	_last_node_us = now
	_prior_node = "frame"
	_last_us = now

func _report(stage: String) -> void:
	if not profile or _samples.is_empty():
		return
	_samples.sort()
	var total := 0
	var long_frames := 0
	for us in _samples:
		total += us
		if us > 50000:
			long_frames += 1
	var n := _samples.size()
	print("SPRINT_STATS %s frames=%d mean=%.2f p50=%.2f p95=%.2f p99=%.2f max=%.2f over50=%d" % [
		stage, n, total / (n * 1000.0), _samples[ceili(n * 0.50)-1] / 1000.0,
		_samples[ceili(n * 0.95)-1] / 1000.0, _samples[ceili(n * 0.99)-1] / 1000.0,
		_samples[-1] / 1000.0, long_frames])
	_samples.clear()
	_last_us = Time.get_ticks_usec()

func _initialize() -> void:
	ProjectSettings.set_setting("aipro/league_online_enabled", false)
	call_deferred("_run")

func _hold_download(node: Node) -> void:
	if trace_load:
		var now := Time.get_ticks_usec()
		if now - _last_node_us > 30000:
			print("NODE_GAP %dms from %s to %s" % [(now - _last_node_us)/1000, _prior_node, node.name])
		_last_node_us = now
		_prior_node = String(node.name)
	if node.name == "Zones" and node.has_method("_in_flight"):
		if "--single-stream" in OS.get_cmdline_user_args():
			node._threads = false
		if continuous:
			live_stream = node
		elif not delay_http and "--stream-buildings" not in OS.get_cmdline_user_args():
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

func _repeat_border(stream: Node, player: Node) -> void:
	Input.action_press("run")
	for lap in 4:
		for side in [NEXT, "pallet_town"]:
			var north: bool = side == NEXT
			player.debug_move = Vector2.UP if north else Vector2.DOWN
			for frame in 240:
				await process_frame
				if (player.global_position.z - EDGE) * (-1 if north else 1) >= 3.0:
					break
			check(stream.active == side and player.controls_enabled, "repeat %d %s" % [lap+1, side])
	player.debug_move = Vector2.ZERO
	Input.action_release("run")
	_report("repeat")


# Follow both bends and the gaps in the ledges without teleporting, so
# constructing Viridian in the background competes with live player input.
func _run_north(stream: Node, player: Node) -> void:
	var blocked := 0
	var worst := 0
	var worst_at: Vector3 = player.global_position
	var previous := Time.get_ticks_msec()
	var arrived := false
	var ready_at := -1
	Input.action_press("run")
	for leg in [[Vector2.UP, -31.5], [Vector2.LEFT, -8.5], [Vector2.UP, -57.0],
			[Vector2.RIGHT, 6.9], [Vector2.UP, -83.5], [Vector2.LEFT, 0.0],
			[Vector2.UP, -112.0], [Vector2.DOWN, -100.0]]:
		var heading: Vector2 = leg[0]
		player.debug_move = heading
		var reached := false
		for step in 600:
			var at: Vector3 = player.global_position
			var distance: float = (float(leg[1]) - (at.x if heading.x else at.z)) * (heading.x + heading.y)
			if distance <= 0.0:
				reached = true
				break
			if stream._waiting_zone != "":
				blocked += 1
			if ready_at == -1 and stream.loaded.has("viridian_city"):
				var city = stream.loaded["viridian_city"]
				if city.is_built and city.get_node("World").terrain_complete:
					ready_at = Time.get_ticks_msec()
			await process_frame
			var now := Time.get_ticks_msec()
			if now - previous > worst:
				worst = now - previous
				worst_at = at
			previous = now
		print("SPRINT_LEG ", leg, " at=", player.global_position, " active=", stream.active)
		if not reached:
			check(false, "follow Route 1 to " + str(leg))
			break
		if float(leg[1]) == -112.0:
			arrived = stream.active == "viridian_city" and ready_at >= 0 and player.controls_enabled
			check(arrived, "Viridian entered with collision and controls")
	player.debug_move = Vector2.ZERO
	Input.action_release("run")
	check(arrived and stream.active == NEXT and player.controls_enabled, "return south from Viridian")
	print("SPRINT_NORTH blocked_frames=", blocked, " max_frame_ms=", worst, " at=", worst_at)
	_report("north")


# Force two reductions and two recoveries, keeping the camera and map still.
# Catch recompilation of the entire WebGL scene on a resolution change.
func _budget_cycle(settings: Node) -> void:
	# A slow device may have already reduced the automatic resolution.
	# Feed controlled timings instead of mixing them with the wall clock.
	var processing := settings.is_processing()
	settings.set_process(false)
	settings._scene_factor = 1.0
	settings._slow_time = 0.0
	settings._fast_time = 0.0
	settings.apply_render_scale()
	await frames(24)
	_report("scale_init")
	var original: float = root.scaling_3d_scale
	for i in 4:
		var slow := i < 2
		for tick in (51 if slow else 721):
			settings._update_scene_budget(0.05 if slow else 1.0 / 60.0)
		await frames(24)
		_report("scale%d" % (i+1))
		if not settings.mobile_web:
			check(is_equal_approx(root.scaling_3d_scale, original), "desktop resolution stable")
		elif i == 1:
			check(root.scaling_3d_scale < original, "scene budget reduced")
	check(is_equal_approx(root.scaling_3d_scale, original), "scene budget restored")
	settings.set_process(processing)


func _distant_zones(stream: Node, player: Node3D) -> Array:
	var stale := []
	for id in stream.loaded:
		if stream.active == id:
			continue
		if not OS.has_feature("web") and not root.get_node("Settings").mobile_web and id in stream.zones[stream.active].neighbors:
			continue
		if stream._rect_dist(id, player.global_position) > stream.neighbor_range + stream.unload_margin:
			stale.append(id)
	return stale


func _safari_population(zone: Node) -> void:
	var start := Time.get_ticks_msec()
	var populated := -1
	for frame in 60:
		if populated < 0 and zone.is_decorated:
			for body in get_nodes_in_group("wild"):
				if zone.is_ancestor_of(body):
					populated = frame
					print("SPRINT_SAFARI wild_frame=", frame, " wait_ms=", Time.get_ticks_msec() - start)
					break
		await process_frame
	check(zone.is_decorated and populated >= 0, "Safari encounters available after arrival")


func _baked_cliffs(zone: Node) -> int:
	var terraces := zone.get_node_or_null("World/_Generated/Terraces")
	if not terraces:
		return 0
	var total := 0
	for part: MeshInstance3D in terraces.find_children("Wall*", "MeshInstance3D", true, false):
		if part.mesh and part.mesh.resource_path.begins_with("res://data/web_geometry/") and "_cliff_" in part.mesh.resource_path:
			total += 1
	return total


func _check_fader_index(props: Script, zone: String) -> void:
	for name in ["_cells", "_tree_cells"]:
		var grid: Dictionary = props.get(name)
		var count := 0
		var stale := 0
		for cell in grid.values():
			count += cell.size()
			for entry in cell:
				if not is_instance_valid(entry):
					stale += 1
		print("ZONED_INDEX ", zone, " ", name, " grid=", grid.size(), " refs=", count, " stale=", stale)
		check(stale == 0, "camera index contains only live nodes")


# Keep one overworld alive through repeated eviction, rebuilding and music
# changes. Log the raw and decoded pages separately from renderer allocations.
func _revisit_maps(stream: Node) -> void:
	var game := root.get_node("Game")
	var transitions := root.get_node("Transitions")
	var bodies := root.get_node("Creatures")
	var browser := JavaScriptBridge.get_interface("window") if OS.has_feature("web") else null
	var cycle := "--city-cycle" in OS.get_cmdline_user_args()
	var repeat_atlas := "--repeat-atlas" in OS.get_cmdline_user_args()
	var all_zones := cycle or repeat_atlas or "--all-zones" in OS.get_cmdline_user_args()
	var stops := [["viridian_city","vc_center"],["pewter_city","pw_square"],["pallet_town","start"]]
	if all_zones:
		stops.clear()
		for area in stream.atlas.zones:
			if area.id == stream.atlas.start.zone:
				continue
			if area.spawns.is_empty():
				check(false, "missing spawn in " + str(area.id))
				continue
			stops.append([area.id, area.spawns[0]])
		stops.append([stream.atlas.start.zone, stream.atlas.start.spawn])
		check(stops.size() == stream.zones.size(), "every zone has a destination")
	if cycle:
		stops = stops.filter(func(item): return item[0] in ["saffron_city", "vermilion_city", "viridian_city", "pallet_town"])
		check(stops.size() == 4, "four city destinations")
	var laps := 3 if cycle or repeat_atlas else (1 if all_zones else 6)
	if repeat_atlas and "--heap-check" in OS.get_cmdline_user_args():
		laps = 10
	for lap in laps:
		for entry in stops:
			var arrival := Time.get_ticks_msec()
			await transitions.go_to(WORLD, entry[1], true, 0.15)
			var elapsed := Time.get_ticks_msec() - arrival
			var player: Node3D = game.get_player()
			check(is_instance_valid(stream) and stream.active == entry[0] and stream._collision_ready(entry[0]),
				"revisit %d %s collision" % [lap+1, entry[0]])
			check(is_instance_valid(player) and player.controls_enabled and not transitions.busy(), "revisit controls")
			if all_zones:
				check(stream._contains(entry[0], Vector2(player.position.x, player.position.z)),
					"player inside " + str(entry[0]))
				if "--audit-buildings" in OS.get_cmdline_user_args():
					preload("field_detail.gd").building_layout(self, entry[0], stream.loaded[entry[0]])
			var playable_start := _samples.size()
			var first_clear := 0
			if cycle:
				for j in 60:
					await process_frame
					if first_clear == 0 and stream._doomed.is_empty() and stream._trim_work.is_empty() \
							and _distant_zones(stream, player).is_empty():
						first_clear = j + 1
			elif all_zones and entry[0] == "safari_zone" and not root.get_node("Debug").no_encounters:
				await _safari_population(stream.loaded[entry[0]])
			else:
				await frames(60)
			var settling := 0
			for frame in 240:
				if stream._doomed.is_empty() and (not all_zones or (
						stream._trim_work.is_empty() and _distant_zones(stream, player).is_empty())):
					break
				settling += 1
				await process_frame
			if cycle and profile and _samples.size() > playable_start + 1:
				# Compare the same 59 complete intervals after control returns,
				# regardless of how long the eviction queue takes to empty.
				var times := _samples.slice(playable_start + 1, playable_start + 60)
				times.sort()
				var n := times.size()
				print("SPRINT_SETTLE zone=%s frames=%d clear=%d p50=%.2f p95=%.2f max=%.2f" % [
					entry[0], n, first_clear if first_clear > 0 else 60 + settling, times[ceili(n * 0.5) - 1] / 1000.0,
					times[ceili(n * 0.95) - 1] / 1000.0, times[-1] / 1000.0])
			check(stream._doomed.is_empty(), "finished zone eviction")
			if all_zones:
				var distant := _distant_zones(stream, player)
				check(distant.is_empty(), "no distant zones left " + str(distant))
				check(stream._trim_work.is_empty(), "finished prop cleanup")
				var props = load("res://scripts/world/props.gd")
				var sprites = load("res://scripts/pokemon_sprites.gd")
				if cycle or repeat_atlas:
					_check_fader_index(props, entry[0])
				print("SPRINT_MEMORY zone=", entry[0], " extra_frames=", settling,
					" models=", props._scenes.size(), " materials=", props._mats.size(),
					" species=", sprites._cache.size(), " cliffs=", _baked_cliffs(stream.loaded[entry[0]]),
					" orphan_nodes=", Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
			check(bodies._next.size() <= bodies.count() and bodies._tier.size() <= bodies.count(),
				"creature timers bounded by active population")
			var pages := ""
			if browser and browser.aiproPackMemory != null:
				var memory = browser.aiproPackMemory()
				pages = " mounted_bytes=%d decoded_bytes=%d" % [memory.mountedPageBytes, memory.decodedCacheBytes]
			print("SPRINT_VISIT lap=", lap+1, " zone=", entry[0], " arrival_ms=", elapsed,
				" loaded=", stream.loaded.keys(), " nodes=", get_node_count(), " bodies=", bodies.count(),
				" textures_mib=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576,
				" buffers_mib=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576, pages)
	_report("visits")


func _rapid_return(stream: Node) -> void:
	var transitions := root.get_node("Transitions")
	var first: String = stream.zones.saffron_city.spawns[0]
	var second: String = stream.zones.vermilion_city.spawns[0]
	await transitions.go_to(WORLD, first, true, 0.10)
	await frames(60)
	var old: Node = stream.loaded.saffron_city
	await transitions.go_to(WORLD, second, true, 0.10)
	check(stream.active == "vermilion_city", "left the large city")
	print("SPRINT_REENTRY cleaning=", stream._doomed_ids.has("saffron_city"),
		" outstanding=", stream._doomed.size())
	await transitions.go_to(WORLD, first, true, 0.10)
	var player: Node3D = root.get_node("Game").get_player()
	check(not is_instance_valid(old), "original city released before return")
	check(stream.active == "saffron_city" and stream._collision_ready("saffron_city"), "return city playable")
	check(not transitions.busy() and player.controls_enabled, "return controls ready")
	var copies := 0
	for node in stream.get_parent().get_children():
		if node.scene_file_path == stream.zones.saffron_city.scene:
			copies += 1
	check(copies == 1, "one copy of the destination after reentry")
	await frames(120)
	check(stream._doomed.is_empty() and stream._trim_work.is_empty(), "settled after rapid return")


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
	var cards: int = map.get("foliage_count", map.get("foliage_cards", []).size())
	if source.contains("mobile_foliage/"):
		expected = ceili(float(expected) / 5.0)
	var batch := zone.find_child("_FoliageCards", true, false)
	var rendered: int = batch.count if batch != null else 0
	print("SPRINT_FOLIAGE ", map.id, " source=", source, " cards=", cards, " placed=", rendered)
	check(cards == expected and rendered > 0, str(map.id) + " loaded and placed foliage")
	if "--compressed-foliage" in OS.get_cmdline_user_args():
		check(source.ends_with(".bin"), str(map.id) + " compressed foliage source")

func _profile_region_build(stream) -> void:
	var transitions = root.get_node("Transitions")
	var radius: float = stream.neighbor_range
	for trip in [["r16_east", "route_16", "celadon_city", -1],
			["r11_west", "route_11", "vermilion_city", 1],
			["r9_east", "route_9", "route_10", -1]]:
		# Delay neighboring loads only until control returns. Restore the
		# regular streamer, then walk back and forth on the approach road.
		stream.neighbor_range = 0.0
		await transitions.go_to(WORLD, trip[0], true, 0.12)
		var player = root.get_node("Game").get_player()
		var target: String = trip[2]
		await frames(50)
		var origin: Vector3 = player.global_position
		check(stream.active == trip[1] and player.controls_enabled and not transitions.busy(), "edge origin " + target)
		check(not stream.loaded.has(target) and not stream._in_flight(target), "cold neighbor " + target)
		print("EDGE_START ", target, " origin=", origin, " radius=", radius)
		_report("before_" + target)
		var start := Time.get_ticks_msec()
		stream.neighbor_range = radius
		var walked := 0.0
		var forward := float(trip[3])
		var direction := forward
		var ready_ms := -1
		var distance := 0.0
		var last := origin
		var in_control := true
		for frame in 1200:
			var progress: float = (player.global_position.x - origin.x) * forward
			if progress >= 2.75:
				direction = -forward
			elif progress <= 0.2:
				direction = forward
			player.debug_move = Vector2(direction, 0)
			await process_frame
			walked += last.distance_to(player.global_position)
			last = player.global_position
			distance = maxf(distance, origin.distance_to(last))
			if stream.active != trip[1] or transitions.busy() or not player.controls_enabled:
				in_control = false
			if ready_ms < 0 and stream._collision_ready(target):
				ready_ms = Time.get_ticks_msec() - start
				print("EDGE_COLLISION ", target, " ms=", ready_ms)
			if ready_ms >= 0 and stream.loaded.has(target) and stream.loaded[target].is_decorated:
				break
		player.debug_move = Vector2.ZERO
		_report("moving_" + target)
		print("EDGE_END ", target, " total_ms=", Time.get_ticks_msec() - start,
			" walked=", walked, " displacement=", distance, " ready=", ready_ms)
		check(ready_ms >= 0 and stream.loaded.has(target) and stream.loaded[target].is_decorated, "decorated target " + target)
		check(in_control and distance > 0.5, "active movement " + target)
		await frames(45)


func _run() -> void:
	print("SPRINT_BEGIN ", OS.get_cmdline_user_args())
	await frames(2)
	load("res://scripts/state/save_game.gd").enabled = false
	var game = root.get_node("Game")
	var settings := root.get_node("Settings")
	if "--mobile-build" in OS.get_cmdline_user_args():
		settings.mobile_web = true
	if profile:
		print("SPRINT_DISPLAY mobile=", settings.mobile_web, " ", settings.display_summary())
		print("SPRINT_RUNTIME quality=", settings.quality, " ticks=", Engine.physics_ticks_per_second,
			" steps=", Engine.max_physics_steps_per_frame, " compact_lights=", settings.get("web_light_limit"))
		process_frame.connect(_sample)
	if "--crowds" in OS.get_cmdline_user_args():
		seed(4646)
	root.get_node("Debug").no_encounters = "--crowds" not in OS.get_cmdline_user_args()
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
	_report("arrival")
	if not trace_load:
		node_added.disconnect(_hold_download)
	var stream = get_first_node_in_group("zone_streamer")
	var p = game.get_player()
	if "--stream-buildings" in OS.get_cmdline_user_args():
		await _profile_region_build(stream)
		await _finish()
		return
	if OS.has_feature("web") and "--detail-budget" in OS.get_cmdline_user_args():
		await preload("field_detail.gd").verify(self)
		_report("detail")
	if "--checkpoints" in OS.get_cmdline_user_args():
		var window := JavaScriptBridge.get_interface("window")
		if not window or window.aiproRecoveryEnabled != true:
			check(false, "browser checkpoint store available")
		else:
			var save = load("res://scripts/state/save_game.gd")
			game.bind_web_checkpoint()
			save.enabled = true
			save.web_recovery = true
			check(save.checkpoint_web(true), "first checkpoint")
			_first_save = int(JSON.parse_string(str(window.aiproReadCheckpoint())).saved_at_ms)
	if "--fixed-motion" in OS.get_cmdline_user_args():
		p.debug_physics_move = true
	print("Threaded=", stream._threads, " fixed motion=", p.debug_physics_move)
	if continuous:
		await _continuous_run(stream, p)
		_report("run")
		if "--repeat" in OS.get_cmdline_user_args():
			await _repeat_border(stream, p)
		if "--walk-north" in OS.get_cmdline_user_args():
			await _run_north(stream, p)
		if "--budget-cycle" in OS.get_cmdline_user_args():
			await _budget_cycle(settings)
		var args := OS.get_cmdline_user_args()
		if "--visits" in args or "--all-zones" in args or "--city-cycle" in args or "--repeat-atlas" in args:
			await _revisit_maps(stream)
		if "--rapid-return" in OS.get_cmdline_user_args():
			await _rapid_return(stream)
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
		var menu = game.get_hud().pause_menu
		check(menu.can_open(), "pause available while region is pending")
		menu.open()
		await frames(3)
		check(menu.is_open and game.menu_open and not p.controls_enabled, "network wait respects menu control lock")
		menu.close()
		check(not game.menu_open and p.controls_enabled, "closing menu restores steering")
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
	await frames(210 if _first_save else 120)
	_report("settled")
	if _first_save:
		var window := JavaScriptBridge.get_interface("window")
		var snapshot: Dictionary = JSON.parse_string(str(window.aiproReadCheckpoint()))
		check(int(snapshot.saved_at_ms) > _first_save and snapshot.scene == WORLD, "periodic checkpoint advanced")
		var at := Vector3(snapshot.pos[0], snapshot.pos[1], snapshot.pos[2])
		var player: Node3D = root.get_node("Game").get_player()
		check(at.distance_to(player.global_position) < 0.5, "checkpoint follows player after crossing")
	if "--crowds" in OS.get_cmdline_user_args():
		var live := 0
		var activated := 0
		var zones := get_nodes_in_group("spawn_zone")
		for zone in zones:
			if zone.get("_filled") == true:
				activated += 1
				for body in zone._alive:
					if is_instance_valid(body):
						live += 1
		print("SPRINT_POPULATION activated=", activated, "/", zones.size(), " alive=", live)
		check(live > 0, "wild encounters remain active")
	if not OS.has_feature("web"):
		await preload("compact.gd").settle(self)
	print("SPRINT_STREAM failures=", failures)
	quit(1 if failures else 0)
