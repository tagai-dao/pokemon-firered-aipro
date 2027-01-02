extends Node











const AsyncAssets: = preload("res://scripts/async_assets.gd")
const WorldBuilderScript: = preload("res://scripts/world/world_builder.gd")
const SignPost := preload("res://scripts/world/sign_post.gd")
const PokemonSprites: = preload("res://scripts/pokemon_sprites.gd")
const Props := preload("res://scripts/world/props.gd")

signal zone_changed(zone_id: String, zone_name: String)

@export_file("*.json") var world_file: = "res://data/world.json"


@export var neighbor_range: = 64.0


@export var unload_margin: = 18.0

const URGENT_RANGE: = 14.0
const RUN_LOOKAHEAD := 10.0
const RUN_THRESHOLD := 5.0

@export var announce: = true

var _place_card: Control

var atlas: = {}
var zones: = {}
var loaded: = {}
var _loading: = {}
var _code_hold := {}
var _last_instantiated_frame: = -1
var _sprites_loading: = {}
var _pending: = {}
var _web_pending := {}
var _retry_after := {}
var active: = ""
var _booted: = false
var _preparing: = ""
var _prep_keep: Array = []
var _blocked_zone := ""
var _waiting_zone: = ""
var _waiting_toast_t: = 0.0

var debug_goto: = ""


var _threads: = OS.has_feature("threads")


func _exit_tree() -> void :
	AsyncAssets.abandon(_loading.values())
	_loading.clear()
	_code_hold.clear()
	WorldBuilderScript.drain_prefetch()
	AsyncAssets.finish_abandoned()


func _ready() -> void :
	add_to_group("zone_streamer")
	if Settings.mobile_web:
		neighbor_range = minf(neighbor_range, 36.0)
		unload_margin = minf(unload_margin, 10.0)
	elif OS.has_feature("web"):
		neighbor_range = minf(neighbor_range, 44.0)
	var title_layer: = CanvasLayer.new()
	title_layer.layer = 5
	add_child(title_layer)
	_place_card = preload("res://scripts/ui/place_name_card.gd").new()
	title_layer.add_child(_place_card)
	atlas = JSON.parse_string(FileAccess.get_file_as_string(world_file))
	for z in atlas.zones:
		zones[z.id] = z

	for id in zones:
		for n in zones[id].neighbors:
			if not zones.has(n):
				push_warning("zones: %s lists neighbour %s, which no zone defines (yet)" % [id, n])
	P1Prof.note("streamer: %d zones in atlas" % zones.size())
	_boot.call_deferred()




func _boot() -> void :
	if Transitions.busy():
		return
	var p: Node3D = Game.get_player()
	var spawn: String = await prepare(Transitions.pending_spawn)
	Transitions.pending_spawn = spawn
	if p:
		Transitions.place_player(p)




func prepare(spawn: String, report := Callable()) -> String:
	_blocked_zone = ""
	_waiting_zone = ""
	_waiting_toast_t = 0.0
	if not OS.has_feature("web"):
		_reap_all()
	var _p1_t0: = Time.get_ticks_usec()
	var zid := ""
	if Transitions.pending_point.is_finite():
		zid = _zone_at(Transitions.pending_point, 0.0)
		if zid == "":
			# An invalid coordinate must not override the fallback spawn.
			Transitions.pending_point = Vector3.INF
	else:
		for z in atlas.zones:
			if spawn != "" and z.spawns.has(spawn):
				zid = z.id
	if zid == "":
		zid = atlas.start.zone
		spawn = atlas.start.spawn
	_preparing = zid
	if not loaded.has(zid):
		var download_start := Time.get_ticks_usec()
		await WebRegion.ensure("zone-" + zid)
		P1Prof.span("zone %s pack wait" % zid, Time.get_ticks_usec() - download_start)
		if report.is_valid():
			report.call(0.64)
		var _p1_load: = Time.get_ticks_usec()
		var packed: PackedScene = await _arrival_scene(zid)
		if packed == null:
			_preparing = ""
			push_error("zones: cannot load arrival %s" % zid)
			return spawn
		await _add_zone(zid, packed)
		P1Prof.span("zone prepare %s load+instantiate" % zid, Time.get_ticks_usec() - _p1_load)





	if report.is_valid():
		report.call(0.72)
	var at := _arrival_position(zid, spawn)
	if at.is_finite():
		Transitions.preview_terrain(at)
	# A gate can belong to the town while its exit stands on the next
	# map. Keep the marker's owner and require the terrain under the player.
	var landing := zid
	var nearby := _arrival_neighbours(zid, at)
	if at.is_finite() and not _contains(zid, Vector2(at.x, at.z)):
		var ground := _zone_at(at, 0.0)
		if ground != "":
			landing = ground
			nearby.erase(ground)
			nearby.push_front(ground)
	for n in nearby:
		if not loaded.has(n):
			WebRegion.request_destination("zone-" + str(n), n != landing)
	if not loaded[zid].is_built or not loaded[zid].is_decorated:
		var _p1_build: = Time.get_ticks_usec()
		var _p1_f: = Engine.get_frames_drawn()
		var w: Node = loaded[zid].get_node_or_null("World")
		if w and w.has_method("boost_build"):
			w.boost_build()
		if not loaded[zid].is_built:
			await loaded[zid].built
		if report.is_valid():
			report.call(0.82)
		await _wait_for_terrain(loaded[zid])
		P1Prof.step("zone", "%s await terrain" % zid, _p1_build, _p1_f)



	if report.is_valid():
		report.call(0.90)
	var border_start := Time.get_ticks_usec()
	await _prepare_neighbours(nearby, landing)
	P1Prof.span("zone %s borders" % zid, Time.get_ticks_usec() - border_start)
	if report.is_valid():
		report.call(0.97)
	preload("res://scripts/world/spawn_queue.gd").flush()

	var pw: Node = loaded[zid].get_node_or_null("World")
	if not OS.has_feature("web") and not Settings.mobile_web and pw != null and pw.has_method("prewarm_programs"):
		var _p1_pw: = Time.get_ticks_usec()
		await pw.prewarm_programs()
		P1Prof.span("zone prepare %s prewarm" % zid, Time.get_ticks_usec() - _p1_pw)
	_preparing = ""
	_set_active(landing if _collision_ready(landing) else zid, false)
	_prep_keep.clear()
	_booted = true
	P1Prof.span("zone prepare %s TOTAL" % zid, Time.get_ticks_usec() - _p1_t0)
	P1Prof.snapshot("zone %s ready" % zid)
	return spawn




func _arrival_scene(id: String) -> PackedScene:
	var path: String = zones[id].scene
	if _threads or OS.has_feature("web"):
		return await AsyncAssets.resource(path)
	return load(path)


func _wait_for_terrain(zone: Node) -> void:
	var world := zone.get_node_or_null("World")
	if (OS.has_feature("web") or Settings.mobile_web) and world is WorldBuilderScript:
		if not world.terrain_complete:
			await world.terrain_ready
	elif not zone.is_decorated:
		await zone.decorated

func _arrival_position(zid: String, spawn: String) -> Vector3:
	if Transitions.pending_point.is_finite():
		return Transitions.pending_point
	for sp in get_tree().get_nodes_in_group("spawn_point"):
		if sp.name == spawn and loaded.has(zid) and loaded[zid].is_ancestor_of(sp):
			return sp.global_position
	return Vector3.INF


func _arrival_neighbours(zid: String, at: Vector3) -> Array:
	var nearby := []
	if not at.is_finite():
		return nearby
	# Compile the closest visible scenery under the transition. More
	# distant zones are built on approach, with collision checks at the edge.
	var visible_range := 18.0 if OS.has_feature("web") else URGENT_RANGE
	for n: String in zones[zid].neighbors:
		if not zones.has(n) or _rect_dist(n, at) > minf(visible_range, neighbor_range):
			continue
		nearby.append(n)
	nearby.sort_custom(func(a, b): return _rect_dist(a, at) < _rect_dist(b, at))
	return nearby

func _prepare_neighbours(nearby: Array, landing: String) -> void:
	for n: String in nearby:
		if OS.has_feature("web") and not loaded.has(n):
			if n == landing:
				# Promote a pending prefetch and stay in the transition through
				# retries. A scenic neighbour can still finish during play.
				await WebRegion.ensure("zone-" + n)
			elif _in_flight(n) or not await WebRegion.ensure("zone-" + n, true, Time.get_ticks_msec()):
				continue
			await get_tree().process_frame
		_prep_keep.append(n)
		if not loaded.has(n):
			var waited: = 0
			while _in_flight(n) and waited < 90:
				await get_tree().process_frame
				waited += 1
				if loaded.has(n):
					break
			if not loaded.has(n):
				var packed: PackedScene = await _arrival_scene(n)
				if packed == null:
					continue
				await _add_zone(n, packed)
		if not loaded.has(n):
			continue
		var z: Node = loaded[n]
		var w: Node = z.get_node_or_null("World")
		if w != null and w.has_method("boost_build"):
			w.boost_build()
		await _wait_for_terrain(z)



func teleport(spawn: String) -> void :
	var p: Node3D = Game.get_player()
	if p == null:
		return
	Transitions.pending_spawn = await prepare(spawn)
	Transitions.place_player(p)


func _collision_ready(id: String) -> bool:
	var zone: Node = loaded.get(id)
	if zone == null or not zone.is_built:
		return false
	if zone.is_decorated:
		return true
	# Trees and canopy still install colliders after 'built'. Do not wait
	# for purely visual flowers, scatter or light shafts.
	var world := zone.get_node_or_null("World")
	return not (world is WorldBuilderScript) or world.terrain_complete


func blocks_step(pos: Vector3, motion: Vector3) -> bool:
	_blocked_zone = ""
	if not _booted or _preparing != "":
		return true
	# The displayed zone has a 1 m hysteresis. Use the physical boundary
	# and the leading edge of the player's capsule for collision checks.
	motion.y = 0.0
	var next := pos + motion + motion.normalized() * 0.35
	var target := _zone_at(next, 0.0)
	if target == "" or _collision_ready(target):
		return false
	_blocked_zone = target
	return true


func _process(_d: float) -> void :
	if not _doomed.is_empty() or not _trim_work.is_empty():
		_advance_cleanup.call_deferred()
	if debug_goto != "" and _booted:
		var target: = debug_goto
		debug_goto = ""
		teleport(target)
	_poll_loading()
	if not _booted or _preparing != "":
		return
	var p: Node3D = Game.get_player()
	if p == null:
		return
	var here: = _zone_at(p.global_position)
	if here != "" and here != active and _collision_ready(here):
		_set_active(here, announce)
	if not Settings.mobile_web or not Transitions.busy():
		_request_nearby(p)
	_unload_far(p.global_position)

	var target := _blocked_zone if _blocked_zone != "" else here
	_blocked_zone = ""
	if target != "" and not Transitions.busy() and _preparing == "" and not _collision_ready(target):
		if _waiting_zone != target:
			# Promote any in-flight background download, including shared kits.
			WebRegion.request_destination("zone-" + target)
		if not loaded.has(target) and not _in_flight(target):
			_start_load(target, true)
		if _waiting_zone != target:
			_waiting_zone = target
			_waiting_toast_t = 0.15
		_waiting_toast_t -= _d
		if _waiting_toast_t <= 0.0:
			_waiting_toast_t = 1.4
			var hud: Node = Game.get_hud()
			if hud != null and hud.has_method("show_toast"):
				hud.show_toast("Loading %s…" % LocalLanguage.text(zones[target].name), 1.8)
	elif _waiting_zone != "":
		# Only probe if an external reposition already put us inside the
		# loaded area. Backing away from the edge must never move the player.
		if here == _waiting_zone and not Transitions.busy() and _collision_ready(here):
			_unstuck_player(p)
		_waiting_zone = ""
		_waiting_toast_t = 0.0


	for id in loaded:
		var z: Node = loaded[id]
		if not z.is_decorated:
			var w: Node = z.get_node_or_null("World")
			if w != null and "urgent" in w:
				w.urgent = not _collision_ready(id) and _rect_dist(id, p.global_position) < URGENT_RANGE


func _rect(id: String) -> Rect2:
	var r: Array = zones[id].rect
	return Rect2(r[0], r[1], r[2], r[3])




func _regions(id: String) -> Array:
	return zones[id].get("regions", [zones[id].rect])


func _contains(id: String, pt: Vector2, margin: = 0.0) -> bool:
	for r: Array in _regions(id):
		if Rect2(r[0], r[1], r[2], r[3]).grow(margin).has_point(pt):
			return true
	return false


func _rect_dist(id: String, pos: Vector3) -> float:
	var p: = Vector2(pos.x, pos.z)
	var best: = INF
	for r: Array in _regions(id):
		var bounds: = Rect2(r[0], r[1], r[2], r[3])
		best = minf(best, p.distance_to(Vector2(clampf(p.x, bounds.position.x, bounds.end.x), clampf(p.y, bounds.position.y, bounds.end.y))))
	return best


func _zone_at(pos: Vector3, active_margin := 1.0) -> String:
	var pt: = Vector2(pos.x, pos.z)

	if active != "" and _contains(active, pt, active_margin):
		return active
	for id in zones:
		if _contains(id, pt):
			return id
	return ""





const DEFAULT_ENV: = "res://resources/look/overworld_env.tres"
const GROUND_TINTS: = {"tint_a": Color(0.95, 1.0, 0.88), "tint_b": Color(0.76, 0.90, 0.72), "tint_c": Color(1.0, 0.98, 0.76)}
const GROUND_DESATURATE: = 0.0

func _apply_look(id: String) -> void :
	var look: Dictionary = zones[id].get("look", {})
	var ow: = get_parent()
	var env: = ow.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if env:
		var path: = String(look.get("env", ""))
		var next_env: Environment = load(path if path != "" and ResourceLoader.exists(path) else DEFAULT_ENV)
		# Crossing the 0.001 threshold for solar fog scattering compiles
		# another variant of every lit material. Keep dim town fog just
		# above that threshold on Web, retaining the route shaders.
		if OS.has_feature("web") and next_env and next_env.fog_enabled:
			next_env.fog_sun_scatter = maxf(next_env.fog_sun_scatter, 0.0011)
		if env.environment != next_env:
			env.environment = next_env



		var fd: = float(look.get("fog_density", -1.0))
		var fs: = float(look.get("fog_scale", 1.0))
		if env.environment and fd >= 0.0:
			env.environment.fog_density = fd
		var tod: = get_tree().get_first_node_in_group("time_of_day")
		if tod and tod.has_method("set_zone_fog"):
			tod.set_zone_fog(fd, fs)
	var ground: = ow.get_node_or_null("Ground") as MeshInstance3D
	if ground and ground.mesh and ground.mesh.get_surface_count() > 0:
		var gm: = ground.mesh.surface_get_material(0)
		if gm is ShaderMaterial:
			var g: Dictionary = look.get("ground", {})
			for key in GROUND_TINTS:
				var c: Variant = g.get(key, null)
				gm.set_shader_parameter(key, Color(String(c)) if c != null else GROUND_TINTS[key])
			gm.set_shader_parameter("desaturate", float(g.get("desaturate", GROUND_DESATURATE)))
	var sun: = ow.get_node_or_null("Sun")
	if sun and "base_energy" in sun:
		sun.base_energy = float(look.get("sun_energy", 1.22))

	var rig: = get_tree().get_first_node_in_group("camera_rig")
	if rig and rig.has_method("set_zone_distance"):
		rig.set_zone_distance(float(look.get("camera_distance", 0.0)))

	if rig and rig.has_method("set_zone_camera"):
		rig.set_zone_camera(float(look.get("camera_yaw", 0.0)), float(look.get("camera_pitch", 0.0)))


	if rig and rig.has_method("set_zone_camera_near"):
		var rc: Array = look.get("camera_pitch_range", [])
		var near_rect: = Rect2(float(rc[0]), float(rc[1]), float(rc[2]), float(rc[3])) if rc.size() == 4 else Rect2()
		rig.set_zone_camera_near(float(look.get("camera_pitch_near", 0.0)), near_rect)

	if rig and rig.has_method("set_zone_far"):
		rig.set_zone_far(float(look.get("camera_far", 0.0)))


	if env and env.environment:
		Settings.apply_quality_env(env.environment)



func active_look() -> Dictionary:
	return zones.get(active, {}).get("look", {})



func active_field() -> String:
	return String(zones.get(active, {}).get("field", ""))



func active_name() -> String:
	return String(zones.get(active, {}).get("name", ""))


func _set_active(id: String, _show_name: bool) -> void :
	SpikeLog.mark("zone_border:%s" % id)
	var _p1_look: = Time.get_ticks_usec()
	_apply_look(id)
	P1Prof.span("streamer _set_active %s _apply_look" % id, Time.get_ticks_usec() - _p1_look)
	active = id
	Game.flags["visited_" + id] = true

	if id == "viridian_forest":
		AnalyticsBeats.beat_once("forest_entered")
	elif id == "pewter_city":
		AnalyticsBeats.beat_once("pewter_reached")
	zone_changed.emit(id, zones[id].name)
	if announce:
		_place_card.request(id, zones[id].name)
	_apply_canopies()
	_apply_backdrops()
	print("[zones] active: %s (loaded: %s)" % [id, ", ".join(loaded.keys())])





func _approach_point(player: Node3D) -> Vector3:
	# Expensive shader links can outlast the usual approach to the next
	# town. Look ahead only while running, inside the unload boundary.
	if not Settings.compact_web or not player is CharacterBody3D or Transitions.busy():
		return Vector3.INF
	var motion: Vector3 = player.velocity
	motion.y = 0.0
	if motion.length_squared() <= RUN_THRESHOLD * RUN_THRESHOLD:
		return Vector3.INF
	return player.global_position + motion.normalized() * minf(RUN_LOOKAHEAD, unload_margin)


func _near_enough(id: String, distance: float, ahead: Vector3) -> bool:
	if zones[id].has("stream_radius"):
		return distance <= minf(neighbor_range, float(zones[id].stream_radius))
	if distance <= neighbor_range:
		return true
	return ahead.is_finite() and _rect_dist(id, ahead) <= neighbor_range


func _request_nearby(player: Node3D) -> void :
	if active == "":
		return
	var pos := player.global_position
	var ahead := _approach_point(player)
	for n in [active] + Array(zones[active].neighbors):
		if not zones.has(n) or loaded.has(n) or _in_flight(n):
			continue
		var distance := _rect_dist(n, pos)
		if n != active and not _near_enough(n, distance, ahead):
			continue
		if OS.has_feature("web") and distance > 18.0 and _behind_camera(n):
			continue
		if Time.get_ticks_msec() >= int(_retry_after.get(n, 0)):
			_start_load(n)


# Do not start a large rear-facing area just because it is a direct neighbour.
# Inside the approach margin always stream, even when walking backwards.
func _behind_camera(id: String) -> bool:
	var cam := get_viewport().get_camera_3d()
	if not cam:
		return false
	for r: Array in _regions(id):
		for x in [r[0], r[0] + r[2]]:
			for z in [r[1], r[1] + r[3]]:
				if not cam.is_position_behind(Vector3(x, 0.0, z)):
					return false
	return true


func _unstuck_player(p: Node3D) -> void :
	if not (p is PhysicsBody3D):
		return
	var body: PhysicsBody3D = p
	var probe: Transform3D = body.global_transform
	probe.origin.y += 0.25
	if not body.test_move(probe, Vector3.ZERO, null, 0.001, true):
		return
	var origin: Vector3 = body.global_position
	for radius in range(1, 15):
		var r: float = float(radius)
		for i in 16:
			var angle: float = TAU * float(i) / 16.0
			var candidate: Vector3 = origin + Vector3(cos(angle) * r, 0.0, sin(angle) * r)
			var xform: Transform3D = body.global_transform
			xform.origin = candidate + Vector3.UP * 0.25
			if not body.test_move(xform, Vector3.ZERO, null, 0.001, true):
				body.global_position = candidate
				return





func _apply_canopies() -> void :
	for zid in loaded:
		var z: Node = loaded[zid]
		if z.has_method("set_canopy_visible"):
			z.set_canopy_visible(zid != active)




func _apply_backdrops() -> void :
	for zid in loaded:
		var z: Node = loaded[zid]
		if z.has_method("set_backdrop_visible"):
			z.set_backdrop_visible(zid == active)


func _start_load(id: String, required := false) -> void :
	_web_pending[id] = true
	if not await WebRegion.ensure("zone-" + id, not required):
		_web_pending.erase(id)
		_retry_after[id] = Time.get_ticks_msec() + 15000
		return
	_retry_after.erase(id)
	if not is_inside_tree():
		_web_pending.erase(id)
		return
	var scripts := await AsyncAssets.prime_scene_scripts(zones[id].scene)
	_web_pending.erase(id)
	if not is_inside_tree() or loaded.has(id):
		return
	_loading[id] = zones[id].scene
	_code_hold[id] = scripts
	if _threads:
		ResourceLoader.load_threaded_request(zones[id].scene)
		if not zones[id].get("custom_terrain", false):
			WorldBuilderScript.prefetch("res://data/maps/%s.json" % id)
	else:


		_loading.erase(id)
		# On single-threaded Web, do not synchronously load every nearby
		# scene in the frame that its pack becomes available.
		_pending[id] = zones[id].scene


func _load_order(queue: Dictionary) -> Array:
	var order := queue.keys()
	var first := _blocked_zone if _blocked_zone != "" else _waiting_zone
	if order.size() > 1 and queue.has(first):
		order.erase(first)
		order.push_front(first)
	return order


# Sign collision must exist when the zone joins the tree. Its GLBs are
# referenced by string, so loading the PackedScene alone doesn't prepare them.
func _sign_models(scene: PackedScene) -> Array:
	var paths := {}
	var state := scene.get_state()
	for i in state.get_node_count():
		var sign := false
		var model := ""
		var flag := ""
		for j in state.get_node_property_count(i):
			match state.get_node_property_name(i, j):
				&"script": sign = state.get_node_property_value(i, j) == SignPost
				&"model": model = state.get_node_property_value(i, j)
				&"hidden_by_flag": flag = state.get_node_property_value(i, j)
		if not sign or model.is_empty() or (flag != "" and Game.flags.get(flag, false)):
			continue
		var detail := SignPost.coast_detail(state.get_node_name(i), model)
		var path := "res://assets/coast/" + detail + ".glb" if detail != "" else SignPost.Props.model_path(model)
		if not ResourceLoader.has_cached(path) and ResourceLoader.exists(path):
			paths[path] = true
	return paths.keys()


func _poll_loading() -> void :
	var p: Node3D = Game.get_player()
	var pos: = p.global_position if p else Vector3.INF


	for id in _load_order(_pending):
		if not _in_range(id, pos):
			continue
		if loaded.has(id):
			_code_hold.erase(id)
			_pending.erase(id)
			continue
		# A single-threaded build must not read, instantiate and start
		# multiple terrain builders in the same frame.
		if OS.has_feature("web") and id != _blocked_zone and id != _waiting_zone:
			for building in loaded:
				if not _collision_ready(building):
					return
		var request = _pending[id]
		var scene: PackedScene
		if request is String:
			scene = ResourceLoader.load(request)
			_code_hold.erase(id)
			if scene and OS.has_feature("web"):
				_pending[id] = {"scene": scene, "models": _sign_models(scene), "hold": []}
				return
		else:
			scene = request.scene
			# Decode at most one board per frame. Dropping a distant request
			# releases these temporary references along with its scene.
			if not request.models.is_empty():
				request.hold.append(load(request.models.pop_back()))
				return
		_pending.erase(id)
		if scene:
			_add_zone(id, scene)
		return
	for id in _load_order(_loading):
		var path: String = _loading[id]
		var st: = ResourceLoader.load_threaded_get_status(path)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			if not _in_range(id, pos):
				continue
			if not WorldBuilderScript.prefetch_done("res://data/maps/%s.json" % id):
				continue
			_loading.erase(id)
			_code_hold.erase(id)
			# Arrival may have installed this zone while its prefetch was in flight.
			var _p1_get: = Time.get_ticks_usec()
			var _p1_scene: PackedScene = ResourceLoader.load_threaded_get(path)
			if loaded.has(id):
				WorldBuilderScript.forget_prefetch("res://data/maps/%s.json" % id)
			elif _p1_scene != null:
				P1Prof.span("streamer threaded_get %s" % id, Time.get_ticks_usec() - _p1_get)
				_add_zone(id, _p1_scene)
				return
		elif st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_loading.erase(id)
			_code_hold.erase(id)
			push_error("zones: failed to load %s" % path)


func _in_flight(id: String) -> bool:
	return _web_pending.has(id) or _loading.has(id) or _pending.has(id) or _sprites_loading.has(id)


func _in_range(id: String, pos: Vector3) -> bool:
	if id == active or id == _preparing or _prep_keep.has(id) or not pos.is_finite():
		return true
	# Continue an already requested load through bends in the road.
	var lead := minf(RUN_LOOKAHEAD, unload_margin) if Settings.compact_web else 0.0
	return _rect_dist(id, pos) <= neighbor_range + lead


func _add_zone(id: String, scene: PackedScene) -> void :
	while _sprites_loading.has(id):
		await get_tree().process_frame
	if loaded.has(id):
		return
	_sprites_loading[id] = true
	# A quick U-turn must not instantiate a second copy of a half-retired
	# town. Drain only on re-entry, in slices, before claiming its sprites.
	while OS.has_feature("web") and is_instance_valid(_doomed_ids.get(id)):
		_advance_cleanup()
		if is_instance_valid(_doomed_ids.get(id)):
			await get_tree().process_frame
			if not is_inside_tree():
				_sprites_loading.erase(id)
				return
	await Encounters.prepare_scene(scene, "zone:" + id)
	if not is_inside_tree():
		_sprites_loading.erase(id)
		return
	while _last_instantiated_frame == Engine.get_process_frames():
		await get_tree().process_frame
	_last_instantiated_frame = Engine.get_process_frames()
	_sprites_loading.erase(id)
	var _p1_i: = Time.get_ticks_usec()
	SpikeLog.mark("zone_add:%s" % id)
	if not OS.has_feature("web") and _doomed_ids.has(id):
		_reap_all()
	var z: Node3D = scene.instantiate()
	P1Prof.span("streamer _add_zone %s instantiate" % id, Time.get_ticks_usec() - _p1_i)
	loaded[id] = z



	if z.has_signal("decorated"):
		z.decorated.connect( func() -> void :
			if loaded.get(id) == z and z.has_method("set_canopy_visible"):
				z.set_canopy_visible(id != active)
			if loaded.get(id) == z and z.has_method("set_backdrop_visible"):
				z.set_backdrop_visible(id == active))



	if id == "route_1" and z.has_signal("built"):
		z.built.connect( func() -> void :
			await get_tree().physics_frame
			if loaded.get(id) == z and is_instance_valid(z):
				Game.spawn_tutorial_wounded_in(z), CONNECT_ONE_SHOT)
	if get_parent().is_node_ready():
		var _p1_a: = Time.get_ticks_usec()
		get_parent().add_child(z)
		P1Prof.span("streamer _add_zone %s add_child" % id, Time.get_ticks_usec() - _p1_a)
	else:
		get_parent().add_child.call_deferred(z)






func _unload_far(pos: Vector3) -> void :
	if active == "":
		return
	var keep: = [active]
	if not Settings.mobile_web and not OS.has_feature("web"):
		keep.append_array(zones[active].neighbors)
	if _preparing != "":
		keep.append(_preparing)
	keep.append_array(_prep_keep)
	var free_at: = neighbor_range + unload_margin
	# Long jumps can leave an already-loaded neighbour forever outside
	# _poll_loading's range. Retire that request with its map prefetch.
	# Do not discard the nearby target of an in-progress transition.
	if not Transitions.busy():
		for id in _pending.keys():
			if not keep.has(id) and _rect_dist(id,pos) > free_at:
				_pending.erase(id)
				_code_hold.erase(id)
		var retired := false
		for id in _loading.keys():
			if keep.has(id) or _rect_dist(id,pos) <= free_at:
				continue
			AsyncAssets.abandon([_loading[id]])
			_loading.erase(id)
			_code_hold.erase(id)
			WorldBuilderScript.forget_prefetch("res://data/maps/%s.json" % id)
			retired = true
		if retired:
			AsyncAssets.release_abandoned()
	for id in loaded.keys():
		if keep.has(id) or not loaded[id].is_decorated:
			continue
		if _rect_dist(id, pos) <= free_at:
			continue
		print("[zones] unload %s" % id)
		SpikeLog.mark("zone_unload:%s" % id)
		_doom(id, loaded[id])
		loaded.erase(id)







const REAP_MS: = 2.0
var _doomed: Array = []
var _doomed_ids: = {}
var _trim_work: Array = []
var _cleanup_frame := -1
var _cleanup_started := 0
var _cleanup_ms := REAP_MS


func _cleanup_budget(frame: int, now_usec: int) -> float:
	# Arrival and background streaming share a single slice per frame.
	if frame == _cleanup_frame:
		return 0.0
	if frame != _cleanup_frame + 1 or _cleanup_started == 0:
		_cleanup_ms = REAP_MS
	else:
		# Smooth the budget towards a tenth of the frame time on slow
		# devices. Ignore long gaps such as returning from a hidden tab.
		var interval := (now_usec - _cleanup_started) / 1000.0
		if interval < 250.0:
			_cleanup_ms = lerpf(_cleanup_ms, clampf(interval * 0.10, REAP_MS, 10.0), 0.25)
	_cleanup_frame = frame
	_cleanup_started = now_usec
	return _cleanup_ms


func _advance_cleanup() -> void:
	var budget := REAP_MS
	if OS.has_feature("web"):
		budget = _cleanup_budget(Engine.get_process_frames(), Time.get_ticks_usec())
		if budget == 0.0:
			return
		if _preparing != "" and Transitions.busy() and is_instance_valid(_doomed_ids.get(_preparing)):
			# A direct return to this town is waiting behind the fade.
			budget = 12.0
	_reap(budget)


func _doom(id: String, z: Node) -> void :
	# _reap() can span several frames. Stop the zone controller before it
	# sees a partially dismantled set of child fields or boats.
	z.set_process(false)
	_doomed_ids[id] = z
	_doomed.append([z, z.get_children()])


	var keep := PokemonSprites.party_keys(Game.party, Creatures.active_bodies() if OS.has_feature("web") else [])
	var gone: = PokemonSprites.release("zone:" + id, keep)
	print("[zones] %s: released %d species sprites" % [id, gone])


func _reap_descends(n: Node) -> bool:
	# A tree or prop can release its small mesh hierarchy in one native call.
	return n.get_child_count() > 0 and n.get_class() == "Node3D" \
			and not n.has_meta(&"_prop_source") and not n.has_meta(&"tree_card") \
			and (n.get_script() == null or n.name == "World")


func _reap(budget_ms: float) -> void:
	SpikeLog.mark("zone_reap")
	var t0 := Time.get_ticks_usec()
	while not _doomed.is_empty() and (Time.get_ticks_usec() - t0) / 1000.0 < budget_ms:
		# Snapshot each branch once. Consume from the end to avoid
		# shifting thousands of siblings or rebuilding a child list.
		var branch: Array = _doomed.back()
		var parent = branch[0]
		if not is_instance_valid(parent):
			_doomed.pop_back()
			continue
		var children: Array = branch[1]
		if children.is_empty():
			_doomed.pop_back()
			parent.free()
			continue
		var child = children.pop_back()
		if not is_instance_valid(child) or child.get_parent() != parent:
			continue
		if _reap_descends(child):
			_doomed.append([child, child.get_children()])
		else:
			child.free()
	if not _doomed.is_empty():
		return
	if not _doomed_ids.is_empty():
		_doomed_ids.clear()
		if OS.has_feature("web"):
			# A city-to-city walk keeps the overworld alive. Reclaim unused
			# resources here as well as on full scene changes.
			PokemonSprites.trim_unowned(PokemonSprites.party_keys(Game.party, Creatures.active_bodies()))
		_trim_work = Props.trim_work(OS.has_feature("web"))
	if not _trim_work.is_empty() and is_finite(budget_ms):
		Props.trim_slice(_trim_work, t0 + int(budget_ms * 1000.0))



func _reap_all() -> void :
	_reap(INF)
