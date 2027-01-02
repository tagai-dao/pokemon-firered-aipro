@tool
extends Area3D

















@export var size: = Vector2(6, 4):
	set(v):
		size = v
		if is_inside_tree():
			_build()

@export var encounters_enabled: = true
@export var collapse_in_battle: = true
@export_file("*.json") var encounter_table: = "res://data/encounters/route_1.json"

const SHADER := preload("res://shaders/remaster_grass.gdshader")
const Remaster := preload("res://scripts/world/remaster_scenery.gd")



const TILE: = 0.8
const TUFT_PER_TILE: = 2
const WEB_GRASS_END := 52.0






const GROUND_Y: = 0.02


const PUSH_RADIUS: = 1.15
const MAX_PUSHERS: = 16
const PUSH_SCALE: = 1.6



const STEP_SECS: = 0.3
const MAX_STEPS: = 8

const STEP_LEN: = 1.0









const SHAKE_SECS: = 0.6

const RUSTLE_GAP: = 0.16


const HIDE_SECS: = 0.3
const HIDE_MARGIN: = 0.5

var _mat: ShaderMaterial


var _sent_pushers: = PackedVector4Array()
var _sent_steps: = PackedVector4Array()
var _sent_shake: = Vector4(-1, -1, -1, -1)


static var _cand_frame: = -1
static var _cand: Array = []
static var _grid: = {}
const GRID_CELL: = 16.0
var _keys: Array[int] = []
var _keys_at: = Vector3.INF
var _keys_reach: = -1.0
var _pushers_used: = 0
var _steps_live: = false
var _battle: Node
var _pushers: = PackedVector4Array()

var _steps: = PackedVector4Array()

var _walk: = {}

var _shake: = 0.0
var _shake_rate: = 1.0 / SHAKE_SECS
var _shake_at: = Vector2.ZERO
var _rustle_cd: = 0.0

var _hide: = 0.0
var _hide_rect: = Rect2()
var _hide_rate: = 1.0 / HIDE_SECS


func _ready() -> void :
	if not Engine.is_editor_hint() and encounters_enabled:
		get_node("/root/Encounters").prepare_table(encounter_table)
	_build()
	add_to_group("tall_grass")
	if Engine.is_editor_hint():
		return
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _build() -> void :
	for c in get_children():
		if String(c.name).begins_with("_gen"):
			remove_child(c)
			c.free()
	_walk.clear()
	_build_tufts()
	var cs: = CollisionShape3D.new()
	cs.name = "_gen_shape"
	var bs: = BoxShape3D.new()
	bs.size = Vector3(size.x, 1.5, size.y)
	cs.shape = bs
	cs.position.y = 0.75
	add_child(cs)



func _build_tufts() -> void :
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = Remaster.grass_mesh()
	var rng: = RandomNumberGenerator.new()
	rng.seed = hash(String(name))



	var nx: = maxi(1, ceili(size.x / TILE))
	var nz: = maxi(1, ceili(size.y / TILE))
	mm.instance_count = (nx + 1) * (nz + 1) * TUFT_PER_TILE
	var n: = 0
	for iz in nz + 1:
		for ix in nx + 1:
			for row in TUFT_PER_TILE:
				var p: = Vector3(
					- size.x / 2.0 + (ix + rng.randf_range(-0.25, 0.25)) * TILE, 
					GROUND_Y, 
					- size.y / 2.0 + (iz + (0.5 if row == 1 else 0.0) + rng.randf_range(-0.25, 0.25)) * TILE)
				var s: = rng.randf_range(0.9, 1.15)
				mm.set_instance_transform(n, Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * s), p))
				n += 1
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("sway", 0.05)
	_mat.set_shader_parameter("push_scale", PUSH_SCALE)
	_pushers.resize(MAX_PUSHERS)
	_mat.set_shader_parameter("pushers", _pushers)
	_steps.resize(MAX_STEPS)
	_mat.set_shader_parameter("steps_live", _steps_live)
	_mat.set_shader_parameter("steps", _steps)
	_mat.set_shader_parameter("shake", Vector4.ZERO)
	_mat.set_shader_parameter("hide_rect", Vector4.ZERO)
	_mat.set_shader_parameter("hide_amount", 0.0)
	var mmi: = MultiMeshInstance3D.new()
	mmi.name = "_gen_tufts"
	mmi.multimesh = mm
	if OS.has_feature("web"):
		# The shader shrinks each tuft first. Only cull the batch when
		# even its closest corner and jittered outer row are out of range.
		_mat.set_shader_parameter("fade_end", WEB_GRASS_END)
		mmi.visibility_range_end = WEB_GRASS_END + size.length() * 0.5 + 3.0 * TILE
	mmi.material_override = _mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)







func _process(delta: float) -> void :
	if Engine.is_editor_hint():
		return
	_rustle_cd = maxf(0.0, _rustle_cd - delta)
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - _shake_rate * delta)
	if _mat == null:
		return
	if _steps_live:
		_decay_steps(delta)

	if _battle == null:
		_battle = get_node_or_null("/root/Battle")
	var battle: = _battle
	_hide_step(delta, collapse_in_battle and battle != null and battle.in_battle, battle.arena_rect if battle else Rect2())
	var reach: = maxf(size.x, size.y) / 2.0 + PUSH_RADIUS
	var walkers: = _walkers_near(reach)
	var n: = 0
	for w in walkers:
		if n >= MAX_PUSHERS:
			break
		# Place the blade roots in the same XZ space as the rendered actor.
		# The middle channel is reserved for the low companion's clearance.
		var low := 0.0
		if w.is_in_group("companion") and w.has_method("model_nameplate_anchor"):
			var top: Vector3 = w.model_nameplate_anchor()
			low = 1.0 - smoothstep(0.47, 1.08, top.y - w.global_position.y - 0.27)
		_pushers[n] = _pusher(w.global_position, low)
		n += 1
	for i in range(n, _pushers_used):
		_pushers[i] = Vector4.ZERO
	_pushers_used = n

	if _pushers != _sent_pushers:
		_mat.set_shader_parameter("pushers", _pushers)
		_sent_pushers = _pushers.duplicate()
	var shake: = Vector4(_shake_at.x, _shake_at.y, 0.0, _shake)
	if shake != _sent_shake:
		_mat.set_shader_parameter("shake", shake)
		_sent_shake = shake
	if _steps != _sent_steps:
		_mat.set_shader_parameter("steps_live", _steps_live)
		_mat.set_shader_parameter("steps", _steps)
		_sent_steps = _steps.duplicate()
	if walkers.is_empty() and _walk.is_empty():
		return
	_step_walkers(walkers)




func _walkers_near(reach: float) -> Array:
	var cand: = _candidates()
	var here: = global_position
	if _keys_at != here or _keys_reach != reach:
		_keys_at = here
		_keys_reach = reach
		_keys.clear()
		for cx in range(_cell(here.x - reach), _cell(here.x + reach) + 1):
			for cz in range(_cell(here.z - reach), _cell(here.z + reach) + 1):
				_keys.append(_key(cx, cz))
	var hits: Array = []
	for k in _keys:
		var bucket = _grid.get(k)
		if bucket == null:
			continue
		for i in bucket:
			var w = cand[i]
			if is_instance_valid(w) and _near(w.global_position, here, reach):
				hits.append(i)
	if hits.size() > 1:
		hits.sort()
	var out: Array = []
	for i in hits:
		out.append(cand[i])
	return out


static func _cell(v: float) -> int:
	return int(floor(v / GRID_CELL))


static func _key(cx: int, cz: int) -> int:
	return (cx + 32768) * 65536 + (cz + 32768)






func _candidates() -> Array:
	var f: = Engine.get_process_frames()
	if f == _cand_frame:
		return _cand
	_cand_frame = f
	_cand = []
	_grid.clear()
	var p: = get_tree().get_first_node_in_group("player")
	if p is Node3D:
		_cand.append(p)
	var game: = get_node_or_null("/root/Game")
	if game:
		for c in game.companions.values():
			if is_instance_valid(c) and c is Node3D:
				_cand.append(c)
	for grp in ["wild", "npc"]:
		for w in get_tree().get_nodes_in_group(grp):
			if w is Node3D:
				_cand.append(w)
	for i in _cand.size():
		var at: Vector3 = _cand[i].global_position
		var k: = _key(_cell(at.x), _cell(at.z))
		var bucket = _grid.get(k)
		if bucket == null:
			_grid[k] = [i]
		else:
			bucket.append(i)
	return _cand





func _step_walkers(walkers: Array) -> void :
	var game: = get_node_or_null("/root/Game")
	var foot: = _footprint()
	var seen: = {}
	for w in walkers:
		if w.is_in_group("player"):
			continue
		var id: int = w.get_instance_id()
		var at: Vector3 = w.global_position
		var prev: Array = _walk.get(id, [at.x, at.z, 0.0])
		var d: = Vector2(at.x - prev[0], at.z - prev[1]).length()
		var acc: float = prev[2]

		if d > 1.0 or not foot.has_point(Vector2(at.x, at.z)):
			acc = 0.0
		else:
			acc += d
			while acc >= STEP_LEN:
				acc -= STEP_LEN
				_do_step(at, Vector3(at.x - prev[0], 0.0, at.z - prev[1]), 
					game != null and game.companions.values().has(w))
		_walk[id] = [at.x, at.z, acc]
		seen[id] = true
	for id in _walk.keys():
		if not seen.has(id):
			_walk.erase(id)





func _add_step(at: Vector3) -> void :
	var slot: = 0
	var oldest: = -1.0
	for i in MAX_STEPS:
		if _steps[i].w <= 0.0:
			slot = i
			break
		if _steps[i].z > oldest:
			oldest = _steps[i].z
			slot = i
	_steps[slot] = Vector4(at.x, at.z, 0.0, 1.0)
	_steps_live = true



func _decay_steps(delta: float) -> void :
	_steps_live = false
	for i in MAX_STEPS:
		if _steps[i].w <= 0.0:
			continue
		var age: float = _steps[i].z + delta
		if age >= STEP_SECS:
			_steps[i] = Vector4.ZERO
		else:
			_steps[i] = Vector4(_steps[i].x, _steps[i].y, age, _steps[i].w)
			_steps_live = true




func _hide_step(delta: float, active: bool, rect: Rect2) -> void :
	var target: = Rect2()
	if active and rect.has_area():
		target = rect.grow(HIDE_MARGIN)
	if target.has_area() and _footprint().intersects(target):
		_hide_rect = target
		_hide = minf(1.0, _hide + _hide_rate * delta)
	else:
		_hide = maxf(0.0, _hide - _hide_rate * delta)
	if _hide > 0.0:
		_mat.set_shader_parameter("hide_rect", Vector4(
			_hide_rect.position.x, _hide_rect.position.y, _hide_rect.end.x, _hide_rect.end.y))
		_mat.set_shader_parameter("hide_amount", _hide)
	elif _hide_rect.has_area():

		_mat.set_shader_parameter("hide_amount", 0.0)
		_hide_rect = Rect2()




func _footprint() -> Rect2:
	var g: = global_position if is_inside_tree() else position
	return Rect2(g.x - size.x / 2.0, g.z - size.y / 2.0, size.x, size.y)


func _pusher(at: Vector3, low := 0.0) -> Vector4:
	return Vector4(at.x, low, at.z, PUSH_RADIUS)


func _near(at: Vector3, here: Vector3, reach: float) -> bool:
	return absf(at.x - here.x) < reach and absf(at.z - here.z) < reach






func rustle_step(at: Vector3, dir: Vector3) -> void :
	_add_step(at)
	if _rustle_cd > 0.0:
		return
	_rustle_cd = RUSTLE_GAP
	_rustle(at, dir, -9.0)



func _do_step(at: Vector3, dir: Vector3, loud: bool) -> void :
	_add_step(at)
	if not loud or _rustle_cd > 0.0:
		return
	_rustle_cd = RUSTLE_GAP
	_rustle(at, dir, -13.0)



func _rustle(at: Vector3, dir: Vector3, db: float) -> void :
	var audio: = get_node_or_null("/root/Audio")
	if audio:
		audio.play_at("sfx/world/grass_rustle", at, db, randf_range(0.92, 1.08))
	var vfx: = get_node_or_null("/root/Vfx")
	if vfx and get_tree() and get_tree().current_scene:
		var back: = Vector3( - dir.x, 0.9, - dir.z).normalized()
		vfx.burst(at + Vector3(0, 0.25, 0) - dir.normalized() * 0.2, Color(0.42, 0.62, 0.26), 
			12, 0.6, 3.0, 0.11, 80.0, back, Vector3(0, -5, 0))



func shake(at: Vector3, secs: = SHAKE_SECS) -> void :
	_shake = 1.0
	_shake_rate = 1.0 / maxf(secs, 0.05)
	_shake_at = Vector2(at.x, at.z)


func _on_body_entered(body: Node) -> void :
	if encounters_enabled and body.has_method("enter_grass"):
		body.enter_grass(self)


func _on_body_exited(body: Node) -> void :
	if encounters_enabled and body.has_method("exit_grass"):
		body.exit_grass(self)
