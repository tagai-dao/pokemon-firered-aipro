extends Control















const LIFE: = 30.0
const FADE: = 1.0
const TRAIL_STEP: = 0.2
const MARK_GROUP: = "style_a_dig"

var combat: RefCounted = null
var body: Node3D = null
var foe: Node3D = null
var h: = 1.0

var _marks: Array = []
var _start: Dictionary = {}
var _sample_prev: = Vector3.ZERO
var _trail_since: = 0.0
var _sink_total: = 1.0
var _seen_under: = false
var _surfaced: = false
var _wall: = 0.0
var _jit_foe: Node3D = null
var _erupt_t: = -1.0
var _erupt_at: = Vector3.ZERO
var _erupt_dir: = Vector3.ZERO


func _ready() -> void :
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group(MARK_GROUP)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if is_instance_valid(body):
		_add_mark(body.global_position, 0.38, 0.26, 1, 0.0)
		_start = _marks.back()
		_sample_prev = body.global_position
		_sink_total = maxf(float(combat._dig_sink), 0.001) if is_instance_valid(combat) else 1.0


func _exit_tree() -> void :
	_set_jitter(0.0)






static func trail_step(prev: Vector3, to: Vector3, since: float, step: float, out: Array) -> Array:
	var d: = prev.distance_to(to)
	if step <= 0.0 or d <= 1e-06:
		return [to, since]
	var dir: = (to - prev) / d
	var walked: = 0.0
	while since + (d - walked) >= step:
		walked += step - since
		out.append(prev + dir * walked)
		since = 0.0
	since += d - walked
	return [to, since]



static func expired(wall: float) -> bool:
	return wall >= LIFE


func _process(delta: float) -> void :
	_wall += delta
	if _erupt_t >= 0.0:
		_erupt_t += delta
	if expired(_wall):
		queue_free()
		return
	if not _surfaced and is_instance_valid(combat):
		if combat.underground and is_instance_valid(body):
			if not _seen_under:
				_seen_under = true
				_sink_total = maxf(float(combat._dig_sink), 0.001)
			_seen_under = true
			_lay_trail(body.global_position)
			_tremor()
		elif _seen_under and is_instance_valid(body):

			_add_mark(body.global_position, 0.42, 0.3, 77, 1.0)
			_erupt_at = body.global_position
			_erupt_dir = Vector3(combat.dash_dir.x, 0.0, combat.dash_dir.z).normalized()
			_erupt_t = 0.0
			_finish()
		elif is_instance_valid(combat) and not _start.is_empty():

			var sink: = float(combat._dig_sink)
			_start.grow = clampf(1.0 - sink / _sink_total, 0.0, 1.0)
			if sink <= 0.0 and not combat.underground:


				_finish()
	elif not is_instance_valid(combat) and not _surfaced and not _marks.is_empty():

		_surfaced = true
		_set_jitter(0.0)
	queue_redraw()


func _lay_trail(at: Vector3) -> void :
	var out: Array = []
	var res: = trail_step(_sample_prev, at, _trail_since, TRAIL_STEP * h, out)
	_sample_prev = res[0]
	_trail_since = float(res[1])
	for p in out:
		_add_mark(p, 0.14, 0.08 + 0.03 * _rnd(int(_marks.size()), 4), _marks.size() * 3 + 1, 1.0)



func _finish() -> void :
	_surfaced = true
	_set_jitter(0.0)
	combat = null
	body = null
	foe = null


func _add_mark(pos: Vector3, rx: float, ry: float, seed: int, grow: float) -> void :
	_marks.append({"pos": pos, "h": h, "rx": rx, "ry": ry, "seed": seed, "grow": grow})




func _tremor() -> void :
	if not is_instance_valid(foe) or foe.sprite == null:
		return
	var p: = clampf(float(combat.dash_progress()), 0.0, 1.0)
	_set_jitter(sin(_wall * 70.0) * 0.03 * clampf(p * 2.0, 0.0, 1.0), foe)




func _set_jitter(h_frac: float, who: Node3D = null) -> void :
	if who != null:
		_jit_foe = who
	if is_instance_valid(_jit_foe) and _jit_foe.has_method("set_dig_jitter"):
		_jit_foe.set_dig_jitter(h_frac)
	if h_frac == 0.0:
		_jit_foe = null


func _draw() -> void :
	var cam: = get_viewport().get_camera_3d()
	if cam == null or h <= 0.0:
		return
	var alpha: = 1.0 if _wall < LIFE - FADE else clampf((LIFE - _wall) / FADE, 0.0, 1.0)
	for m in _marks:
		_mound(cam, m.pos, float(m.h), float(m.rx), float(m.ry), int(m.seed), float(m.grow) * alpha)
	if _erupt_t >= 0.0 and _erupt_t * 1000.0 <= 650.0:
		_dirt_burst(cam, alpha)
	if not _surfaced and is_instance_valid(combat):
		if _seen_under and is_instance_valid(body):

			_mound(cam, body.global_position, h, 0.34, 0.2, 5, alpha)
			_clods(cam, body.global_position, h, alpha)
			_tremor_draw(cam, alpha)



func _mound(cam: Camera3D, pos: Vector3, hh: float, rx: float, ry: float, seed: int, a: float) -> void :
	if a <= 0.0:
		return
	var p: = cam.unproject_position(pos)
	var up: = cam.unproject_position(pos + Vector3(0, hh, 0))
	var hpx: = absf(p.y - up.y)
	if hpx <= 0.0:
		return
	var right: = Vector3(cam.global_transform.basis.x.x, 0.0, cam.global_transform.basis.x.z)
	if right.length_squared() < 0.0001:
		right = Vector3.RIGHT
	var rpx: = p.distance_to(cam.unproject_position(pos + right.normalized() * (rx * hh)))
	var rypx: = ry * hpx
	if rpx < 0.5 or rypx < 0.5:
		return

	draw_colored_polygon(_ellipse(p + Vector2(0, 1), rpx * 1.05, rypx * 0.3), Color(0.16, 0.12, 0.06, 0.62 * a))
	draw_colored_polygon(_dome(p, rpx, rypx), Color(0.541, 0.416, 0.227, a))
	draw_colored_polygon(_dome(p + Vector2( - rpx * 0.18, 0), rpx * 0.62, rypx * 0.68), 
		Color(0.659, 0.518, 0.29, a))
	var s: = maxf(rpx / 9.0, 1.0)
	for i in 4:
		var cx: = p.x - rpx * 0.5 + _rnd(seed, i) * rpx
		var cy: = p.y - rypx * (0.2 + 0.6 * _rnd(seed, i + 9))
		draw_rect(Rect2(Vector2(cx, cy), Vector2(s, s * 0.75)), Color(0.788, 0.647, 0.4, a))



func _tremor_draw(cam: Camera3D, a: float) -> void :
	if not is_instance_valid(foe):
		return
	var p: = cam.unproject_position(foe.global_position)
	var hpx: = absf(p.y - cam.unproject_position(foe.global_position + Vector3(0, foe.look_height(), 0)).y)
	if hpx <= 0.0:
		return
	var q: = clampf(float(combat.dash_progress()), 0.0, 1.0)
	var e: = 1.0 - pow(1.0 - q, 3.0)
	var col: = Color(0.878, 0.812, 0.627, a)
	var w: = maxf(hpx / 24.0, 2.0)
	for i in 7:
		var ang: = i * TAU / 7.0 + 0.3
		var ln: = hpx * (0.2 + 0.6 * e) * (0.6 + 0.4 * _rnd(i, 3))
		draw_line(p + Vector2(0, 2), p + Vector2(cos(ang) * ln, 2 + sin(ang) * ln * 0.28), col, w, true)


	var ring: = _ellipse(p + Vector2(sin(_wall * 60.0) * 2.0, 2), 
		hpx * 0.25 + hpx * 0.5 * e, hpx * 0.08 + hpx * 0.12 * e)
	ring.append(ring[0])
	draw_polyline(ring, Color(0.847, 0.8, 0.671, 0.55 * a), w, true)





func _dirt_burst(cam: Camera3D, a: float) -> void :
	var at: = _erupt_at + _erupt_dir * (0.3 * h)
	var p: = cam.unproject_position(at)
	var hpx: = absf(p.y - cam.unproject_position(at + Vector3(0, h, 0)).y)
	if hpx <= 0.0:
		return
	var t: = _erupt_t
	var fade: = (1.0 - clampf(t / 0.65, 0.0, 1.0)) * a
	var col: = Color(0.541, 0.416, 0.227, fade)
	var hi: = Color(0.788, 0.647, 0.4, fade)
	var sz: = maxf(hpx / 14.0, 2.0)
	for i in 18:
		var ka: = _hash(i + 9)
		var kv: = _hash(i + 31)
		var ang: = - PI * 0.5 + (ka - 0.5) * 2.2
		var v: = (1.6 + kv * 2.6) * hpx * 1.2
		var q: = p + Vector2(cos(ang) * v * t, sin(ang) * v * t + 5.0 * hpx * t * t)
		draw_rect(Rect2(q - Vector2(sz, hpx * 0.1) * 0.5, Vector2(sz, sz)), hi if i % 3 == 0 else col)



static func _hash(i: int) -> float:
	var k: = sin(float(i) * 127.1 + 311.7) * 43758.5453
	return k - floor(k)



func _clods(cam: Camera3D, pos: Vector3, hh: float, a: float) -> void :
	var p: = cam.unproject_position(pos)
	var hpx: = absf(p.y - cam.unproject_position(pos + Vector3(0, hh, 0)).y)
	if hpx <= 0.0:
		return
	var s: = maxf(hpx / 18.0, 1.0)
	for i in 5:
		var ang: = (_wall * 2.5 + i) * 1.3
		var x: = p.x + cos(ang * 3.0 + i) * hpx * 0.3
		var y: = p.y - hpx * (0.18 + 0.12 * fmod(_wall * 2.0 + i, 1.0)) - 2.0
		draw_rect(Rect2(Vector2(x, y), Vector2(s, s)), Color(0.416, 0.306, 0.157, a))


func _ellipse(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var pts: = PackedVector2Array()
	for i in 24:
		var ang: = TAU * float(i) / 24.0
		pts.append(c + Vector2(cos(ang) * rx, sin(ang) * ry))
	return pts


func _dome(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var pts: = PackedVector2Array()
	for i in 17:
		var ang: = PI * float(i) / 16.0
		pts.append(c + Vector2(cos(ang) * rx, - sin(ang) * ry))
	return pts


static func _rnd(seed: int, i: int) -> float:
	return absf(fmod(sin(float(seed) * 12.9898 + float(i) * 78.233) * 43758.5453, 1.0))
