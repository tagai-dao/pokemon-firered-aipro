class_name WildWoundedFx
extends Node3D








const WildWounded: = preload("res://scripts/wild_wounded.gd")

const LIFT: = 0.40
const PULSE_HZ: = 1.1
const TINT_MIN: = 0.25
const TINT_MAX: = 0.95
const PIXEL_SIZE: = 0.0046
const PILL_W: = 164
const PILL_H: = 54

static var _pill_cache: Dictionary = {}

var body: Node3D = null
var cond: = ""

var _pill: Sprite3D
var _tag: Label3D
var _t: = 0.0


static func _pill_texture(c: String) -> ImageTexture:
	if _pill_cache.has(c):
		return _pill_cache[c]
	var accent: Color = WildWounded.tint(c)
	var border_col: = accent.lightened(0.14)
	var is_low_hp: = c == WildWounded.LOW_HP
	var img: = Image.create(PILL_W, PILL_H, false, Image.FORMAT_RGBA8)
	var hw: = PILL_W * 0.5
	var hh: = PILL_H * 0.5
	var rad: = 15.0
	var bx: = hw - 3.0 - rad
	var by: = hh - 3.0 - rad
	var bar_x0: = 18
	var bar_x1: = PILL_W - 18
	var bar_y0: = 35
	var bar_y1: = 44
	var fill_frac: = 0.22 if is_low_hp else 0.48
	var fill_x1: = bar_x0 + int(round((bar_x1 - bar_x0 - 2) * fill_frac))
	for y in PILL_H:
		for x in PILL_W:
			var px: = float(x) + 0.5 - hw
			var py: = float(y) + 0.5 - hh
			var qx: = absf(px) - bx
			var qy: = absf(py) - by
			var d: = Vector2(maxf(qx, 0.0), maxf(qy, 0.0)).length() + minf(maxf(qx, qy), 0.0) - rad
			if d > 2.2:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var col: Color
			if d > 0.6:
				var oa: = clampf(1.0 - (d - 0.6) / 1.6, 0.0, 1.0)
				col = Color(0.01, 0.02, 0.05, 0.88 * oa)
			elif d > -2.0:
				col = Color(border_col.r, border_col.g, border_col.b, 0.98)
			else:
				col = Color(0.04, 0.07, 0.14, 0.94)
				if y <= 6 and absf(px) < hw - 14.0:
					col = col.lerp(Color(1.0, 1.0, 1.0, 0.96), 0.16)
				if x >= bar_x0 and x <= bar_x1 and y >= bar_y0 and y <= bar_y1:
					if x == bar_x0 or x == bar_x1 or y == bar_y0 or y == bar_y1:
						col = Color(0.76, 0.84, 0.94, 0.78)
					elif x <= fill_x1:
						col = accent.lightened(0.22 if y <= bar_y0 + 2 else 0.04)
						col.a = 1.0
					else:
						col = Color(0.11, 0.15, 0.24, 0.96)
			img.set_pixel(x, y, col)
	var tex: = ImageTexture.create_from_image(img)
	_pill_cache[c] = tex
	return tex


func _ready() -> void :
	_pill = Sprite3D.new()
	_pill.texture = _pill_texture(cond)
	_pill.pixel_size = PIXEL_SIZE
	_pill.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_pill.no_depth_test = true
	_pill.render_priority = 6
	_pill.shaded = false
	_pill.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	add_child(_pill)

	_tag = Label3D.new()
	_tag.text = LocalLanguage.text(WildWounded.tag(cond))
	_tag.modulate = Color.WHITE
	_tag.font_size = 26
	_tag.pixel_size = PIXEL_SIZE
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.no_depth_test = true
	_tag.render_priority = 7
	_tag.outline_size = 6
	_tag.outline_modulate = Color(0.02, 0.04, 0.08, 0.96)
	_tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tag.offset = Vector2(0.0, 8.0)
	add_child(_tag)
	_sync_visibility()
	_follow()


func _is_dialogue_active() -> bool:
	if Game.talking:
		return true
	var h := Dialogue.hud()
	return h != null and h.has_method("is_dialog_open") and bool(h.is_dialog_open())


func _sync_visibility() -> void :
	var show_badge := not _is_dialogue_active()
	if show_badge and is_inside_tree():
		var cam := get_viewport().get_camera_3d()
		if cam != null and cam.global_position.distance_squared_to(global_position) > 144.0:
			show_badge = false
	if _pill != null:
		_pill.visible = show_badge
	if _tag != null:
		_tag.visible = show_badge


func _process(delta: float) -> void :
	if body == null or not is_instance_valid(body) or not is_instance_tree(body):
		queue_free()
		return
	if String(body.get("wounded")) == "":
		queue_free()
		return
	_sync_visibility()
	_pulse(delta)
	_follow()


func is_instance_tree(n: Node) -> bool:
	return n.is_inside_tree() and not n.is_queued_for_deletion()


func _follow() -> void :
	var h: float = body.look_height() if body.has_method("look_height") else 0.9
	var bob: = sin(_t * 3.2) * 0.032
	global_position = body.global_position + Vector3(0.0, h + LIFT + bob, 0.0)


func _pulse(delta: float) -> void :
	_t += delta
	var k: float = TINT_MIN + (TINT_MAX - TINT_MIN) * (0.5 + 0.5 * sin(_t * TAU * PULSE_HZ))
	var spr = body.get("sprite")
	if spr == null:
		return
	spr.modulate = Color.WHITE.lerp(WildWounded.tint(cond), k)
