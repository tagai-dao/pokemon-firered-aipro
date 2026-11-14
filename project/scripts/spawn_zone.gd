extends Node3D













@export_file("*.json") var encounter_table: = "res://data/encounters/route_1.json"


@export var size: = Vector2.ZERO
@export var radius: = 8.0
@export var max_alive: = 3
@export var respawn_min: = 20.0
@export var respawn_max: = 30.0
@export var min_player_dist: = 14.0


@export var roam_radius: = 0.0


@export var mode: = "visible"


@export var arena_size: = Vector2.ZERO
@export var arena_center: = Vector3.INF


const WATER_LAYER: = 8

const ENC: = preload("res://scripts/encounters.gd")

const BOUNDARIES: = [360.0, 1050.0]
const HALF_WINDOW: = 30.0
const DAY_MINUTES: = 1440.0
const NEAR_RANGE: = 30.0

var _alive: Array = []
var _pending: Array = []
var _sprites_ready: = false
var _filled: = false
var _win: = -1.0
var _events: Array = []


func _ready() -> void :
	await Encounters.prepare_table(encounter_table)
	_sprites_ready = true


func _physics_process(delta: float) -> void :
	if not _sprites_ready:
		return
	if Debug.no_encounters:
		return


	var zone: = get_parent().get_parent()
	if zone and zone.get("is_built") == false:
		return
	if zone and zone.get("is_decorated") == false:
		return
	var before: = _alive.size()
	_alive = _alive.filter( func(c): return is_instance_valid(c))
	for i in before - _alive.size():
		_pending.append(randf_range(respawn_min, respawn_max))
	if not _filled:
		_filled = true
		for i in max_alive:
			_spawn(false)
		return

	if (Engine.get_physics_frames() + get_instance_id()) % 8 == 0:
		_transition_tick()
	if Battle.in_battle:
		return
	for i in range(_pending.size() - 1, -1, -1):
		_pending[i] -= delta
		if _pending[i] > 0.0:
			continue
		if _live() >= max_alive or _spawn(true):
			_pending.remove_at(i)
		else:
			_pending[i] = 5.0



func _spawn(hidden_from_player: bool) -> bool:
	var e: = Encounters.roll(encounter_table, mode, Encounters.ctx_at(global_position))
	if e.is_empty():
		return false
	var pos: = _free_point(hidden_from_player)
	if pos == Vector3.INF:
		return false
	_spawn_entry(e, pos)
	return true



func _live() -> int:
	var n: = 0
	for c in _alive:
		if not c.leaving:
			n += 1
	return n



func _spawn_entry(e: Dictionary, pos: Vector3) -> Node:
	SpikeLog.mark("spawn:%s" % String(e.get("species", "?")))
	var c: = Encounters.spawn_creature(e, get_parent(), pos)
	if arena_size.x > 0.0 and arena_center.is_finite():
		var host: = get_parent()
		c.static_arena_size = arena_size
		c.static_arena_center = host.to_global(arena_center)
	if roam_radius > 0.0:
		c.wander_radius = roam_radius
	c.set_meta("enc", e)
	_alive.append(c)
	return c






static func window_boundary(minutes: float) -> float:
	var mod: = fposmod(minutes, DAY_MINUTES)
	for b in BOUNDARIES:
		if absf(mod - b) <= HALF_WINDOW:
			return minutes - mod + b
	return -1.0



static func swap_moment(now: float, boundary: float) -> float:
	return randf_range(maxf(now, boundary - HALF_WINDOW), boundary + HALF_WINDOW)




static func time_ctx(period: String) -> Dictionary:
	return {"period": period, "wet": true}



static func must_leave(entry: Dictionary, new_period: String) -> bool:
	return not ENC.eligible(entry, time_ctx(new_period))




static func newly_passing(entries: Array, mode: String, old_period: String, new_period: String, wet: bool) -> Array:
	var out: Array = []
	for e in entries:
		var m: String = e.get("mode", "both")
		if (m == mode or m == "both") and ENC.eligible(e, {"period": new_period, "wet": wet})\
		and not ENC.eligible(e, {"period": old_period, "wet": wet}):
			out.append(e)
	return out







func _transition_tick() -> void :
	var now: = Clock.minutes
	var b: = window_boundary(now)
	if b < 0.0:
		_win = -1.0
		_events.clear()
		_sweep(Clock.period())
		return
	if b != _win:
		_win = b
		_events = _plan(b)
	var new_period: = Clock.period_at(b)
	for c in _alive:
		if is_instance_valid(c) and not c.leaving and not _scheduled(c) and must_leave(c.get_meta("enc"), new_period):
			_events.append({"at": swap_moment(now, b), "creature": c})
	for i in range(_events.size() - 1, -1, -1):
		var ev: Dictionary = _events[i]
		if now < ev.at:
			continue
		if ev.has("entry"):

			if not Battle.in_battle and _live() < max_alive and _arrive(ev.entry):
				_events.remove_at(i)
			continue
		var c = ev.creature
		if not is_instance_valid(c) or c.leaving:
			_events.remove_at(i)
		elif Battle.in_battle:
			if not _fighting(c):
				c.queue_free()
				_events.remove_at(i)
		else:
			_depart(c)
			_events.remove_at(i)


func _plan(b: float) -> Array:
	var out: Array = []
	var entries: Array = Encounters.load_table(encounter_table)
	var wet: bool = Game._rain_at(global_position)
	for e in newly_passing(entries, mode, Clock.period_at(b - 1.0), Clock.period_at(b), wet):
		out.append({"at": swap_moment(Clock.minutes, b), "entry": e})
	return out


func _scheduled(c: Node) -> bool:
	for ev in _events:
		if ev.get("creature") == c:
			return true
	return false


func _fighting(c: Node) -> bool:
	return Battle.in_battle and ((is_instance_valid(Battle.wild) and Battle.wild == c) or Battle.allies.has(c))


func _sweep(period: String) -> void :
	for c in _alive:
		if is_instance_valid(c) and not c.leaving and not _fighting(c) and must_leave(c.get_meta("enc"), period):
			c.queue_free()




func _depart(c: Node) -> void :
	var p: = Game.get_player()
	if p == null or c.global_position.distance_to(p.global_position) > NEAR_RANGE:
		c.queue_free()
		return
	var swim: bool = c.combat != null and c.combat.swimmer
	c.leave_pool(Vector3.INF if swim else _nearest_grass(c.global_position))




func _arrive(e: Dictionary) -> bool:
	var pos: = _free_point(false)
	if pos == Vector3.INF:
		return false
	var p: = Game.get_player()
	var near: = p != null and pos.distance_to(p.global_position) <= NEAR_RANGE
	if near and mode != "swim":
		var g: = _nearest_grass(pos)
		if g.is_finite():
			pos = g
	var c: = _spawn_entry(e, pos)
	if near:
		c.emerge()
	return true




func _nearest_grass(at: Vector3) -> Vector3:
	var best: = Vector3.INF
	for g in get_tree().get_nodes_in_group("tall_grass"):
		var half: Vector2 = g.size / 2.0
		var p: = Vector3(clampf(at.x, g.global_position.x - half.x, g.global_position.x + half.x), at.y, 
			clampf(at.z, g.global_position.z - half.y, g.global_position.z + half.y))
		if not best.is_finite() or p.distance_to(at) < best.distance_to(at):
			best = p
	return best



func _water_rects() -> Array:
	var zone: = get_parent().get_parent() if get_parent() else null
	var w: Node = zone.get_node_or_null("World") if is_instance_valid(zone) else null
	var out: Array = []
	if w == null or not w.data:

		var mine: = Rect2(global_position.x - size.x * 0.5, global_position.z - size.y * 0.5, size.x, size.y)
		for r: Rect2 in Transitions.water_rects():
			if r.intersects(mine):
				out.append(r)
		return out
	for wt in w.data.get("water", []):
		var r: Array = wt.rect
		out.append(Rect2(r[0], r[1], r[2], r[3]))
	return out




static func sample_point(size: Vector2, radius: float, origin: Vector3) -> Vector3:
	if size.x > 0.0 and size.y > 0.0:
		return origin + Vector3(randf_range( - size.x / 2.0, size.x / 2.0), 0.0, 
			randf_range( - size.y / 2.0, size.y / 2.0))
	var a: = randf() * TAU
	var rad: = sqrt(randf()) * radius
	return origin + Vector3(cos(a) * rad, 0.0, sin(a) * rad)




func _free_point(hidden_from_player: = false) -> Vector3:
	var space: = get_world_3d().direct_space_state
	var shape: = SphereShape3D.new()
	shape.radius = 0.6
	var q: = PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collide_with_areas = false
	if mode == "swim":
		q.collision_mask = ~ WATER_LAYER
	var player: = Game.get_player()
	var water: Array = _water_rects() if mode == "swim" else []
	for attempt in 24:
		var p: Vector3
		if mode == "swim":
			if water.is_empty():
				return Vector3.INF
			var r: Rect2 = water[randi() % water.size()]
			p = Vector3(randf_range(r.position.x, r.end.x), 0.0, randf_range(r.position.y, r.end.y))
		else:
			p = sample_point(size, radius, global_position)
		p.y = Game.ground_y(p, global_position.y)
		if absf(p.y - global_position.y) > 0.6:
			continue
		if hidden_from_player and player and p.distance_to(player.global_position) < min_player_dist:
			continue
		q.transform = Transform3D(Basis(), p + Vector3(0, 0.8, 0))
		if space.intersect_shape(q, 1).is_empty():
			return p
	return Vector3.INF
