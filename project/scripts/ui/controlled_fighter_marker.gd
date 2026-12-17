extends Control


const CYAN: = Color(0.15, 0.95, 1.0)
const OUTLINE: = Color(0.025, 0.06, 0.1, 0.95)
var target: Node3D
var _feet: = Vector2.ZERO
var _head: = Vector2.ZERO
var _show_ring := true
var _arc_size := Vector2.ZERO

func _ready() -> void :
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 30

func _process(_delta: float) -> void :
	target = Battle.partner if is_instance_valid(Battle.partner) else null
	var camera: = get_viewport().get_camera_3d()
	visible = Battle.in_battle and not Battle._battle_paused and not Battle._intro and not Battle._ending\
	and target != null and target.alive() and camera != null\
	and not camera.is_position_behind(target.global_position)
	if visible:
		_feet = camera.unproject_position(target.global_position) - global_position
		var crown: Vector3 = target.model_nameplate_anchor() if target.has_method("model_nameplate_anchor") else target.head_pos(0.12)
		_head = camera.unproject_position(crown) - global_position
		# Ground projection changes with camera pitch and the rendered fighter's size.
		var height := absf(_feet.y - _head.y)
		var reach: Vector3 = camera.global_basis.x * target.body_radius() if target.has_method("body_radius") else Vector3.ZERO
		var projected := _feet.distance_to(camera.unproject_position(target.global_position + reach) - global_position)
		var radius := clampf(maxf(projected * 1.35, height * 0.69), 36.0, 152.0)
		var pitch := clampf(absf(camera.global_basis.z.y), 0.32, 0.82)
		_arc_size = Vector2(radius, maxf(radius * pitch, height * 0.38))
		_show_ring = true
		for foe in Battle.foes():
			if not foe.has_method("model_nameplate_anchor") or camera.is_position_behind(foe.global_position):
				continue
			var front := camera.unproject_position(foe.global_position) - global_position
			var top := camera.unproject_position(foe.model_nameplate_anchor()) - global_position
			# A screen-space ring drawn over the nearer opponent implies the wrong owner.
			if front.y > _feet.y and top.y < _feet.y + _arc_size.y and absf(front.x - _feet.x) < (front.y - top.y) * 0.28 + _arc_size.x * 0.85:
				_show_ring = false
				break
	queue_redraw()

func _draw() -> void :
	if not visible:
		return

	if _show_ring:
		var arc := PackedVector2Array()
		for i in 33:
			var angle := lerpf(0.15, PI - 0.15, float(i) / 32.0)
			arc.append(_feet + Vector2(0, 6) + Vector2(cos(angle), sin(angle)) * _arc_size)
		draw_polyline(arc, OUTLINE, 5.0, true)
		draw_polyline(arc, CYAN, 2.5, true)
	var card: Control = get_parent()._player_card
	if is_instance_valid(card) and card.is_visible_in_tree() and card.leader_tip.is_finite():
		return
	var tip := _head + global_position - Vector2(0, 12)
	for plate in [card, get_parent()._foe_card, get_parent()._ally_card]:
		if is_instance_valid(plate) and plate.is_visible_in_tree() and plate.get_global_rect().grow_individual(12, 10, 12, 26).has_point(tip):
			return
	var arrow: = PackedVector2Array([_head + Vector2(-10, -18), _head + Vector2(10, -18), _head + Vector2(0, -5)])
	draw_colored_polygon(arrow, CYAN)
	draw_polyline(PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[0]]), OUTLINE, 3, true)
