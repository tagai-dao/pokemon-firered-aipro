extends Node3D







@export var trainer_id: = ""
@export var trainer_node: = ""
@export var intact_glb: = "res://assets/models/gym_kit/koga_gate_b.glb"
@export var broken_glb: = "res://assets/models/gym_kit/koga_gate_b_broken.glb"
@export var model_scale: = 6.0
@export var block_size: = Vector3(2.2, 2.4, 0.5)
@export var trigger_offset: = Vector3(0, 1.0, 2.5)
@export var trigger_size: = Vector3(2.2, 2.0, 1.4)


@export var land_z: = 1.05
const LEAP_TIME: = 0.55
const LEAP_HEIGHT: = 1.1

@export var yaw: = 0.0
const BURST_PAUSE: = 0.35

var _model: Node3D
var _body: StaticBody3D
var _trigger: Area3D


func _ready() -> void :
	rotation_degrees.y = yaw
	_body = StaticBody3D.new()
	var sh: = CollisionShape3D.new()
	var box: = BoxShape3D.new()
	box.size = block_size
	sh.shape = box
	sh.position = Vector3(0, block_size.y / 2.0, 0)
	_body.add_child(sh)
	add_child(_body)
	_trigger = Area3D.new()
	_trigger.monitoring = true
	_trigger.collision_layer = 0
	_trigger.collision_mask = 1 | 2
	var ts: = CollisionShape3D.new()
	var tb: = BoxShape3D.new()
	tb.size = trigger_size
	ts.shape = tb
	ts.position = trigger_offset
	_trigger.add_child(ts)
	add_child(_trigger)
	_trigger.body_entered.connect(_on_enter)
	_show(_broken())
	if _broken():
		_place_out.call_deferred()



func _place_out() -> void :
	var t: = _trainer()
	if t:
		t.global_position = _land()
		t.set("_spot_home", t.global_position)


func _trainer() -> Node3D:
	return get_parent().find_child(trainer_node, true, false) as Node3D if trainer_node != "" else null


func _land() -> Vector3:
	var at: = to_global(Vector3(0, 0, land_z))
	var t: = _trainer()
	return Vector3(at.x, t.global_position.y if t else at.y, at.z)


func _flag() -> String:
	return "gym_gate_%s" % trainer_id


func _broken() -> bool:
	return bool(Game.flags.get(_flag(), false)) or bool(Game.flags.get("trainer_%s" % trainer_id, false))


func _show(broken: bool) -> void :
	if _model:
		_model.queue_free()
	_model = (load(broken_glb if broken else intact_glb) as PackedScene).instantiate()
	_model.scale = Vector3.ONE * model_scale
	add_child(_model)
	_body.process_mode = Node.PROCESS_MODE_DISABLED if broken else Node.PROCESS_MODE_INHERIT
	_body.collision_layer = 0 if broken else 1
	_trigger.set_deferred("monitoring", not broken)


func _on_enter(body: Node) -> void :
	if not body.is_in_group("player") or _broken() or Game.cutscene or Battle.in_battle:
		return
	var t: = _trainer()
	if t == null or not t.has_method("challenge"):
		return
	Game.flags[_flag()] = true
	Game.cutscene = true
	var p: = body as Node3D
	if "controls_enabled" in p:
		p.controls_enabled = false
		p.velocity = Vector3.ZERO
	t.set_physics_process(false)
	_show(true)
	_puff()
	await get_tree().create_timer(BURST_PAUSE).timeout
	if not is_instance_valid(t):
		Game.cutscene = false
		return

	var start: = t.global_position
	var end: = _land()
	var tw: = create_tween()
	tw.tween_method( func(k: float): t.global_position = start.lerp(end, k) + Vector3.UP * 4.0 * LEAP_HEIGHT * k * (1.0 - k), 
		0.0, 1.0, LEAP_TIME)
	await tw.finished
	if not is_instance_valid(t):
		Game.cutscene = false
		return
	t.global_position = end
	t.set_physics_process(true)
	t.set("_spot_home", end)
	Game.cutscene = false
	t.challenge(false)



func _puff() -> void :
	var puff: = Vfx.emitter(Color(0.93, 0.84, 0.52), 28, 0.9, 1.4, 0.09, 70.0, Vector3(0, 0.4, 1), Vector3(0, -3.0, 0), 1.0)
	puff.position = Vector3(0, 1.1, 0)
	puff.one_shot = true
	puff.emitting = true
	add_child(puff)
	get_tree().create_timer(2.0).timeout.connect(puff.queue_free)
