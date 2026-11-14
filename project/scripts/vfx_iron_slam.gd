extends Control









var anchor: = Vector3.ZERO
var ground: = Vector3.ZERO
var body_h: = 1.0
var _t: = 0.0

const LIFE: = 1.0
const FADE_START_MS: = 420.0
const FADE_MS: = 480.0

const RIM_FILL: = Color("1c2925")
const RIM_EDGE: = Color("617365")
const CRACK: = Color("172322")
const PLATE_A: = Color("78806a")
const PLATE_B: = Color("626d5a")
const PLATE_EDGE: = Color("25372f")
const PLATE_UNDER: = Color("3c493b")
const GLINT: = Color("d4dee5")
const DUST: = Color("b3b69a")
const CHIP_FILL: = Color("899079")
const CHIP_EDGE: = Color("344438")


func _ready() -> void :
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group("style_a_iron_slam")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void :
	_t += delta
	queue_redraw()
	if _t > LIFE:
		queue_free()



func _rand(n: float) -> float:
	var v: = sin(n * 127.1 + 311.7) * 43758.5453
	return v - floor(v)



func _ease(p: float) -> float:
	return 1.0 - pow(1.0 - clampf(p, 0.0, 1.0), 3.0)



func alpha_at(age_ms: float) -> float:
	return 1.0 - clampf((age_ms - FADE_START_MS) / FADE_MS, 0.0, 1.0)


func _poly(pts: PackedVector2Array, fill: Color, edge: Color, width: float, a: float) -> void :
	if pts.size() < 3:
		return
	draw_colored_polygon(pts, Color(fill, a))
	if width > 0.0:
		var outline: = pts.duplicate()
		outline.append(pts[0])
		draw_polyline(outline, Color(edge, a), width, true)


func _crack(pts: PackedVector2Array, width: float, a: float) -> void :
	draw_polyline(pts, Color(CRACK, a), width, true)


func _ellipse(center: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var pts: = PackedVector2Array()
	for i in 25:
		var ang: = TAU * float(i) / 24.0
		pts.append(center + Vector2(cos(ang) * rx, sin(ang) * ry))
	return pts


func _draw() -> void :
	var cam: = get_viewport().get_camera_3d()
	if cam == null or body_h <= 0.0:
		return
	var pg: = cam.unproject_position(ground)
	var hpx: = absf(pg.y - cam.unproject_position(ground + Vector3(0, body_h, 0)).y)
	if hpx <= 0.0:
		return
	var age: = _t * 1000.0
	if age > LIFE * 1000.0:
		return
	var a: = alpha_at(age)
	if a <= 0.0:
		return
	var H: = hpx
	var grow: = _ease(age / 150.0)
	var x: = pg.x
	var y: = pg.y



	var rim: = PackedVector2Array()
	for i in 12:
		var an: = float(i) * PI / 6.0
		var r: = H * (0.69 + 0.12 * _rand(float(i) + 16.0)) * grow
		rim.append(Vector2(x + cos(an) * r, y + sin(an) * r * 0.32))
	if grow > 0.0:
		_poly(rim, RIM_FILL, RIM_EDGE, maxf(1.0, H * 0.025), a)


	for i in 7:
		var an: = float(i) * 6.283 / 7.0 + 0.25
		var dx: = cos(an)
		var dy: = sin(an) * 0.32
		var r: = H * 0.7 * grow
		var ln: = H * (0.28 + 0.2 * _rand(float(i) + 50.0)) * _ease((age - 25.0 * float(i)) / 140.0)
		var p0: = Vector2(x + dx * r, y + dy * r)
		var p1: = Vector2(x + dx * (r + ln * 0.45) - dy * H * 0.13, 
			y + dy * (r + ln * 0.45) + dx * H * 0.04)
		var p2: = Vector2(x + dx * (r + ln), y + dy * (r + ln) + H * 0.03)
		_crack(PackedVector2Array([p0, p1, p2]), maxf(1.4, H * 0.035), a)
		_crack(PackedVector2Array([p1, Vector2(p1.x + H * 0.13 * dx - H * 0.08, p1.y - H * 0.065)]), 
			maxf(1.0, H * 0.022), a)



	for i in 8:
		var an: = (float(i) + 0.5) * PI / 4.0
		var dx: = cos(an)
		var dy: = sin(an) * 0.32
		var q: = clampf(age / 480.0, 0.0, 1.0)
		var lift: = H * (0.18 + 0.12 * _rand(float(i) + 2.0)) * sin(PI * clampf(age / 430.0, 0.0, 1.0))
		var px: = x + dx * H * (0.62 + 0.18 * q)
		var py: = y + dy * H * (0.62 + 0.18 * q)
		var w: = H * (0.22 + 0.07 * _rand(float(i) + 5.0))
		var h: = H * 0.11
		_poly(PackedVector2Array([
			Vector2(px - w, py - lift), 
			Vector2(px + w * 0.55, py - lift - h * 0.3), 
			Vector2(px + w, py - lift + h), 
			Vector2(px - w * 0.7, py - lift + h * 1.3)]), 
			PLATE_A if i % 2 else PLATE_B, PLATE_EDGE, maxf(1.0, H * 0.025), a)
		_poly(PackedVector2Array([
			Vector2(px - w * 0.7, py - lift + h * 1.3), 
			Vector2(px + w, py - lift + h), 
			Vector2(px + w, py + h * 1.9), 
			Vector2(px - w * 0.7, py + h * 1.9)]), 
			PLATE_UNDER, PLATE_UNDER, 0.0, a)
		if age < 160.0:
			draw_line(Vector2(px - w, py - lift), Vector2(px + w * 0.55, py - lift - h * 0.3), 
				Color(GLINT, a), maxf(1.0, H * 0.025), true)



	for i in 7:
		var q: = clampf((age - float(i) * 14.0) / 500.0, 0.0, 1.0)
		if q <= 0.0 or q >= 1.0:
			continue
		var an: = float(i) * 0.93
		var px: = x + cos(an) * H * (0.3 + 0.55 * q)
		var py: = y + sin(an) * H * 0.15 - H * 0.08 * q
		draw_colored_polygon(_ellipse(Vector2(px, py), 
			H * (0.07 + 0.14 * q), H * (0.035 + 0.065 * q)), Color(DUST, a * 0.4 * (1.0 - q)))
	for i in 5:
		var q: = clampf((age - float(i) * 12.0) / 470.0, 0.0, 1.0)
		if q <= 0.0 or q >= 1.0:
			continue
		var px: = x + (_rand(float(i) + 2.0) - 0.5) * H * 1.6 * q
		var py: = y - H * (0.5 + _rand(float(i) + 8.0) * 0.35) * sin(q * PI)
		var r: = H * (0.045 + 0.015 * _rand(float(i)))
		_poly(PackedVector2Array([
			Vector2(px - r, py), Vector2(px, py - r * 0.7), 
			Vector2(px + r, py), Vector2(px + r * 0.4, py + r)]), 
			CHIP_FILL, CHIP_EDGE, maxf(0.7, H * 0.013), a * (1.0 - q))
