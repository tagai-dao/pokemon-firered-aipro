extends CanvasLayer

















const UI: = preload("res://scripts/ui/ui_draw.gd")
const Capture: = preload("res://scripts/stats/capture.gd")

const LIFE: = {"damage": 0.75, "crit": 0.8, "super": 0.8, "weak": 0.7, "stat_up": 0.85, "stat_down": 0.85, 
	"status": 0.85, "move": 0.82, "callout": 1.0, "miss": 0.65, "dodge": 0.8, "interrupted": 0.8,
	"heal": 0.75, "info": 0.8}


const STACK_GAP: = 4.0

const STACK_NEAR: = 40.0




static var SCALE: = 1.0

var _root: Control


func _ready() -> void :
	layer = 5
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)


func _process(_delta: float) -> void:
	# This canvas is above the menu backdrop. Suppress transient text while choosing.
	_root.visible = not Battle.in_battle or not (Battle._battle_paused or Battle._ring_open())





func spawn(world: Vector3, text: String, col: Color, scale: = 1.0, style: = "info", n: = 1, 
		owner_id: = "", ball: = "", hit_id := 0) -> void :
	var p: = Pop.new()
	p.world = world
	p.text = text
	p.col = col
	p.scale_k = scale * SCALE
	p.style = style
	p.n = n
	p.owner_id = owner_id
	p.ball = ball
	p.hit_id = hit_id
	p.life = LIFE.get(style, 0.8)
	if owner_id != "":
		for o in _root.get_children():
			if o.owner_id == owner_id and o.fast_fade <= 0.0:
				o.fade_fast(0.1)
				p.delay = 0.1
	if style == "damage":
		p.jitter = randf_range(-16.0, 16.0)

	var cam: = get_viewport().get_camera_3d()
	if cam and not cam.is_position_behind(world):
		var sp: = cam.unproject_position(world)
		var new_text: bool = _battle_text(style)
		for o in _root.get_children():
			if hit_id != 0:
				if o.hit_id == hit_id and o.age < o.life - 0.08:
					var pitch: float = (o.text_height() + p.text_height()) * 0.5
					p.stack = minf(p.stack, o.stack - pitch - STACK_GAP)
				continue
			if o.fast_fade > 0.0 or o.age >= 0.35 or o.screen.distance_to(sp) >= STACK_NEAR:
				continue


			if o.owner_id == owner_id and not new_text and not _battle_text(o.style):
				continue
			p.stack = minf(p.stack, o.stack - o.text_height() - STACK_GAP)
	_root.add_child(p)



static func _battle_text(s: String) -> bool:
	return s != "callout" and s != "move"


class Pop extends Control:
	const UI: = preload("res://scripts/ui/ui_draw.gd")

	const OUTLINE: = 8
	const OUTLINE_NUM: = 12
	const SKEW: = -0.2

	const MARGIN: = 16.0
	const CREAM: = Color(0.957, 0.922, 0.765)
	const CRIT_TXT: = Color(1.0, 0.95, 0.65)
	const PALEBLUE: = Color(0.7, 0.85, 1.0)

	var world: = Vector3.ZERO
	var text: = ""
	var col: = Color.WHITE
	var scale_k: = 1.0
	var style: = "info"
	var n: = 1
	var owner_id: = ""
	var hit_id := 0
	var ball: = ""
	var life: = 0.8
	var age: = 0.0
	var jitter: = 0.0
	var stack: = 0.0
	var screen: = Vector2.ZERO
	var delay: = 0.0
	var fast_fade: = 0.0
	var fade_len: = 0.1
	var callout_half_width := 0.0

	func _ready() -> void :
		# This layer belongs to an autoload. Read the cards after the scene HUD
		# has projected this frame's camera, including fast zooms on send-out.
		process_priority = 50
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fs := _style_fs()
		var width := heavy_font().get_string_size(LocalLanguage.text(text), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if ball != "":
			width += fs * 0.42 * 2.8
		if style in ["stat_up", "stat_down"]:
			width += n * (fs * 0.62 + 2.0)
		callout_half_width = width * 0.5 + OUTLINE_NUM + absf(SKEW) * fs
		_place()

	var reserve := Rect2()

	func _place() -> void :
		reserve = Rect2()
		var cam: = get_viewport().get_camera_3d()
		if cam == null or cam.is_position_behind(world):
			visible = false
			return
		visible = true
		screen = cam.unproject_position(world)
		var rise: = (30.0 if style == "damage" else 18.0) * ease(clampf(age / life, 0.0, 1.0), 0.4)

		var side: = Vector2(46.0, 0.0) if style == "callout" else Vector2.ZERO
		position = screen + Vector2(jitter, stack - rise) + side
		var viewport_width := get_viewport_rect().size.x
		var inset := minf(viewport_width * 0.5, callout_half_width * _scale() * scale_k + MARGIN)
		position.x = clampf(position.x, inset, viewport_width - inset)
		# Damage and status are drawn above the origin. Resolve their visual center.
		var offset := 0.0
		if _bottom_aligned():
			var fs := _style_fs()
			offset = MARGIN + _scale() * scale_k * (fs * 0.36 + heavy_font().get_descent(fs))
		var center := Vector2(position.x, maxf(position.y - offset, 116.0))
		var layout := get_tree().get_first_node_in_group("battle_plate_layout")
		if layout != null:
			if style == "move" and not owner_id.is_empty():
				var source: Vector2 = layout.cast_origin(owner_id, rise)
				if source.is_finite():
					center = Vector2(clampf(source.x, inset, viewport_width - inset), maxf(source.y, 27.0))
				elif Battle.in_battle and not layout.active_fighter(owner_id.to_int()):
					visible = false
					return
			elif hit_id and Battle.in_battle:
				# A recalled fighter can stay alive in the scene during the ball tween.
				# Keep lethal hit feedback during fainting, but never on a replacement.
				if not layout.active_fighter(hit_id):
					var target := instance_from_id(hit_id)
					if not is_instance_valid(target) or target.recalling or target.alive():
						visible = false
						return
				var anchor: Vector2 = layout.hit_origin(hit_id, inset)
				if anchor.is_finite():
					center = anchor + Vector2(0, -rise * 0.26 - stack)
			var half_height := maxf(24.0, (_style_fs() * 0.55 + 8.0) * _scale() * scale_k)
			var occupied: Array[Rect2] = []
			if Battle.in_battle:
				for earlier in get_parent().get_children():
					if earlier == self:
						break
					if earlier.visible and earlier.modulate.a > 0.14 and earlier.reserve.has_area():
						occupied.append(earlier.reserve)
			center = layout.clear_callout(center, inset, half_height, _bottom_aligned(), occupied)
			var radius := Vector2(inset, half_height)
			reserve = Rect2(center - radius, radius * 2.)
		position = center + Vector2(0, offset)


	func fade_fast(secs: float) -> void :
		fade_len = maxf(secs, 0.001)
		fast_fade = fade_len

	func _process(delta: float) -> void :
		if fast_fade > 0.0:
			fast_fade = maxf(fast_fade - delta, 0.0)
			_place()
			modulate.a = fast_fade / fade_len
			queue_redraw()
			if fast_fade <= 0.0:
				queue_free()
			return
		if delay > 0.0:
			delay = maxf(delay - delta, 0.0)
			_place()
			modulate.a = 0.0
			return
		age += delta
		if age >= life:
			queue_free()
			return
		_place()
		modulate.a = _alpha()
		queue_redraw()


	func _bottom_aligned() -> bool:
		return style != "callout" and style != "move"


	func _style_fs() -> int:
		match style:
			"damage":
				return 50 if scale_k > 1.45 else 40
			"weak":
				return 22
			"callout":
				return 26
			_:
				return 24


	func text_height() -> float:
		return heavy_font().get_string_size(LocalLanguage.text(text), HORIZONTAL_ALIGNMENT_LEFT, -1, _style_fs()).y * scale_k

	func _scale() -> float:

		if style == "damage":
			return lerpf(1.18, 1.0, clampf(age / 0.09, 0.0, 1.0))

		if hit_id != 0 or style in ["move", "callout", "stat_up", "stat_down"]:
			return 1.0 + 0.06 * sin(PI * clampf(age / 0.14, 0.0, 1.0))
		if age < 0.07:
			return lerpf(0.3, 1.25, age / 0.07)
		if age < 0.14:
			return lerpf(1.25, 1.0, (age - 0.07) / 0.07)
		return 1.0

	func _alpha() -> float:
		var out: = 0.045 if hit_id != 0 or style in ["move", "callout"] else 0.16
		return clampf((life - age) / out, 0.0, 1.0)

	func _draw() -> void :
		var s: = _scale() * scale_k

		var origin: = Vector2.ZERO
		if _bottom_aligned():


			var fs: = _style_fs()
			origin.y = - MARGIN - s * (fs * 0.36 + heavy_font().get_descent(fs))
		draw_set_transform_matrix(Transform2D(Vector2(s, 0), Vector2(SKEW * s, s), origin))
		match style:
			"damage":
				_damage()
			"crit":
				_text(Vector2.ZERO, text, 24, Color(1.0, 0.85, 0.2))
			"super":
				_text(Vector2.ZERO, text, 24, Color(1.0, 0.78, 0.15))
			"weak":
				_text(Vector2.ZERO, text, 22, Color(0.89, 0.94, 1.0))
			"stat_up":
				_stat(UI.COL_BUFF, true)
			"stat_down":
				_stat(UI.COL_DEBUFF.lightened(0.32), false)
			"status":
				_text(Vector2.ZERO, text, 24, col)
			"move":
				_callout(24)
			"callout":
				_callout(26)
			"miss":
				_speed_text("MISS")
			"dodge":
				_speed_text("DODGED!")
			"interrupted":
				_text(Vector2.ZERO, text, 24, PALEBLUE)
			"heal":
				_text(Vector2.ZERO, text, 24, col)
			_:
				_text(Vector2.ZERO, text, 24, col)




	static func heavy_font() -> Font:
		return UiKit.styled_font("res://assets/fonts/Nunito.ttf", 900)



	func _line(pos: Vector2, t: String, fs: int, c: Color, outline: = OUTLINE) -> void :
		var f: = heavy_font()
		draw_string_outline(f, pos + Vector2(0, 4), LocalLanguage.text(t), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, outline, Color(0, 0, 0, 0.85))
		draw_string(f, pos + Vector2(0, 4), LocalLanguage.text(t), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.85))
		draw_string_outline(f, pos, LocalLanguage.text(t), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, outline, Color(0, 0, 0, 0.92))
		draw_string(f, pos, LocalLanguage.text(t), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)


	func _text(center: Vector2, t: String, fs: int, c: Color, outline: = OUTLINE) -> void :
		var w: = heavy_font().get_string_size(LocalLanguage.text(t), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_line(Vector2(center.x - w * 0.5, center.y + fs * 0.36), t, fs, c, outline)


	func _stat(c: Color, up: bool) -> void :
		var fs: = 24
		var tw: = heavy_font().get_string_size(LocalLanguage.text(text), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var tri: = fs * 0.62
		var x: = - (tw + n * (tri + 2.0)) * 0.5
		_line(Vector2(x, fs * 0.36), text, fs, c)
		for i in n:
			_tri(Vector2(x + tw + 4.0 + i * (tri + 2.0), 0), tri, up, c)

	func _tri(p: Vector2, sz: float, up: bool, c: Color) -> void :
		var pts: = PackedVector2Array([p + Vector2(0, sz * 0.45), p + Vector2(sz, sz * 0.45), p + Vector2(sz * 0.5, - sz * 0.45)]) if up\
		else PackedVector2Array([p + Vector2(0, - sz * 0.45), p + Vector2(sz, - sz * 0.45), p + Vector2(sz * 0.5, sz * 0.45)])
		draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0, 0, 0, 0.92), 5.0, true)
		draw_colored_polygon(pts, c)

	func _damage() -> void :
		var crit: = scale_k > 1.45
		_text(Vector2.ZERO, text, 50 if crit else 40, CRIT_TXT if crit else CREAM, OUTLINE_NUM)


	func _speed_text(t: String) -> void :
		var fs: = 24
		var w: = heavy_font().get_string_size(LocalLanguage.text(t), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		for i in 3:
			var y: = -8.0 + i * 8.0
			draw_line(Vector2( - w * 0.5 - 26, y), Vector2( - w * 0.5 - 6 - i * 3, y), Color(0.85, 0.92, 1.0, 0.9), 3.0)
		_text(Vector2.ZERO, t, fs, Color.WHITE)

	func _pill(t: String, bg: Color, fg: Color, fs: int, border: = Color.TRANSPARENT) -> void :
		var w: = UI.text_width(t, fs) + 18.0
		var h: = fs + 12.0
		var r: = Rect2( - w * 0.5, - h * 0.5, w, h)
		UI.rounded(self, Rect2(r.position + Vector2(0, 3), r.size), Color(0, 0, 0, 0.4), h * 0.5)
		UI.rounded(self, r, bg, h * 0.5, 2.0 if border.a > 0.0 else 0.0, border)
		UI.text(self, Vector2( - w * 0.5 + 9, fs * 0.36), t, fs, fg, 3)



	func _callout(fs: int) -> void :
		var tw: = heavy_font().get_string_size(LocalLanguage.text(text), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var br: = fs * 0.42
		var icon_w: = br * 2.8 if ball != "" else 0.0
		var x: = - (icon_w + tw) * 0.5
		if ball != "":

			var s: = _scale() * scale_k
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(s, s))
			_ball_icon(Vector2(x + br * 1.4, 0.0), br)
			draw_set_transform_matrix(Transform2D(Vector2(s, 0), Vector2(SKEW * s, s), Vector2.ZERO))
		if style == "move":
			var s := _scale() * scale_k
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(s, s))
			var badge := Rect2(-tw * 0.5 - 13.0, -18.0, tw + 26.0, 36.0)
			UI.rounded(self, badge, Color("111a30f5"), 12.0, 2.0, col.lerp(Color.WHITE, 0.26))
			_line(Vector2(-tw * 0.5, fs * 0.36), text, fs, col.lerp(Color.WHITE, 0.78), 2)
		else:
			_line(Vector2(x + icon_w, fs * 0.36), text, fs, col)

	func _ball_icon(c: Vector2, r: float) -> void :
		var top: = Color(0.89, 0.21, 0.17)
		if ball != "":
			var bd: Dictionary = Capture.ball(ball)
			if bd.has("top"):
				top = Color(String(bd.top))
		draw_circle(c + Vector2(0, 4), r, Color(0, 0, 0, 0.85))
		draw_circle(c, r, Color(0.96, 0.96, 0.94))
		var half: = PackedVector2Array([c + Vector2( - r, 0)])
		for i in 13:
			var a: = PI + PI * i / 12.0
			half.append(c + Vector2(cos(a), sin(a)) * r)
		half.append(c + Vector2(r, 0))
		draw_colored_polygon(half, top)
		var bh: = r * 0.34
		var hw: = sqrt(maxf(r * r - bh * bh * 0.25, 0.0))
		draw_rect(Rect2(c.x - hw, c.y - bh * 0.5, hw * 2.0, bh), Color(0.08, 0.08, 0.09))
		draw_circle(c, r * 0.3, Color(0.08, 0.08, 0.09))
		draw_circle(c, r * 0.18, Color(0.97, 0.97, 0.97))
		draw_arc(c, r, 0.0, TAU, 24, Color(0.08, 0.08, 0.09), 1.5, true)
