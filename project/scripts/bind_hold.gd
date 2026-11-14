extends Control


const CAPTURE: = 1.1
const RELEASE: = 0.8
const TICK: = 2.0

const ONIX_CHAIN: = [Vector2(2, 32), Vector2(5, 38), Vector2(10, 44), Vector2(16, 47), 
	Vector2(22, 47), Vector2(28, 44), Vector2(32, 39), Vector2(29, 35), Vector2(24, 32), 
	Vector2(19, 27), Vector2(19, 22), Vector2(25, 17), Vector2(32, 15)]
const ROCK: = preload("res://assets/vfx/bind/onix_body.png")
const HEADS: = {
	"Onix": preload("res://assets/vfx/bind/onix_head.png"), 
	"Ekans": preload("res://assets/vfx/bind/ekans_head.png"), 
	"Arbok": preload("res://assets/vfx/bind/arbok_head.png"), 
}
const HURT_ONIX: = preload("res://assets/vfx/bind/onix_hurt.png")
const STRANDS: = {"Tentacool": 2, "Tentacruel": 4, "Bellsprout": 2, "Weepinbell": 3, "Victreebel": 5, 
	"Bulbasaur": 2, "Ivysaur": 3, "Venusaur": 5}
var user: Node3D
var foe: Node3D
var move: Dictionary
var dir: Vector3
var strength: = 0.0
var remaining: = 0.0
var age: = 0.0
var hold_time: = 0.0
var ticks: = 0
var released: = false
var release_time: = 0.0
var ranged: = false
var reaching: = false
var missed: = false
var _done: = false
var _positions: Array[Vector3] = []
var _modes: Array[int] = []
var _visible: Array[bool] = []
var _battle_started: = false
var _foe_tex: Texture2D
var _foe_size: = Vector2.ZERO
var _held_tex: Texture2D
var _held_size: = Vector2.ZERO
var _held_angle: = 0.0
var _foe_center: = Vector3.ZERO
var _user_size: = Vector2.ZERO
var _user_center: = Vector3.ZERO
var _pixel_m: = 0.05
var _head_tex: Texture2D
var _rock_tex: Texture2D = ROCK
var _appearance_sampled: = false
var _appearance_sampling: = false
var _vertical_ppm: = 1.0

func setup(a: Node3D, b: Node3D, mv: Dictionary, direction: Vector3) -> void :
	user = a
	foe = b
	_appearance_sampled = DisplayServer.get_name() == "headless" or user.species != "Onix"
	move = mv.duplicate(true)
	move["_bind_tick"] = true
	dir = direction
	ranged = String(mv.kind) == "whip"
	strength = float(user.hp) * 0.5
	remaining = strength
	_battle_started = user._battle().in_battle
	for actor in [user, foe]:
		_positions.append(actor.global_position)
		_modes.append(actor.mode)
		_visible.append(actor.sprite.visible)
		actor.combat.cancel_prepare()
		actor.combat.dash_t = 0.0
		actor.combat._lunge_t = 0.0
		actor.combat.cancel_knock()
		actor.velocity = Vector3.ZERO
		actor.combat.binding = self
		actor.tree_exiting.connect(cancel, CONNECT_ONE_SHOT)
	_snapshot()

func setup_reach(a: Node3D, b: Node3D, mv: Dictionary, direction: Vector3, miss: Node) -> void :
	user = a
	foe = b
	move = mv.duplicate(true)
	dir = direction
	ranged = true
	reaching = true
	missed = miss != null
	_positions.append(a.global_position)
	_modes.append(a.mode)
	_visible.append(a.sprite.visible)
	a.combat.binding = self
	a.tree_exiting.connect(cancel, CONNECT_ONE_SHOT)
	_battle_started = a._battle().in_battle

func _ready() -> void :
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_to_group("bind_hold")

func _snapshot() -> void :
	var snap: = _sprite_image(foe)
	_foe_tex = snap.tex
	_foe_size = snap.size
	_foe_center = snap.center
	_held_tex = _foe_tex
	_held_size = _foe_size
	if foe.species == "Onix":
		_held_tex = HURT_ONIX
		_held_size = Vector2(HURT_ONIX.get_size()) * foe.sprite.pixel_size

	_held_angle = 0.0
	if _held_size.x > _held_size.y * 1.15:
		var cam: = foe.get_viewport().get_camera_3d()
		var right: = cam.global_basis.x if cam != null else Vector3.RIGHT
		_held_angle = - PI * 0.5 if foe.facing.dot(right) >= 0.0 else PI * 0.5
	snap = _sprite_image(user)
	_user_size = snap.size
	_user_center = snap.center
	_pixel_m = float({"Onix": 0.059574468, "Ekans": 0.030769231, "Arbok": 0.05}.get(user.species, user.sprite.pixel_size))

func _sprite_image(actor: Node3D) -> Dictionary:
	var spr: Sprite3D = actor.sprite
	var tex: Texture2D = spr.texture
	var cell: = Vector2i(tex.get_size()) / Vector2i(spr.hframes, spr.vframes)
	var source: = Rect2i(Vector2i(spr.frame % spr.hframes, spr.frame / spr.hframes) * cell, cell)
	var image: = tex.get_image().get_region(source)
	var used: = image.get_used_rect()
	var center_px: = Vector2(used.position) + Vector2(used.size) * 0.5 - Vector2(cell) * 0.5
	if spr.flip_h:
		image.flip_x()
		used = image.get_used_rect()
		center_px.x *= -1.0
	var cam: = actor.get_viewport().get_camera_3d()
	var right: = cam.global_basis.x if cam != null else Vector3.RIGHT
	var up: = cam.global_basis.y if cam != null and spr.billboard != BaseMaterial3D.BILLBOARD_FIXED_Y else Vector3.UP
	return {"tex": ImageTexture.create_from_image(image.get_region(used)), 
		"size": Vector2(used.size) * spr.pixel_size, 
		"center": spr.position + (right * (center_px.x + spr.offset.x) + up * ( - center_px.y + spr.offset.y)) * spr.pixel_size}

func _process(delta: float) -> void :
	if _done:
		return
	if not _valid():
		cancel()
		return
	if user._battle().pause_for_evolution:
		return
	var d: float = delta * user.combat.battle_speed()
	if reaching:
		age += d
		queue_redraw()
		if age >= 0.32:
			var mv: = move.duplicate(true)
			user.combat.binding = null
			if not missed and is_instance_valid(foe) and foe.alive()\
			and foe.global_position.distance_to(user.global_position) <= 6.0\
			and (foe.global_position - user.global_position).normalized().dot(dir) > 0.8:
				user._moves().hit(user, foe, mv, dir)
			_done = true
			queue_free()
		return
	if released:
		release_time += d
		if release_time >= RELEASE:
			cancel()
			return
	elif not user.combat.in_impact() and not foe.combat.in_impact():
		age += d
		if age >= CAPTURE:
			hold_time += minf(d, age - CAPTURE)
			while not released and hold_time + 1e-05 >= float(ticks + 1) * TICK:
				ticks += 1


				user._moves().hit(user, foe, move, dir)
				if _done:
					return
	if age > 0.0 and not _appearance_sampled and not _appearance_sampling:
		_sample_appearance()
	pose()
	queue_redraw()

func _valid() -> bool:
	if not is_instance_valid(user) or not user.alive() or user.evolving:
		return false
	if user.mode != _modes[0] or user.global_position.distance_to(_positions[0]) > 0.12:
		return false
	if user.combat.stagger_t > 0.0 or user.combat.stun_t > 0.0 or user.status in ["sleep", "freeze"]:
		return false
	if _battle_started and not user._battle().in_battle:
		return false
	if reaching:
		return true
	if released and (user.combat.prepare_t > 0.0 or foe.combat.prepare_t > 0.0 or user.dash_t > 0.0 or foe.dash_t > 0.0):
		return false
	if not is_instance_valid(foe) or not foe.alive() or foe.evolving or foe.mode != _modes[1]:
		return false
	if foe.global_position.distance_to(_positions[1]) > 0.12:
		return false
	return not ranged or user.global_position.distance_to(foe.global_position) <= 6.0

func pose() -> void :
	if _done or reaching:
		return


	if is_instance_valid(user) and is_instance_valid(foe) and age > 0.0 and _appearance_sampled:
		user.sprite.visible = _visible[0] if ranged else false
		if not ranged:
			user.label.visible = false
		foe.sprite.visible = false

func damaged(actor: Node, actual: int) -> void :
	if _done or reaching or released:
		return
	if actor == user:
		remaining = maxf(0.0, remaining - float(actual))
		if remaining <= 0.0:
			release()
	if actor.hp <= 0:
		cancel()

func release() -> void :
	if released or _done:
		return
	released = true


	for actor in [user, foe]:
		if is_instance_valid(actor) and actor.combat.binding == self:
			actor.combat.binding = null

func cancel() -> void :
	if _done:
		return
	_done = true
	for i in _visible.size():
		var actor = [user, foe][i]
		if is_instance_valid(actor):
			if actor.combat.binding == self:
				actor.combat.binding = null
			if is_instance_valid(actor.sprite):
				actor.sprite.visible = _visible[i]
			actor.refresh_label()
			if actor.tree_exiting.is_connected(cancel):
				actor.tree_exiting.disconnect(cancel)
	queue_free()

func _exit_tree() -> void :
	if not _done:
		cancel()

func _smooth(p: float) -> float:
	p = clampf(p, 0.0, 1.0)
	return p * p * (3.0 - 2.0 * p)

func _pic(tex: Texture2D, at: Vector2, size_px: Vector2, angle: = 0.0, flip: = false) -> void :
	draw_set_transform(at, angle, Vector2(-1 if flip else 1, 1))
	draw_texture_rect(tex, Rect2( - size_px * 0.5, size_px), false)
	draw_set_transform(Vector2.ZERO)

func _draw() -> void :
	var cam: = get_viewport().get_camera_3d()
	if cam == null or not is_instance_valid(user) or not is_instance_valid(foe):
		return
	var feet: = cam.unproject_position(foe.global_position)
	var ppm: = feet.distance_to(cam.unproject_position(foe.global_position + cam.global_basis.y))
	_vertical_ppm = absf(cam.unproject_position(foe.global_position + Vector3.UP).y - feet.y)
	var from: = cam.unproject_position(user.global_position + Vector3.UP * user.look_height() * 0.4)
	if reaching:
		var end: = feet - Vector2(0, foe.look_height() * ppm * 0.4)
		_strand(from, from.lerp(end, _smooth(age / 0.24)), ppm)
		return
	if age <= 0.0 or not _appearance_sampled:
		return
	var grip: = _smooth(age / CAPTURE) * (1.0 - _smooth(release_time / RELEASE))
	var pulse_age: = fposmod(hold_time, 1.0)
	var pulse: = sin(pulse_age / 0.38 * PI) if age >= CAPTURE and not released and pulse_age < 0.38 else 0.0
	var thick: float = (10.0 if user.species == "Onix" else 11.0) * _pixel_m * ppm
	if ranged:
		thick = maxf(3.0, foe.look_height() * ppm * 0.19)
		_strand(from, feet - Vector2(0, thick), ppm)
	var target_h: = _held_size.y * _vertical_ppm * 0.7
	var rx: = maxf(target_h * 0.36 + thick * 0.18, thick * 0.85 if user.species == "Onix" else 0.0) * (1.0 - 0.14 * pulse)
	var ry: = maxf(3.0, thick * 0.22) * (1.0 - 0.1 * pulse)
	var rise: = thick * 0.7 * (1.0 + 0.1 * pulse)
	var base: = feet - Vector2(0, thick * 0.38)
	var points: = PackedVector2Array()
	var front: Array[bool] = []
	var start: = cam.unproject_position(user.global_position + _user_center)
	var side: = -1.0 if from.x > feet.x else 1.0
	for i in 181:
		var q: = float(i) / 180.0
		var theta: = q * TAU
		var initial: = start + Vector2(side * sin(q * PI * 1.2) * _user_size.x * ppm * 0.32, 
			(0.5 - q) * _user_size.y * _vertical_ppm * 0.65)
		if user.species == "Onix":
			var leg: = q * float(ONIX_CHAIN.size() - 1)
			var idx: = mini(int(leg), ONIX_CHAIN.size() - 2)
			var source: Vector2 = ONIX_CHAIN[idx].lerp(ONIX_CHAIN[idx + 1], leg - idx)
			initial = start + Vector2(side * (source.x / 62.0 - 0.5) * _user_size.x * ppm, 
				(source.y / 51.0 - 0.5) * _user_size.y * _vertical_ppm)
		if ranged:
			initial = feet - Vector2(0, target_h * 0.5)
		var coil: = base + Vector2(cos(theta) * rx, - q * rise + sin(theta) * ry)
		points.append(initial.lerp(coil, grip))
		front.append(grip > 0.15 and sin(theta) >= 0.0)
	_body(points, front, false, thick, ppm, grip, base, rx, rise)


	var lip: = base.y - rise * 0.25 + ry - thick * 0.5 * (_vertical_ppm / ppm)
	var center: = cam.unproject_position(foe.global_position + _foe_center).lerp(Vector2(feet.x, lip), grip)
	if pulse_age < 0.22 and age >= CAPTURE and not released:
		center.x += sin(pulse_age * 110.0) * sin(pulse_age / 0.22 * PI) * maxf(1.5, ppm * 0.05)
	_pic(_held_tex if grip > 0.05 else _foe_tex, center, _foe_size.lerp(_held_size * 0.7, grip) * Vector2(ppm, _vertical_ppm), _held_angle * grip)
	_body(points, front, true, thick, ppm, grip, base, rx, rise)
	if not released:
		var top: = minf(center.y - _foe_size.x * ppm * 0.4, base.y - rise - user.look_height() * ppm * 0.65)
		var bar: = Rect2(feet.x - 28, top - 13, 56, 5)
		draw_rect(bar.grow(1), Color("#182d24"))
		draw_rect(bar, Color("#526757"))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * (1.0 - remaining / maxf(strength, 0.001)), bar.size.y)), Color("#edd6a2"))

func _body(points: PackedVector2Array, fronts: Array[bool], front: bool, thick: float, ppm: float, 
		grip: float, base: Vector2, rx: float, rise: float) -> void :
	if not ranged and user.species == "Onix":
		var distance: = 999.0
		for i in points.size():
			if i > 0:
				distance += points[i].distance_to(points[i - 1])
			if distance < thick * 0.82 and i != points.size() - 1:
				continue
			distance = 0.0
			if fronts[i] == front:
				_pic(_rock_tex, points[i], Vector2(ROCK.get_size()) * _pixel_m * Vector2(ppm, _vertical_ppm), sin(float(i) / 180 * TAU) * 0.2)
	else:
		var path: = PackedVector2Array()
		for i in points.size():
			if fronts[i] == front:
				path.append(points[i])
			elif path.size() > 0:
				_tube(path, thick, front)
				path = PackedVector2Array()
		_tube(path, thick, front)
	if not front and not ranged and HEADS.has(user.species):
		var head: Texture2D = _head_tex if _head_tex != null else HEADS[user.species]
		var size_px: = Vector2(head.get_size()) * _pixel_m * Vector2(ppm, _vertical_ppm)
		var hold_at: = Vector2(base.x + rx + size_px.x * 0.5 - thick * 0.1, base.y - rise - size_px.y * 0.45)
		if user.species != "Onix":
			hold_at = Vector2(base.x + size_px.x * 0.12, base.y - rise - size_px.y * 0.32)
		var side: = -1.0 if cam_side() else 1.0
		var start: = get_viewport().get_camera_3d().unproject_position(user.global_position + _user_center)
		var initial: = points[-1] - Vector2(0, size_px.y * 0.3)
		if user.species == "Onix":
			initial = start + Vector2(side * (48.0 / 62.0 - 0.5) * _user_size.x * ppm, 
				(14.0 / 51.0 - 0.5) * _user_size.y * _vertical_ppm)
		var at: = initial.lerp(hold_at, grip)
		_pic(head, at, size_px, 0.16 * grip, true if grip > 0.5 else side < 0.0)

func _tube(path: PackedVector2Array, thick: float, front: bool) -> void :
	if path.size() < 2:
		return
	var tentacle: bool = user.species.begins_with("Tentac")
	var vine: bool = ranged and not tentacle
	var col: = Color("#51883e") if vine else (Color("#59a8c5") if tentacle else Color("#8b5cb4"))
	if user.species == "Arbok":
		col = Color("#7855a0")
	if user.species == "Tentacruel":
		col = Color("#c65f6c")
	draw_polyline(path, Color("#2a203a"), maxf(2.0, thick), true)
	draw_polyline(path, col, maxf(1.5, thick * 0.76), true)
	var highlight: = PackedVector2Array()
	for p in path:
		highlight.append(p - Vector2(0, thick * 0.18))
	var light: = col.lightened(0.25) if ranged else Color("#a27bc5" if user.species == "Arbok" else "#ad7dd0")
	draw_polyline(highlight, light, maxf(1.0, thick * 0.28), true)
	if front:
		if not ranged:
			var belly: = PackedVector2Array()
			for p in path:
				belly.append(p + Vector2(0, thick * 0.2))
			draw_polyline(belly, Color("#a18ab5" if user.species == "Arbok" else "#d9bb65"), maxf(1.0, thick * 0.25), true)
		else:
			for i in range(4, path.size(), 12):
				draw_circle(path[i] + Vector2(0, thick * 0.2), maxf(1.0, thick * 0.12), Color("#d9bb65") if not vine else Color("#86b758"))

func _strand(from: Vector2, to: Vector2, ppm: float) -> void :
	var tips: = int(STRANDS.get(user.species, 2))
	for i in tips:
		var path: = PackedVector2Array()
		for j in 25:
			var p: = float(j) / 24.0
			var end: = to if i == 0 else from.lerp(to, 0.72) + Vector2(0, (i - 1.0) * ppm * 0.22)
			path.append(from.lerp(end, p) + Vector2(0, sin(p * PI) * ppm * (0.18 + float(i) * 0.08)))
		_tube(path, maxf(3.0, ppm * 0.09), false)


func cam_side() -> bool:
	var cam: = get_viewport().get_camera_3d()
	return cam.unproject_position(user.global_position).x > cam.unproject_position(foe.global_position).x





func _sample_appearance() -> void :
	_appearance_sampling = true


	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	if _done or not is_instance_valid(user):
		return
	_appearance_sampled = true
	var cam: = get_viewport().get_camera_3d()
	if user.species != "Onix" or cam == null or DisplayServer.get_name() == "headless":
		return
	var spr: Sprite3D = user.sprite
	var image: = spr.texture.get_image()
	var cell: = Vector2i(image.get_size()) / Vector2i(spr.hframes, spr.vframes)
	image = image.get_region(Rect2i(Vector2i(spr.frame % spr.hframes, spr.frame / spr.hframes) * cell, cell))
	var screen: = get_viewport().get_texture().get_image()
	if screen == null or screen.is_empty():
		return


	var to_pixels: = get_viewport().get_stretch_transform()
	var samples: = {}
	for y in image.get_height():
		for x in image.get_width():
			var raw: = image.get_pixel(x, y)
			if raw.a < 0.95:
				continue
			var sx: = (float(x) + 0.5 - cell.x * 0.5 + spr.offset.x) * spr.pixel_size * spr.scale.x
			if spr.flip_h:
				sx *= -1.0
			var sy: = (cell.y * 0.5 - float(y) - 0.5 + spr.offset.y) * spr.pixel_size * spr.scale.y
			var at: = Vector2i(to_pixels * cam.unproject_position(spr.global_position + cam.global_basis.x * sx + (Vector3.UP if spr.billboard == BaseMaterial3D.BILLBOARD_FIXED_Y else cam.global_basis.y) * sy))
			if not Rect2i(Vector2i.ZERO, screen.get_size()).has_point(at):
				continue
			var key: = raw.to_rgba32()
			if not samples.has(key):
				samples[key] = [[], [], []]
			var colour: = screen.get_pixelv(at)
			for c in 3:
				samples[key][c].append(colour[c])
	var palette: = {}
	for key in samples:
		var colour: = Color.WHITE
		for c in 3:
			var channel: Array = samples[key][c]
			channel.sort()
			colour[c] = float(channel[channel.size() / 2])
		palette[key] = colour
	_head_tex = _match_palette(HEADS.Onix, palette)
	_rock_tex = _match_palette(ROCK, palette)

func _match_palette(tex: Texture2D, palette: Dictionary) -> Texture2D:
	var image: = tex.get_image()
	for y in image.get_height():
		for x in image.get_width():
			var raw: = image.get_pixel(x, y)
			if raw.a > 0.95 and palette.has(raw.to_rgba32()):
				image.set_pixel(x, y, palette[raw.to_rgba32()])
	return ImageTexture.create_from_image(image)
