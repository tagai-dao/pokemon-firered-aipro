extends Control







const ART_BOOST: = 1.25
const ART_MIN_PX: = 52.0
const TRAVEL: = 0.38
const FADE_FROM: = 1.7
const FADE_LEN: = 1.3

var anchor: = Vector3.ZERO
var body_h: = 1.0
var reach: = 4.0
var _age: = 0.0


func _ready() -> void :
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_to_group("style_a_quake")


static func _rnd(n: float) -> float:
	var v: = sin(n * 127.1 + 311.7) * 43758.5453
	return v - floor(v)


func _process(delta: float) -> void :
	var b: = get_node_or_null("/root/Battle")
	_age += delta * (b.fight_speed() if b != null else 1.0)
	if _age > FADE_FROM + FADE_LEN + 0.1:
		queue_free()
		return
	queue_redraw()


func _ease(p: float) -> float:
	return 1.0 - pow(1.0 - clampf(p, 0.0, 1.0), 3.0)


func _world_ring(cam: Camera3D, r: float, steps: = 48) -> PackedVector2Array:
	var pts: = PackedVector2Array()
	for i in steps + 1:
		var a: = TAU * i / steps
		var w: = anchor + Vector3(cos(a), 0.0, sin(a)) * r
		pts.append(cam.unproject_position(w))
	return pts


func _draw() -> void :
	var cam: = get_viewport().get_camera_3d()
	if cam == null or cam.is_position_behind(anchor):
		return
	var c: = cam.unproject_position(anchor)
	var hpx: = maxf(absf(cam.unproject_position(anchor + Vector3.UP * body_h).y - c.y) * ART_BOOST, ART_MIN_PX)
	var fade: = 1.0 - clampf((_age - FADE_FROM) / FADE_LEN, 0.0, 1.0)
	if fade <= 0.0:
		return
	var f: = clampf(_age / TRAVEL, 0.0, 1.0)
	var r: = reach * f
	if r > 0.05:
		var ring: = _world_ring(cam, r)
		draw_colored_polygon(ring, Color(0.165, 0.11, 0.055, 0.3 * fade))
		for i in 12:
			var ang: = float(i) / 12.0 * TAU + _rnd(i) * 0.3
			var tip_r: = r * (0.55 + 0.4 * _rnd(i + 9.0))
			_fissure(cam, ang, tip_r, i * 13, fade * 0.9, maxf(1.0, hpx / 44.0))
		var inner: = _world_ring(cam, r * 0.9)
		draw_polyline(inner, Color(0.416, 0.29, 0.157, 0.55 * fade), maxf(2.0, hpx / 9.0), true)
		draw_polyline(ring, Color(0.945, 0.886, 0.722, 0.9 * fade * (1.0 - f * 0.4)), maxf(2.0, hpx / 20.0), true)
		for k in 16:
			var rk: = reach * (0.15 + 0.85 * _rnd(k))
			var ang2: = _rnd(k + 30.0) * TAU
			var e: = _age - TRAVEL * rk / reach
			if e < 0.0 or e > 0.7:
				continue
			var p: = cam.unproject_position(anchor + Vector3(cos(ang2), 0.0, sin(ang2)) * rk)
			_chunk(p, e, hpx, k)
	if _age < 0.5:
		var q: = _age / 0.5
		for i in 8:
			var an: = i * 0.785
			draw_circle(c + Vector2(cos(an) * hpx * (0.3 + _age * 1.6), - hpx * 0.1 + sin(an) * hpx * 0.12), 
				hpx * (0.1 + 0.18 * q), Color(0.847, 0.8, 0.671, 0.55 * (1.0 - q)))



func _fissure(cam: Camera3D, ang: float, tip_r: float, seed: int, alpha: float, width: float) -> void :
	var n: = 6
	var pts: = PackedVector2Array()
	for i in n + 1:
		var d: = tip_r * float(i) / n
		var j: = (_rnd(seed + i * 7.0) - 0.5) * tip_r * 0.28
		var w: = anchor + Vector3(cos(ang), 0.0, sin(ang)) * d + Vector3( - sin(ang), 0.0, cos(ang)) * j
		pts.append(cam.unproject_position(w))
	draw_polyline(pts, Color("8a6a3a", alpha), width + 1.5, true)
	draw_polyline(pts, Color("120c06", alpha), width, true)


func _chunk(p: Vector2, e: float, h: float, k: int) -> void :
	var v: = (2.6 * 0.6 + _rnd(k * 5.0 + 1.0) * 2.6 * 0.7) * h
	var ang: = - PI * 0.5 + (_rnd(k * 5.0) - 0.5) * 1.3
	var pos: = p + Vector2(cos(ang) * v * e * 1.2, sin(ang) * v * e + 4.2 * h * e * e)
	var sz: = maxf(2.0, h * (0.07 + 0.08 * _rnd(k)))
	var a: = 1.0 - e / 0.7
	var rot: = e * (_rnd(k + 7.0) * 12.0 - 6.0)
	draw_set_transform(pos, rot, Vector2.ONE)
	draw_rect(Rect2(Vector2( - sz * 0.55, - sz * 0.45), Vector2(sz * 1.1, sz * 0.9)), Color("3a2a18", a))
	draw_rect(Rect2(Vector2( - sz * 0.45, - sz * 0.35), Vector2(sz * 0.9, sz * 0.7)), Color("7a5a36", a))
	draw_rect(Rect2(Vector2( - sz * 0.45, - sz * 0.35), Vector2(sz * 0.4, sz * 0.25)), Color("b98a56", a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
