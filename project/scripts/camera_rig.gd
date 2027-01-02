extends Node3D



@export var target_path: NodePath
@export_range(15.0, 75.0) var pitch_deg: = 38.0
@export var distance: = 16.0
@export var battle_extra_per_meter: = 0.9
@export var follow_sharpness: = 6.0

@export var dof_band: = 3.5

@export var occluder_alpha: = 0.05
@export var tree_occluder_alpha: = 0.35
@export var occluder_half_width: = 5.0


@export var building_alpha: = 0.4

var _punch_cur: = 0.0
var target: Node3D
var _farewell_partner: Node3D
var _return_age := 1.0
var _a: Node3D
var _b: Node3D
var _arcade_shot := 0.0
var _league_pitch := 0.0
var _duel_side := 0.0
var _duel_orbit := 0.0
var _encounter:=preload("res://scripts/coast/combat_lens.gd").new()
var _dist: = 16.0
var _shake: = 0.0
var _shake_age := 0.0


var _punch: = 0.0
var _punch_t: = 0.0
var _shake_decay: = 2.5
var _recoil: = Vector3.ZERO

var clearing_owner: Node
var clearing_at: = Vector3.ZERO
var _fixed: = false
var _fixed_at: = Vector3.ZERO
var _fixed_dist: = 16.0




const ZOOM_PAD: = 2.2
const ZOOM_MIN_DIST: = 9.0



const ZOOM_OUT_RATE: = 6.0
const ZOOM_IN_RATE: = 1.0
const ZOOM_DEADBAND: = 0.3


var _fighters: Array = []

var _zone_dist: = 0.0



var _zone_yaw: = 0.0
var _zone_pitch: = 0.0
var _yaw_off: = 0.0
var _pitch_off: = 0.0




var _zone_pitch_near: = 0.0
var _pitch_near_rect: = Rect2()


var _far: = 480.0
var _hold_zoom := 0.0
var _base_fov := 42.0
var _trail_shot := 0.0
var _mounted_shot := 0.0
var _rider_dialog := 0.0
var _swim_shot := 0.0
var _flight_shot := 0.0
var _saddle_shot := 0.0
var _gym_shot := 0.0
var _dialog_shot := 0.0
var _pat_blend := .0
var _pat_offset := Vector3.ZERO
var _pat_angle := .0
var _pat_large := .0
var _duo_focus := Vector3.ZERO
var _duo_near := .0
var _duo_height := 1.
var _duo_side := .0
var _duo_angle := .0
var _duo_model := 0
var _duo_manual := 0
var _cropped_observer:Node3D
var _dialog_dof_active := false
var _saved_dof_far_enabled := false
var _saved_dof_far_transition := 28.0
var _user_yaw := 0.0
var _user_pitch := 0.0
var _grade_pitch := 0.0
var _user_zoom := 0.0
var _boom_zoom := 0.0
var _guard:=preload("res://scripts/coast/lens_guard.gd").new()
var _rmb_dragging := false
var _move_pullback := 0.0
var _look_ahead := Vector3.ZERO
var _last_target_pos := Vector3.ZERO
var _has_last_target := false

@onready var camera: Camera3D = $Camera3D


func _ready() -> void :
	add_to_group("camera_rig")
	target = get_node_or_null(target_path) as Node3D
	_dist = distance
	_far = camera.far if camera else _far
	_base_fov = camera.fov if camera else _base_fov
	if target:
		global_position = target.global_position
	_apply()



# Movement, scripted walks and model facing use the very same field heading.
func field_heading() -> float:
	return _yaw_off + _user_yaw * _trail_shot

func center_orbit() -> void:
	_duo_manual = 0
	_user_yaw = 0.0
	_user_pitch = 0.0
	_user_zoom = 0.0

func _unhandled_input(event: InputEvent) -> void:
	if Game.menu_open or _dialog_shot > 0.1 or _trail_shot < 0.2 or _in_battle():
		_rmb_dragging = false
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_rmb_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_MIDDLE and mb.pressed:
			center_orbit()
		elif mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var direction := -1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
			_user_zoom = clampf(_user_zoom + direction * 0.58 * mb.factor, -1.25, 6.6)
	elif event is InputEventMouseMotion and _rmb_dragging and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		var mm := event as InputEventMouseMotion
		_duo_manual = _duo_model
		_user_yaw = wrapf(_user_yaw - mm.relative.x * 0.22, -180.0, 180.0)
		_user_pitch = clampf(_user_pitch + mm.relative.y * 0.16, -23.0, 43.0)


func snap() -> void :
	_return_age = 1.0
	_guard.reset()
	if is_instance_valid(target):
		global_position = target.global_position
	_dist = _base_dist()
	_look_ahead = Vector3.ZERO
	_has_last_target = false
	_move_pullback = 0.0
	reset_physics_interpolation()
	_apply()






func _drawn(n: Node3D) -> Vector3:
	return n.get_global_transform_interpolated().origin




func set_zone_distance(d: float) -> void :
	_zone_dist = maxf(d, 0.0)



func set_zone_camera(yaw: float, pitch: float) -> void :
	_zone_yaw = yaw
	_zone_pitch = pitch




func set_zone_camera_near(pitch: float, rect: Rect2) -> void :
	_zone_pitch_near = pitch
	_pitch_near_rect = rect



func _pitch_near_blend() -> float:
	if _pitch_near_rect.size.x <= 0.0 or not is_instance_valid(target):
		return 0.0
	var p: = target.global_position
	if p.z < _pitch_near_rect.position.y or p.z > _pitch_near_rect.end.y:
		return 0.0
	return clampf((p.x - _pitch_near_rect.position.x) / _pitch_near_rect.size.x, 0.0, 1.0)




func set_zone_far(d: float) -> void :
	if camera:
		camera.far = d if d > 0.0 else _far




func _flat_camera() -> bool:
	var d: = get_node_or_null("/root/Debug")
	return d != null and bool(d.flat_camera)


func _base_dist() -> float:
	return _zone_dist if _zone_dist > 0.0 else distance




func shake(amount: float, secs: = 0.0) -> void :
	if amount <= 0.0 or amount < _shake:
		return
	_shake = amount
	_shake_age = 0.0
	_shake_decay = maxf(amount / secs, 0.001) if secs > 0.0 else 2.5


# Camera-space displacement sampled in seconds, independent of gameplay RNG.
func _impact_offset(delta: float) -> Vector3:
	var offset := _recoil
	if _shake > 0.0:
		offset += Vector3(sin(_shake_age * TAU * 11.0), cos(_shake_age * TAU * 8.0) * 0.7, 0.0) * _shake
		_shake_age += delta
		_shake = maxf(_shake - delta * _shake_decay, 0.0)
	_recoil *= exp(-22.0 * delta)
	if _recoil.length_squared() < 0.000001:
		_recoil = Vector3.ZERO
	return offset


func shake_dir(world_dir: Vector3, amount: float, secs: = 0.14) -> void :
	var flat := Vector3(world_dir.x, 0.0, world_dir.z)
	if flat.length_squared() > 0.0001 and camera != null:
		flat = flat.normalized()
		# Project world impact direction into camera local XY for crisp directional recoil.
		var right := camera.global_basis.x
		var up := camera.global_basis.y
		var impulse := Vector3(flat.dot(right), flat.dot(up) * 0.55 - 0.12, 0.0) * amount
		if impulse.length_squared() >= _recoil.length_squared():
			_recoil = impulse
	shake(amount * 0.45, secs)



func punch(zoom: = 0.09) -> void :
	_punch = maxf(_punch, zoom)
	_punch_t = 0.26


func punch_zoom(amount: float) -> void :
	punch(clampf(amount * 0.08, 0.06, 0.22))


func focus_battle(a: Node3D, b: Node3D) -> void :
	focus_fighters([a, b])




func focus_fighters(list: Array) -> void :
	if _fixed:

		var st: = get_node_or_null("/root/Settings")
		if st != null and bool(st.zoom_battle):
			_fighters = list.filter( func(f): return is_instance_valid(f))
		return
	_a = list[0] if list.size() > 0 else null
	_b = list[1] if list.size() > 1 else null



func focus_fixed(at: Vector3, dist: float) -> void :
	_fixed = true
	_fixed_at = at
	_fixed_dist = dist
	_a = null
	_b = null
	_fighters.clear()
	# The encounter may be raised after this frame's camera tick. Prime
	# the live lens immediately so the first draw uses the opening frame.
	if Battle.in_battle and Battle._intro and Battle.trainer_battle.is_empty() and not _encounter.active:
		if _encounter.frame(self,0.):
			_encounter.frame_arrival(camera)
			# Commit the new eye before an early render or an intro that
			# starts between the normal camera and viewport updates.
			camera.force_update_transform()
			_frame_observer()






func visible_ground(dist: float) -> Vector2:
	var p: = deg_to_rad(pitch_deg)
	var f: = deg_to_rad(camera.fov * 0.5)
	var h: = dist * sin(p)
	return Vector2(dist * cos(p) - h / tan(p + f), dist * cos(p) - h / tan(maxf(p - f, 0.05)))








func zoom_fit_dist(pa: Vector3, pb: Vector3, ha: = 0.0, hb: = 0.0) -> float:
	return zoom_fit_points([pa, pb], [ha, hb])



func zoom_fit_points(pts: Array, heights: Array) -> float:
	var ax: = _cam_axes()
	var away: = 1.0 / maxf(tan(deg_to_rad(pitch_deg)), 0.1)


	var sum: = Vector3.ZERO
	for p in pts:
		sum += p
	var focus: = sum / maxf(float(pts.size()), 1.0)
	var all: Array = pts.duplicate()
	for i in pts.size():
		all.append(pts[i] - ax[0] * (float(heights[i]) * away))
	var fwd_c: = focus.dot(ax[0])
	var side_c0: = focus.dot(ax[1])
	var ext_fwd: = 0.0
	var ext_side: = 0.0
	for p in all:
		ext_fwd = maxf(ext_fwd, absf(p.dot(ax[0]) - fwd_c))
		ext_side = maxf(ext_side, absf(p.dot(ax[1]) - side_c0))
	var unit: = visible_ground(1.0)
	var fwd_c0: = maxf(minf(unit.x, - unit.y), 0.05)
	var size: = get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(16, 9)
	var side_c: = tan(deg_to_rad(camera.fov) * 0.5) * maxf(size.x / maxf(size.y, 1.0), 0.35)
	var side: = ext_side + ZOOM_PAD
	var fwd: = ext_fwd + ZOOM_PAD * 0.7
	return maxf(side / side_c, fwd / fwd_c0)




func _body_height(n: Node3D) -> float:
	if n == null:
		return 0.0
	if n.has_method("model_nameplate_anchor"):
		var crown: Vector3 = n.call("model_nameplate_anchor")
		return clampf(crown.y - n.global_position.y, 0.3, 5.0)
	if n.has_method("look_height"):
		return float(n.call("look_height"))
	return 0.0


func hold_clearing(owner: Node, at: Vector3) -> void :
	clearing_owner = owner
	clearing_at = at


func release_clearing(owner: Node) -> void :
	if clearing_owner == owner:
		clearing_owner = null


func focus_follow(t: Node3D, frame_with: Node3D = null) -> void :
	if is_instance_valid(_farewell_partner) and _farewell_partner == t:
		_return_age = 0.0
		_has_last_target = false
		_look_ahead = Vector3.ZERO
	elif frame_with != null or target != t:
		_return_age = 1.0
	_farewell_partner = frame_with
	_encounter.clear()
	_fixed = false
	_a = null
	_b = null
	_fighters.clear()
	target = t


func _process(delta: float) -> void :
	if Transitions.terrain_focus.is_finite():
		# The player remains in the old zone until all destination collisions
		# are ready. Only the hidden camera follows the incremental builder.
		global_position = Transitions.terrain_focus
		_apply(delta)
		return
	var focus: = global_position
	var want: = _base_dist()
	var zooming: = false
	var duel_pitch := 0.0
	var orbit := 0.0
	var close_duel := 0.0
	if _fixed:
		focus = _fixed_at
		want = _fixed_dist
		_fighters = _fighters.filter( func(f): return is_instance_valid(f) and f.is_inside_tree())
		var league := Battle.in_battle and not Battle._intro and not Battle._ending \
				and is_instance_valid(target) and Game.event_zone(target) == "league_arena"
		if league and _fighters.size() == 1 and (Battle._switching or Battle._foe_switching):
			# A recall briefly removes one body. Do not chase the remaining opponent.
			focus = global_position
			want = _dist
			duel_pitch = _league_pitch
			orbit = _duel_orbit
		elif not _fighters.is_empty():
			var pts: Array = []
			var heights: Array = []
			var sum: = Vector3.ZERO
			for f in _fighters:
				var feet: = _drawn(f)
				sum += feet
				pts.append(feet)
				heights.append(_body_height(f))
			zooming = true
			focus = sum / float(_fighters.size())
			# Keep feet above the skills and leave space above tall models for their plates.
			var tallest := float(heights.max())
			focus.y += minf(1.3, tallest * 0.42)
			var safe_distance := ZOOM_MIN_DIST + clampf((tallest - 1.0) * 1.65, 0.0, 4.5)
			if league and pts.size() == 2:
				# Lift the camera when fighters line up in depth. Combat input uses the camera basis.
				var span: Vector3 = pts[0] - pts[1]
				var gap := Vector2(span.x, span.z).length()
				close_duel = 1.0 - smoothstep(2.25, 4.4, gap)
				var depth := absf(span.z) / maxf(gap, 0.1)
				var aligned := smoothstep(0.35, 0.95, depth)
				var contact := 1.0 - smoothstep(0.95, 2.4, gap)
				# Resolve the nearest broadside from the current heading, including
				# re-entry from the other side. Retain the flank within the dead zone.
				var heading := wrapf(rad_to_deg(atan2(span.x, span.z)), -90.0, 90.0)
				var steering := Input.get_vector("move_left", "move_right", "move_up", "move_down")
				if gap > 1.65 or aligned < 0.08:
					_duel_side = 0.0
				elif _duel_side == 0.0 and aligned > 0.4 and gap < 1.5 and steering.is_zero_approx():
					_duel_side = -1.0 if heading > 0.0 else 1.0
				if _duel_side != 0.0:
					orbit = clampf(heading + _duel_side * 89.0, -90.0, 90.0) * smoothstep(0.06, 0.55, aligned)
				# During the return arc, depth is relative to the rotating lens.
				var lens_depth := absf(cos(deg_to_rad(heading - _duel_orbit)))
				duel_pitch = close_duel * (6.0 + contact * 9.0 + (24.0 - contact * 9.0) * smoothstep(0.52, 0.97, lens_depth))
				# The standard ground fit projects crowns at the low walk-in angle.
				# Keep room for tall models and avoid cropping them on narrow screens.
				var vp := get_viewport().get_visible_rect().size
				var half_width := tan(deg_to_rad(camera.fov * 0.5)) * vp.x / maxf(vp.y, 1.0)
				# Project onto the lens axes. Both components contribute during an orbit.
				var lens_span := span.rotated(Vector3.UP, -rotation.y)
				var side_fit := (absf(lens_span.x) * 0.5 + ZOOM_PAD) / maxf(half_width, 0.1)
				var tight := maxf(maxf(10.6, safe_distance) - contact * aligned * 1.45, side_fit)
				want = lerpf(_fixed_dist, minf(tight, _fixed_dist), close_duel)
				# The arena's default framing can clip both fighters in portrait.
				# Allow extra distance for bodies, without magnifying the full scenery pad.
				var body_fit := (absf(lens_span.x) * 0.5 + 1.0) / maxf(half_width, 0.1)
				want = maxf(want, body_fit + absf(lens_span.z) * 0.5)
			else:
				want = minf(maxf(zoom_fit_points(pts, heights), safe_distance), _fixed_dist)
	elif is_instance_valid(_a) and is_instance_valid(_b):
		var pa: = _drawn(_a)
		var pb: = _drawn(_b)
		focus = (pa + pb) * 0.5
		want = distance * 0.85 + pa.distance_to(pb) * battle_extra_per_meter
	elif is_instance_valid(clearing_owner):
		focus = clearing_at
	elif is_instance_valid(target):
		var drawn_pos := _drawn(target)
		var speed := 0.0
		if _has_last_target and delta > 0.0001:
			var vel := (drawn_pos - _last_target_pos) / delta
			vel.y = 0.0
			speed = vel.length()
			var want_ahead := vel.normalized() * clampf(speed * 0.13, 0.0, 0.82) if speed > 0.4 else Vector3.ZERO
			_look_ahead = _look_ahead.lerp(want_ahead * _trail_shot * (1.0 - _dialog_shot), 1.0 - exp(-3.5 * delta))
		_last_target_pos = drawn_pos
		_has_last_target = true
		var want_pull := clampf((speed - 2.2) * 0.22, 0.0, 1.15) * _trail_shot * (1.0 - _dialog_shot)
		_move_pullback = lerpf(_move_pullback, want_pull, 1.0 - exp(-3.0 * delta))
		focus = _bounded(drawn_pos + _look_ahead)
		# During a farewell keep the player as a reference while tracking
		# the departing trainer. Leave both heads and the near feet in shot.
		if Game.cutscene and is_instance_valid(_farewell_partner) and _farewell_partner.is_inside_tree():
			var anchor := _drawn(_farewell_partner)
			focus = _bounded(anchor.lerp(drawn_pos, .594) + Vector3.UP * .663)
			var span := get_viewport().get_visible_rect().size
			var half_height := maxf(.08, tan(deg_to_rad(_base_fov * .5)) * .876)
			var half_width := half_height * maxf(.35, span.x / maxf(1.,span.y))
			var axes := _cam_axes()
			var tilt := deg_to_rad(pitch_deg)
			for point: Vector3 in [anchor, drawn_pos]:
				var z := (point - focus).dot(axes[0])
				var x := absf((point - focus).dot(axes[1])) + .47
				for high: float in [0., 1.77]:
					var y := point.y + high - focus.y
					var depth := cos(tilt) * z + sin(tilt) * y
					var up := cos(tilt) * y - sin(tilt) * z
					want = maxf(want, depth + maxf(x / half_width, absf(up) / half_height))
		if _dialog_shot > 0.005:
			var partner := _dialogue_partner()
			if partner != null:
				var mid := (drawn_pos + _drawn(partner)) * 0.5
				focus = focus.lerp(_bounded(mid), _dialog_shot)
	var framed:=_encounter.frame(self,delta)
	var follow_rate:=follow_sharpness
	if _return_age < 1.0:
		_return_age = minf(1.0, _return_age + delta)
		follow_rate *= lerpf(.18, 1.0, smoothstep(.01, .34, _return_age))
	if framed:
		focus=_encounter.focus
		want=_encounter.distance
		orbit=_encounter.yaw
		duel_pitch=_encounter.pitch-pitch_deg
		follow_rate=_encounter.follow
		zooming=true
	global_position = global_position.lerp(focus, 1.0 - exp( - follow_rate * delta))
	var dist_rate: = 3.0
	if zooming:

		var zoom_in := ZOOM_IN_RATE + 1.4 * close_duel
		if framed:zoom_in=_encounter.approach
		dist_rate = ZOOM_OUT_RATE if want > _dist else (zoom_in if want < _dist - (.096 if framed else ZOOM_DEADBAND) else 0.0)
	if dist_rate > 0.0:
		_dist = lerpf(_dist, want, 1.0 - exp( - dist_rate * delta))
	if _punch_t > 0.0:
		_punch_t = maxf(_punch_t - delta, 0.0)
		var pp: = 1.0 - _punch_t / 0.26
		_punch_cur = _punch * (1.0 - (1.0 - pow(1.0 - pp, 3.0)))
	else:
		_punch_cur = 0.0




	var reset: = _flat_camera()


	var rate: = 12.0 if reset else 1.1
	if not _fixed or not Battle.in_battle or reset:
		_duel_side = 0.0
	var base_yaw := _yaw_off - _duel_orbit
	_duel_orbit = move_toward(_duel_orbit, orbit, minf(125.0 * delta, absf(orbit - _duel_orbit) * (1.0 - exp(-6.0 * delta))))
	_yaw_off = lerpf(base_yaw, 0.0 if reset else _zone_yaw, 1.0 - exp( - rate * delta)) + _duel_orbit
	var pitch_target: = 0.0 if (reset or _in_battle()) else _zone_pitch
	_league_pitch = lerpf(_league_pitch, duel_pitch, 1.0 - exp(-4.0 * delta)) if _fixed and Battle.in_battle and not reset else 0.0


	if not reset and not _in_battle() and _pitch_near_rect.size.x > 0.0:
		pitch_target = lerpf(_zone_pitch, _zone_pitch_near, _pitch_near_blend())
	_pitch_off = lerpf(_pitch_off, pitch_target, 1.0 - exp( - rate * delta))
	_apply(delta)
	camera.position += camera.basis * _impact_offset(delta)
	_fade_occluders()
	_fade_buildings(delta)
	_frame_observer()





const Props: = preload("res://scripts/world/props.gd")
const FADE_RADIUS: = 18.0
var _fading: = {}





func _cam_axes() -> Array:
	var b: = global_transform.basis
	return [Vector3(b.z.x, 0.0, b.z.z).normalized(), Vector3(b.x.x, 0.0, b.x.z).normalized()]




func _cam_span(r: Rect2, f: Vector3, d: Vector3, s: Vector3) -> PackedFloat32Array:
	var c: = Vector2(r.position.x + r.size.x * 0.5 - f.x, r.position.y + r.size.y * 0.5 - f.z)
	var hx: = r.size.x * 0.5
	var hz: = r.size.y * 0.5
	var ac: = c.x * d.x + c.y * d.z
	var ar: = absf(hx * d.x) + absf(hz * d.z)
	var sc: = c.x * s.x + c.y * s.z
	var sr: = absf(hx * s.x) + absf(hz * s.z)
	return PackedFloat32Array([ac - ar, ac + ar, sc - sr, sc + sr])


func _fade_occluders() -> void :
	var f: = global_position
	var ax: = _cam_axes()
	var d: Vector3 = ax[0]
	var s_axis: Vector3 = ax[1]

	for n in get_tree().get_nodes_in_group("fade_occluder"):
		var s: = n as Sprite3D
		if s == null:
			continue
		var off: = s.global_position - f
		var along: = off.x * d.x + off.z * d.z
		var side: = off.x * s_axis.x + off.z * s_axis.z
		var cover: = along > 0.8 and along < _dist and absf(side) < occluder_half_width
		if cover and s.alpha_cut != SpriteBase3D.ALPHA_CUT_DISABLED:
			s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
			s.modulate.a = occluder_alpha
		elif not cover and s.alpha_cut == SpriteBase3D.ALPHA_CUT_DISABLED:
			s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
			s.modulate.a = 1.0



func _fade_target(n: Node3D, f: Vector3) -> float:
	var ax: = _cam_axes()
	var d: Vector3 = ax[0]
	var s_axis: Vector3 = ax[1]
	if n.is_in_group("fade_building") and n.has_meta("rect"):
		var r: Rect2 = n.get_meta("rect")
		var height: float = n.get_meta("height", 5.0)
		var tan_p := maxf(tan(-camera.rotation.x), 0.1)


		var sp: = _cam_span(r, f, d, s_axis)
		var back_dist: = float(sp[0])
		var hidden: bool = back_dist > 0.0 and back_dist < height / tan_p and sp[2] < 0.0 and sp[3] > 0.0
		return 1.0 - building_alpha if hidden else 0.0
	if _in_battle():
		return 1.0 if _in_battle_view(n, f) else 0.0
	var alpha: = float(n.get_meta("occluder_alpha", tree_occluder_alpha)) if n.has_meta("tree_card") else occluder_alpha

	if n.get_meta("fade_foreground", false) and _in_battle_view(n, f):
		return 1.0 - alpha
	var p: = n.global_position
	var off: = p - f
	var along: = off.x * d.x + off.z * d.z
	var side: = off.x * s_axis.x + off.z * s_axis.z
	var cover: = along > 0.8 and along < _dist * 0.8
	if n.has_meta("rect"):


		var r2: Rect2 = n.get_meta("rect")
		if r2.has_point(Vector2(f.x, f.z)):


			cover = true
		else:
			var sp2: = _cam_span(r2, f, d, s_axis)
			if n.has_meta("tree_card"):


				var reach: = float(n.get_meta("height", 100.0)) / maxf(tan(-camera.rotation.x), 0.1)
				cover = sp2[1] > 0.8 and sp2[0] < minf(_dist * 0.8, reach)
			cover = cover and sp2[2] < 0.0 and sp2[3] > 0.0
	else:
		cover = cover and absf(side) < occluder_half_width
	return 1.0 - alpha if cover else 0.0




func _in_battle() -> bool:
	return _fixed or (is_instance_valid(_a) and is_instance_valid(_b))




func _in_battle_view(n: Node3D, f: Vector3) -> bool:
	var r: Rect2
	if n.has_meta("rect"):
		r = n.get_meta("rect")
	else:
		r = Rect2(n.global_position.x - 1.0, n.global_position.z - 1.0, 2.0, 2.0)


	var ax: = _cam_axes()
	var sp: = _cam_span(r, f, ax[0], ax[1])
	var cam_along: = cos(deg_to_rad(pitch_deg+_league_pitch)) * _dist
	if sp[1] < 0.5 or sp[0] > cam_along + 2.0:
		return false
	var size: = get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(16, 9)

	var aspect: = maxf(size.x / maxf(size.y, 1.0), 16.0 / 9.0)
	var half_w: = _dist * tan(deg_to_rad(camera.fov) * 0.5) * aspect + 1.0
	return sp[3] > - half_w and sp[2] < half_w


var _dissolving:=false

func _make_room(eye:Vector3,at:Vector3)->void:
	# Only the foreground of a close exploration camera. Actors behind the
	# player, in conversation or in battle retain their full silhouette.
	var allowed:=_trail_shot>.62 and not _in_battle() and not Battle.in_battle and not Game.cutscene and not Game.talking
	if not allowed and not _dissolving:return
	var axis:=Vector2(at.x-eye.x,at.z-eye.z)
	var span:=axis.length()
	axis=axis.normalized()
	_dissolving=false
	for model in get_tree().get_nodes_in_group("coast_passerby"):
		var value:=.0
		if allowed and span>1.89 and model.is_visible_in_tree() and not (model.get_instance_id()==_duo_model and _duo_near>.62):
			var pos:Vector3=model.global_position
			var rel:=Vector2(pos.x-eye.x,pos.z-eye.z)
			var depth:=rel.dot(axis)
			if depth>-.72 and depth<span-.48 and absf(pos.y-at.y)<2.521:
				var half:=clampf(model.display_height*.223,.292,.619)
				var width:=half+minf(depth*.182,.342)
				var cover:=1.-smoothstep(width,width+.301,absf(rel.cross(axis)))
				var edge:=1.-smoothstep(span-1.137,span-.48,depth)
				var close:=1.-smoothstep(.953,1.573,rel.length())
				value=maxf(close,cover*edge)
				if value>0.:_dissolving=true
		if value>0. or model._dissolve>0.:model.clear_sight(value)


# During a close duel, avoid the half hat and backpack that would fill
# the near edge. Keep trainers in wide views and restore the field pose
# before control returns. This touches only the animated visual subtree.
func _frame_observer()->void:
	var cropped:Node3D
	if _fixed and Battle.in_battle and not Battle._ending and _encounter.active and is_instance_valid(target) and target.is_in_group("player") and not _fighters.has(target):
		var actor:Node3D=target._model_visual
		if is_instance_valid(actor) and actor._model_ready and actor.visible:
			var floor_point:=_drawn(target)
			var upper:Vector3=floor_point+Vector3.UP*actor.display_height
			if not camera.is_position_behind(upper):
				var height:=get_viewport().get_visible_rect().size.y
				var threshold:=.886 if _cropped_observer==actor._motion else .965
				var bottom:=camera.unproject_position(floor_point).y/height
				var top:=camera.unproject_position(upper).y/height
				if bottom>threshold and top>.38:cropped=actor._motion
	if _cropped_observer==cropped:return
	if is_instance_valid(_cropped_observer):_cropped_observer.show()
	_cropped_observer=cropped if cropped and cropped.visible else null
	if _cropped_observer:_cropped_observer.hide()


func _fade_buildings(delta: float) -> void :
	var f: = global_position

	var radius: = maxf(FADE_RADIUS, camera.global_position.distance_to(f) + 4.0)
	var eye: = camera.global_position
	var at: = target.global_position if is_instance_valid(target) else f
	_make_room(eye,at)
	var walking: bool = is_instance_valid(target) and target.has_method("set_cover_outline") and not _in_battle() and not Game.is_busy() and not Game.biking and target.riding_slot() < 0
	var outline_ready: bool = walking and target.supports_cover_outline()
	var covered := false
	var closest_friend := Vector3(0.,-100.,0.)
	var sight_points := PackedVector3Array([at + Vector3.UP, at + Vector3.UP * 0.2, at + Vector3.UP * 1.65])
	if not _in_battle():
		for buddy in get_tree().get_nodes_in_group("companion"):
			if buddy is Node3D and buddy.is_visible_in_tree() and buddy.global_position.distance_squared_to(at) <= 36.0:
				if closest_friend.distance_squared_to(at) > buddy.global_position.distance_squared_to(at):
					closest_friend = buddy.global_position
				sight_points.append(buddy.global_position + Vector3.UP * 0.45)
				sight_points.append(buddy.global_position + Vector3.UP * 1.15)
				# Bridge the gap while the pair crosses a narrow foreground prop.
				if buddy.global_position.distance_squared_to(at) <= 9.0:
					sight_points.append(at.lerp(buddy.global_position, 0.5) + Vector3.UP * 0.9)
	# Query solid trees only in cells touched by a sight line. Keep the
	# previous frame's hidden trees until they have been restored below.
	var sight := Rect2(Vector2(eye.x, eye.z), Vector2.ZERO)
	for point in sight_points:
		sight = sight.expand(Vector2(point.x, point.z))
	for n in Props.faders_near(f, radius, sight.grow(0.01)):
		_fading[n] = true
	RenderingServer.global_shader_parameter_set("meadow_center", at)
	RenderingServer.global_shader_parameter_set("meadow_friend", closest_friend)
	for n in _fading.keys():
		if not is_instance_valid(n) or not n.is_inside_tree():
			_fading.erase(n)
			continue
		if n.has_meta("wall_bounds"):
			# The short orbit can be entirely inside a building. Cut only the
			# obstructing house, leaving its shadow and collision in the world.
			var wall: AABB = n.get_meta("wall_bounds")
			var masked := bool(n.get_meta("cut_away", false))
			var near_box := wall.grow((.22 if masked else .085)+float(n.get_meta("coast_eave",.0)))
			var blocked := near_box.has_point(eye) or near_box.intersects_segment(eye, at + Vector3.UP) != null
			if n.has_meta("guiding_harbour"):blocked=false
			if blocked != masked:
				n.set_meta("cut_away", blocked)
				if n.has_meta("coast_label"):
					n.get_meta("coast_label").visible = not blocked
				for geom: MeshInstance3D in n.get_meta("geoms", []):
					geom.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if blocked else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if not blocked:
				_fading.erase(n)
			continue
		if n.has_meta("sight_bounds"):
			var prop_box: AABB = n.get_meta("sight_bounds")
			prop_box = prop_box.grow(0.22 if n.visible else 0.38)
			var overlaps := false
			for point in sight_points:
				if prop_box.intersects_segment(eye, point) != null:
					overlaps = true
					break
			if n.visible == overlaps:
				n.visible = not overlaps
			if not overlaps:
				_fading.erase(n)
			continue
		# Solid trees use opaque meshes, so the billboard fade shader cannot reveal the path.
		if n.has_meta("solid_tree"):
			var tree_mesh := n.get_meta("solid_tree") as MeshInstance3D
			if is_instance_valid(tree_mesh) and tree_mesh.is_inside_tree():
				var inv_tree := tree_mesh.global_transform.affine_inverse()
				var local_eye := inv_tree * eye
				# World-space clearance for shoulders and near plane, with hysteresis on exit.
				var current_shadow := tree_mesh.cast_shadow
				var hidden := current_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				var margin := 0.55 if hidden else 0.34
				var scales := tree_mesh.global_basis.get_scale().abs()
				var box := tree_mesh.get_aabb().grow(margin / maxf(0.001, scales[scales.min_axis_index()]))
				var blocked := box.has_point(local_eye)
				for point in sight_points:
					if blocked or box.intersects_segment(local_eye, inv_tree * point) != null:
						blocked = true
						break
				# Avoid resubmitting shadow state for every nearby tree every frame.
				if blocked:
					if not hidden:
						tree_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
					continue
				if current_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
					tree_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			_fading.erase(n)
			continue
		var want: = _fade_target(n, f)

		if is_instance_valid(clearing_owner) and not _in_battle() and is_instance_valid(target):
			want = maxf(want, _fade_target(n, target.global_position))
		if outline_ready and (n.has_meta("tree_card") or n.is_in_group("fade_building")):
			if want > 0.0 and not covered:
				for geom in n.get_meta("geoms", []):
					if is_instance_valid(geom):
						var inv: Transform3D = geom.global_transform.affine_inverse()
						if geom.get_aabb().intersects_segment(inv * eye, inv * (at + Vector3.UP)) != null:
							covered = true
							break
			want = 0.0
		var cur: float = n.get_meta("fade", 0.0)
		var nv: = cur
		if is_equal_approx(cur, want):
			if want == 0.0:
				_fading.erase(n)
				if cur > 0.0:
					_set_fade(n, 0.0, eye, at)
				continue
		else:
			nv = move_toward(cur, want, delta * 4.0)
			n.set_meta("fade", nv)
		_set_fade(n, nv, eye, at)
	if is_instance_valid(target) and target.has_method("set_cover_outline"):
		target.set_cover_outline(covered)


func _set_fade(n: Node3D, nv: float, eye: Vector3, at: Vector3) -> void :
	var partial: = nv > 0.0 and not _in_battle() and n.is_in_group("fade_building")
	for g in n.get_meta("geoms", []):
		if not is_instance_valid(g):
			continue
		var gi: = g as GeometryInstance3D
		var a: = nv
		if partial:
			var inv: = gi.global_transform.affine_inverse()
			if gi.get_aabb().intersects_segment(inv * eye, inv * at) == null:
				a = 0.0
		if not n.has_meta("tree_card"):
			_keep_shadow(gi, a)
		if n.is_in_group("fade_building"):
			_blend_while_faded(gi, a > 0.0)
		if n.has_meta("tree_card"):
			preload("res://scripts/world/tree_cards.gd").set_fade(gi as MeshInstance3D, a)
		elif OS.has_feature("web") and n.get_meta("fade_foreground", false) and gi.material_override is BaseMaterial3D:
			_fade_web_prop(gi, a)
		else:
			gi.transparency = a


# The Compatibility renderer ignores per-instance opacity. Give only the
# foreground mesh its own alpha material. The opaque original is shared by
# the other cape props and the shadow twin, so never edit it in place.
func _fade_web_prop(gi: GeometryInstance3D, amount: float) -> void:
	if amount <= 0.:
		if gi.has_meta("cape_opaque"):
			gi.material_override = gi.get_meta("cape_opaque")
			gi.remove_meta("cape_opaque")
		return
	if not gi.has_meta("cape_opaque"):
		var original := gi.material_override as BaseMaterial3D
		var faded := original.duplicate() as BaseMaterial3D
		faded.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gi.set_meta("cape_opaque", original)
		gi.material_override = faded
	var current := gi.material_override as BaseMaterial3D
	# The tiled gate is double-sided. Several stacked faces lie between
	# camera and player when the orbit passes through the arch itself.
	current.albedo_color.a = (1. - amount) * lerpf(1., .42, smoothstep(.5, .95, amount))





func _keep_shadow(gi: GeometryInstance3D, a: float) -> void :
	var mi: = gi as MeshInstance3D
	var twin: = gi.get_meta("shadow_twin") as MeshInstance3D if gi.has_meta("shadow_twin") else null
	if mi == null or mi.mesh == null:
		if a > 0.0:
			if not gi.has_meta("fade_shadow"):
				gi.set_meta("fade_shadow", gi.cast_shadow)
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif gi.has_meta("fade_shadow"):
			gi.cast_shadow = gi.get_meta("fade_shadow")
			gi.remove_meta("fade_shadow")
		return
	if twin == null:
		if a <= 0.0 or gi.has_meta("fade_mats"):
			return
		twin = MeshInstance3D.new()
		twin.name = "ShadowTwin"
		twin.mesh = mi.mesh
		for i in mi.mesh.get_surface_count():
			twin.set_surface_override_material(i, mi.get_active_material(i))
		twin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		twin.set_meta("orig_cast", gi.cast_shadow)
		mi.add_child(twin)
		mi.set_meta("shadow_twin", twin)
	var casts: bool = int(twin.get_meta("orig_cast", 1)) != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if a > 0.0:
		if not gi.has_meta("fade_shadow"):
			gi.set_meta("fade_shadow", gi.cast_shadow)
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		twin.visible = casts and a < 0.999
	else:
		if gi.has_meta("fade_shadow"):
			gi.cast_shadow = gi.get_meta("fade_shadow")
			gi.remove_meta("fade_shadow")
		twin.visible = false






static var _blend_twins: = {}


func _blend_while_faded(gi: GeometryInstance3D, fading: bool) -> void :
	var mi: = gi as MeshInstance3D
	if mi == null or mi.mesh == null:
		return
	if fading:
		if gi.has_meta("fade_mats"):
			return
		var saved: = []
		for i in mi.mesh.get_surface_count():
			saved.append(mi.get_surface_override_material(i))
			var m: = mi.get_active_material(i) as BaseMaterial3D
			if m != null and m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
				var tw: BaseMaterial3D = _blend_twins.get(m)
				if tw == null:
					tw = m.duplicate()
					tw.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
					_blend_twins[m] = tw
				mi.set_surface_override_material(i, tw)
		gi.set_meta("fade_mats", saved)
	elif gi.has_meta("fade_mats"):
		var saved_mats: Array = gi.get_meta("fade_mats")
		for i in saved_mats.size():
			mi.set_surface_override_material(i, saved_mats[i])
		gi.remove_meta("fade_mats")


func _is_dialogue_active() -> bool:
	if Game.talking:
		return true
	var h := Dialogue.hud()
	return h != null and h.has_method("is_dialog_open") and bool(h.is_dialog_open())


func _dialogue_partner() -> Node3D:
	if not is_instance_valid(target):
		return null
	if target.has_method("focus_target"):
		var raw: Variant = target.call("focus_target")
		var ft := raw as Node3D if is_instance_valid(raw) else null
		if is_instance_valid(ft) and ft != target and ft.global_position.distance_to(target.global_position) < 5.5:
			return ft
	var best: Node3D = null
	var best_d := 4.5
	var tp := target.global_position
	for n in get_tree().get_nodes_in_group("npc"):
		var n3 := n as Node3D
		if n3 == null or n3 == target or not is_instance_valid(n3):
			continue
		var dist := n3.global_position.distance_to(tp)
		if dist < best_d:
			best_d = dist
			best = n3
	return best


func _apply(delta: = 1.0 / 60.0) -> void :
	# Keep both faces in view when dialogue hands off to a counter menu.
	var at_till := false
	if Game.menu_open and get_tree().has_group("coast_services"):
		var hud := Game.get_hud()
		at_till = is_instance_valid(hud) and is_instance_valid(hud._shop) and hud._shop.visible
	var dialog_active := not _in_battle() and not Battle.in_battle and not _flat_camera() \
		and not _holding_clearing() and is_instance_valid(target) and target.is_in_group("player") \
		and not Game.biking and not Transitions.busy() \
		and (at_till or (not Game.menu_open and _is_dialogue_active()))
	_dialog_shot = lerpf(_dialog_shot, 1.0 if dialog_active else 0.0, 1.0 - exp(-5.0 * delta))
	if not dialog_active and _dialog_shot < 0.005:
		_dialog_shot = 0.0
	var follow_player := not _in_battle() and not _flat_camera() and is_instance_valid(target) \
		and target.is_in_group("player") and not Game.biking and (not Game.is_busy(Transitions.preview_field) or dialog_active or get_tree().has_group("raised_watch"))
	var zone := Game.event_zone(target) if follow_player else ""
	var mounted: bool = follow_player and target.riding_slot() >= 0
	var flying: bool = mounted and target.is_flying()
	var swimming: bool = mounted and not flying and target.water_contact()
	_swim_shot = lerpf(_swim_shot, 1.0 if swimming else 0.0, 1.0 - exp(-3.0 * delta))
	_flight_shot = lerpf(_flight_shot, 1.0 if flying else 0.0, 1.0 - exp(-3.0 * delta))
	# Enable sweeping open-world third-person vista across Kanto outdoor pilot & routes.
	var route_shot := follow_player and (zone in preload("res://scripts/coast/districts.gd").CAMERA or (zone == "route_19" and mounted))
	# Preserve scripted framing and battle cameras. Independent of the exterior
	# world zone returned by the event dispatcher while crossing an interior.
	var at_home := get_tree().has_group("coast_room")
	var gallery := at_home and get_tree().has_group("coast_gallery")
	if at_home:
		route_shot = is_instance_valid(target) and target.is_in_group("player") and not _flat_camera() and not _in_battle() and not Battle.in_battle and not _fixed
	# Ease from the two-shot into the close camera instead of completing
	# most of the dolly on the first two frames of player control.
	if Transitions.preview_field and route_shot and not at_home:
		# The elevated transition camera misses the horizon and its shaders.
		# Select the same view the first playable frame will use.
		_trail_shot = 1.0
	elif _return_age < 1.0 and gallery and route_shot:
		_trail_shot = smoothstep(.0, .773, _return_age)
	else:
		_trail_shot = lerpf(_trail_shot, 1.0 if route_shot else 0.0, 1.0 - exp(-(10.5 if at_home else 4.5) * delta))
	_mounted_shot = lerpf(_mounted_shot, 1.0 if route_shot and mounted else 0.0, 1.0 - exp(-4.5 * delta))
	var rider_view := mounted and route_shot and not at_home and is_instance_valid(target.mount) and bool(target.mount.has_rider_seat())
	_saddle_shot = lerpf(_saddle_shot, float(rider_view), 1.0 - exp(-6.8 * delta))
	if _saddle_shot < .0009: _saddle_shot = 0.
	# Panoramic yaw orbit via [ / ] or right-mouse drag (avoids conflicting with E Pokemon hotkey).
	if route_shot and not _in_battle() and not dialog_active and not Transitions.preview_field:
		var yaw_input := 0.0
		if Input.is_key_pressed(KEY_BRACKETLEFT):
			yaw_input -= 1.0
		if Input.is_key_pressed(KEY_BRACKETRIGHT):
			yaw_input += 1.0
		if Input.is_key_pressed(KEY_BACKSLASH):
			center_orbit()
		elif yaw_input != 0.0:
			_duo_manual = _duo_model
			_user_yaw = wrapf(_user_yaw + yaw_input * 93.0 * delta, -180.0, 180.0)
	elif _trail_shot < 0.01 and not Game.menu_open:
		_user_yaw = 0.0
	if at_home:
		_user_yaw = clampf(_user_yaw,-65.,65.)
		_user_pitch = clampf(_user_pitch,-16.,23.)
		_user_zoom = clampf(_user_zoom,-1.19,1.39)
	_boom_zoom = lerpf(_boom_zoom, _user_zoom, 1.0 - exp(-9.0 * delta))
	var gym := Battle.in_battle and _fixed and is_instance_valid(target) and "gym" in Game.event_zone(target)
	_gym_shot = lerpf(_gym_shot, 1.0 if gym else 0.0, 1.0 - exp(-4.0 * delta))
	var elevation := lerpf(pitch_deg + _pitch_off + _league_pitch, 26.0, _gym_shot)
	# Average eye height is 1.8 m. Raise the boom progressively when pulling back.
	var trail_pitch := 7.5 + _user_pitch + maxf(_boom_zoom, 0.0) * 2.4
	# Look along the incline, not into it. Sampling a few metres either side
	# suppresses little steps in the triangulation and eases over the crest.
	var bias:=0.
	var shelter:=0.
	var approach:=0.
	var cape:Node
	if zone=="windward_cape" and not at_home and not mounted:
		cape=get_tree().get_first_node_in_group("coast_cape")
		if cape:
			var distance_to_center:=Vector2(global_position.x,global_position.z).distance_to(cape.PAVILION)
			shelter=1.-smoothstep(3.75,6.25,distance_to_center)
			approach=1.-smoothstep(6.25,9.,distance_to_center)
			var axis:=Vector3.FORWARD.rotated(Vector3.UP,deg_to_rad(field_heading()))*3.28
			var front:=global_position+axis
			var back:=global_position-axis
			var dz:float=cape.surface(back.x,back.z)-cape.surface(front.x,front.z)
			bias=clampf(rad_to_deg(atan2(dz,6.56))*.515,-8.4,12.8)
	_grade_pitch=lerpf(_grade_pitch,bias,1.-exp(-delta*5.82))
	trail_pitch+=_grade_pitch
	if at_home:
		trail_pitch += (2.6 - smoothstep(-1.0, 5.0, global_position.z) * 7.5) if gallery else 5.0
	trail_pitch = lerpf(trail_pitch, 18.5, _mounted_shot)
	var base_p_deg := lerpf(lerpf(elevation, trail_pitch, _trail_shot), 21.0, _flight_shot)
	# A higher angle separates adjacent seats and patrons along the narrow aisles.
	var arcade := zone == "celadon_game_corner"
	_arcade_shot = lerpf(_arcade_shot, 1.0 if arcade else 0.0, 1.0 - exp(-6.0 * delta))
	base_p_deg = lerpf(base_p_deg, 56.0, _arcade_shot)
	# Keep the seat and the speaker in frame for mounted conversations.
	_rider_dialog = lerpf(_rider_dialog, 1.0 if mounted else 0.0, 1.0 - exp(-6.0 * delta))
	var dialog_p_deg := lerpf(lerpf(7.8, 28.0, _arcade_shot), 20.0, _rider_dialog)
	var p := deg_to_rad(lerpf(base_p_deg, dialog_p_deg, _dialog_shot))
	var dialog_yaw := lerpf(-34.0, -62.0, _rider_dialog) * _dialog_shot
	var orbit_yaw := _user_yaw * _trail_shot
	if at_home and _dialog_shot>.001:
		# Frame a counter conversation from the centre aisle. Going over
		# the left shoulder at the west till would look through a window.
		var indoor:=get_tree().get_first_node_in_group("coast_room") as Node3D
		if indoor and indoor.has_node("Room"):
			var extent:Vector2=indoor.get_node("Room").size
			var local_x:=indoor.to_local(global_position).x
			var edge:=clampf((extent.x*.5+local_x)/maxf(1.,extent.x*.5),.0,1.)
			dialog_yaw*=lerpf(-.883,1.,smoothstep(.358,.838,edge))
			orbit_yaw*=1.-smoothstep(.0,.798,_dialog_shot)
	rotation.y = deg_to_rad(_yaw_off + orbit_yaw + dialog_yaw + 31.0 * _arcade_shot * (1.0 - _dialog_shot))
	var trail_dist := lerpf(3.97 + _boom_zoom + _move_pullback * 0.6, minf(_dist, 10.6) + _move_pullback, _mounted_shot)
	if at_home:
		trail_dist += lerpf(.365,-.772,smoothstep(1.26,3.24,global_position.y)) if gallery else .179
	# A restrained two-shot for a field pat. A head-on pair needs a little
	# separation. User orbit and zoom settings remain untouched.
	var contact := get_tree().get_first_node_in_group("coast_pat")
	var attending := follow_player and _trail_shot>.74 and not mounted and not Game.is_busy() and is_instance_valid(contact) and is_instance_valid(contact.buddy)
	if attending:
		var relative:Vector3=contact.buddy.global_position-target.global_position
		relative.y=.0
		if _pat_blend<.01:
			var bearing:=relative.normalized().rotated(Vector3.UP,-rotation.y)
			_pat_angle=(-1. if bearing.x*bearing.z>.0 else 1.)*smoothstep(.56,.98,absf(bearing.z))*.497
		_pat_offset=relative.limit_length(1.24)*.427
		_pat_large=smoothstep(1.08,2.03,float(contact.partner.display_height)) if is_instance_valid(contact.partner) else .0
	_pat_blend=move_toward(_pat_blend,1. if attending else 0.,delta*(2.32 if attending else 1.79))
	var inset:=smoothstep(.0,1.,_pat_blend)*_trail_shot*(1.-_dialog_shot)
	rotation.y+=_pat_angle*inset
	p=lerpf(p,lerpf(p,deg_to_rad(6.72),.53),inset)
	var d := lerpf(_dist, trail_dist, _trail_shot) * (1.0 - _punch_cur - _hold_zoom)
	d = lerpf(d,minf(d,2.86+.82*_pat_large),inset)
	d = lerpf(d, 13.5, _flight_shot)
	d = lerpf(d, _dist * lerpf(0.42, 0.81, _rider_dialog), _dialog_shot)
	var side := maxf(2.0 * _mounted_shot, 3.4 * _flight_shot) + 1.6 * _gym_shot
	side += 3.0 * _swim_shot * (1.0 - _dialog_shot)
	var dialog_shift := -0.16 * _dialog_shot
	var y_lift := lerpf(1.17 * _trail_shot + maxf(0.45 * _mounted_shot, 1.35 * _flight_shot), lerpf(1.05, 1.42, _rider_dialog), _dialog_shot)
	y_lift=lerpf(y_lift,.883+.18*_pat_large,inset)
	y_lift += 0.55 * _swim_shot * (1.0 - _dialog_shot)
	# A fixed aerial boom obscures close passes, ignores scroll and can
	# clip through trees. Keep the same controls as on foot.
	var seated := _saddle_shot * (1.-_dialog_shot)
	if seated > 0.:
		var reach := 5.81 + _flight_shot*.924 + _swim_shot*.506
		reach += _move_pullback*.455 + _boom_zoom*(1.415 if _boom_zoom < 0. else 1.214)
		var high := 1.136 + .128*_flight_shot - .103*_swim_shot
		var angle := 11.6 + 3.1*_flight_shot + _user_pitch + maxf(0.,_boom_zoom)*1.936
		# Respect the waterline even when tilting up at full extension.
		var low := -asin(clampf((high-.388+_flight_shot*2.31)/reach,0.,.55))
		p = lerpf(p,clampf(deg_to_rad(angle),low,1.134),seated)
		d = lerpf(d,reach,seated)
		side *= 1.-seated
		y_lift = lerpf(y_lift,high,seated)
	# Ease into a two-shot only when the player is standing with a
	# focused partner. Never steer the player's heading or zoom controls.
	var resting:bool = follow_player and _trail_shot>.7 and not mounted and not _fixed and not Game.is_busy() and target.velocity.length_squared()<.14
	var buddy:Node3D=target.focus_target() if resting and target.has_method("focus_target") else null
	var paired:bool = is_instance_valid(buddy) and buddy.is_in_group("companion") and buddy.is_visible_in_tree() and not buddy.recalling and not buddy.piloted
	if not follow_player:
		_duo_near=.0
		_duo_manual=0
	if not paired and _duo_near<.1:_duo_manual=0
	var gain := 1.-exp(-5.45*delta)
	_duo_near=lerpf(_duo_near,1. if paired else .0,gain)
	if paired:
		var direction:=buddy.global_position-target.global_position
		direction.y=0.
		_duo_focus=_duo_focus.lerp(direction.limit_length(1.95)*.392,gain)
		var image:Node3D=buddy._model_visual
		_duo_model=image.get_instance_id() if is_instance_valid(image) else 0
		var visual_height:float=maxf(_body_height(buddy)-.27,image.display_height if image else 0.)
		_duo_height=lerpf(_duo_height,clampf(visual_height,.35,3.35),gain)
		var bearing:=direction.normalized().rotated(Vector3.UP,-rotation.y)
		# Choose a shoulder and keep it across the camera's near axis.
		if absf(_duo_side)<.5 or _duo_near<.15 or absf(bearing.x)>.65:
			_duo_side=-1. if bearing.x>0. else 1.
		var large:=smoothstep(1.1,1.66,_duo_height)
		var divide:=smoothstep(.16,.99,absf(bearing.z))
		var turn:=_duo_side*(asin(clampf(bearing.z,-.97,.97))+.26)
		var near_turn:=divide*_duo_side*.29*signf(bearing.z)
		var desired:=lerpf(near_turn,clampf(turn,-1.4,1.4),large)
		# Respect manual orbit until the player leaves or recentres.
		_duo_angle=lerpf(_duo_angle,.0 if _duo_model==_duo_manual else desired,gain)
	elif _duo_near<.1:
		_duo_model=0
		_duo_angle=.0
		_duo_side=.0
	var close_up := smoothstep(.2,1.24,-_boom_zoom)
	var duo := _duo_near*_trail_shot*(1.-inset)*(1.-_dialog_shot)*(1.-_mounted_shot)
	rotation.y+=_duo_angle*duo
	var duo_shift := _duo_focus.rotated(Vector3.UP,-rotation.y)*duo
	var low_focus:=.862+.21*smoothstep(.86,1.91,_duo_height)+.42*maxf(.0,_duo_height-1.92)
	y_lift-=.118*close_up*_trail_shot*(1.-_dialog_shot)*(1.-_mounted_shot)*(1.-inset)
	y_lift=lerpf(y_lift,low_focus,duo*(.52+.48*close_up))
	d+=duo*close_up*.16
	var size_fit:=maxf(d,3.43+1.14*maxf(.0,_duo_height-1.04))
	d=lerpf(d,size_fit,duo*smoothstep(.97,1.64,_duo_height))
	p=lerpf(p,maxf(p,deg_to_rad(8.3)),duo*.64*smoothstep(1.24,2.1,_duo_height))
	var guarding:=route_shot and _trail_shot>.64 and not at_home and (not mounted or seated>.87) and not _fixed and not Battle.in_battle and (target is CollisionObject3D) and zone in preload("res://scripts/coast/districts.gd").GUARDED
	if guarding:
		var guarded:=_guard.aim(self,target,p,d,y_lift,delta)
		p=guarded.x
		d=guarded.y
	else:_guard.reset()
	# Ease the walking camera under the pavilion beams. Keep the requested
	# orbit and zoom, and restore the requested pitch as the player leaves.
	if approach>0. and not _fixed and not Battle.in_battle:
		var walking:=_trail_shot*(1.-_flight_shot)
		var ceiling:=asin(clampf((2.21-y_lift)/maxf(d,.01),-1.,1.))
		p=lerpf(p,minf(p,ceiling),shelter*walking)
		# The north exit backs onto a steep bank. Sample at the actual
		# lens distance, including zoom, instead of the trail's average grade.
		var lens:=global_position+global_basis.z*(cos(p)*d)+global_basis*duo_shift
		var rise:float=cape.surface(lens.x,lens.z)+.78-global_position.y-y_lift
		var clear_pitch:=asin(clampf(rise/maxf(d,.01),-1.,.86))
		p=lerpf(p,maxf(p,clear_pitch),approach*walking)
	# Looking up at tall buildings should not put the lens in the grass.
	# Widen the vertical field at the bottom of the arc so the player stays
	# visible. Keep cutscenes, interiors and mounted framing independent.
	var look_up := (1.-smoothstep(-.267,-.102,p))*_trail_shot*(1.-_mounted_shot)*(1.-_flight_shot)*(1.-_dialog_shot) if not at_home else 0.
	var eye_height := sin(p) * d + y_lift
	if look_up > 0.:
		eye_height = maxf(eye_height,.619*look_up)
	camera.position = Vector3(side + dialog_shift, eye_height, cos(p)*d)+_pat_offset.rotated(Vector3.UP,-rotation.y)*inset+duo_shift
	camera.rotation = Vector3(-p + deg_to_rad(6.0) * _arcade_shot * (1.0 - _dialog_shot), atan2(side, maxf(camera.position.z, 0.01)), 0.0)
	var base_fov_target := lerpf(_base_fov, maxf(_base_fov, 48.5 + _move_pullback * 2.0), maxf(maxf(_trail_shot, _flight_shot), _gym_shot * 0.52))
	if guarding:base_fov_target+=18.7*(1.-smoothstep(1.195,2.8,d))
	if at_home:
		base_fov_target += 4.5 * _trail_shot
	camera.fov = lerpf(base_fov_target + 9.7 * look_up, 37.0, _dialog_shot)

	if _fixed and Battle.in_battle and Battle._intro:_encounter.frame_arrival(camera)
	RenderingServer.global_shader_parameter_set("main_cam_pos", camera.global_position)
	var attr: = camera.attributes as CameraAttributesPractical
	if attr:
		# Keep distant horizon, roofs, and mountains crisp in open-world vista mode,
		# and enable Switch-style background bokeh DoF during overworld dialogue two-shots.
		var base_far_dof := lerpf(_dist + dof_band, maxf(_dist + 52.0, 64.0), _trail_shot)
		var base_dof_amount := lerpf(0.22, 0.08, _trail_shot)
		attr.dof_blur_near_distance = maxf(d - dof_band, 0.5)
		if _dialog_shot > 0.01:
			if not _dialog_dof_active:
				_saved_dof_far_enabled = attr.dof_blur_far_enabled
				_saved_dof_far_transition = attr.dof_blur_far_transition
				_dialog_dof_active = true
			attr.dof_blur_far_enabled = true
			attr.dof_blur_far_distance = lerpf(base_far_dof, d + 4.5, _dialog_shot)
			attr.dof_blur_far_transition = lerpf(_saved_dof_far_transition, 10.0, _dialog_shot)
			var start_amt := base_dof_amount if _saved_dof_far_enabled else 0.0
			attr.dof_blur_amount = lerpf(start_amt, 0.085, _dialog_shot)
		else:
			if _dialog_dof_active:
				attr.dof_blur_far_enabled = _saved_dof_far_enabled
				attr.dof_blur_far_transition = _saved_dof_far_transition
				_dialog_dof_active = false
			attr.dof_blur_far_distance = base_far_dof
			attr.dof_blur_amount = base_dof_amount







func _cast_k() -> float:
	var b: = get_node_or_null("/root/Battle")
	return float(b.cast_scale) if b != null and b.in_battle else 1.0




func _bounded(p: Vector3) -> Vector3:
	for b in get_tree().get_nodes_in_group("cam_bounds"):
		if b.covers(p):
			return b.clamp_point(p)
	return p




func _holding_clearing() -> bool:
	return is_instance_valid(clearing_owner) and not _in_battle()




func hold_zoom(zoom: float) -> void :
	_hold_zoom = zoom
