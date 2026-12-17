extends MeshInstance3D

const TEX: = preload("res://assets/vfx/windup/swim_wake.png")
const SHADER: = preload("res://shaders/swim_wake.gdshader")
const Water: = preload("res://scripts/world/water.gd")
var _time: = 0.0
var _mat: ShaderMaterial
var _span := 0.0
var _frame := -2

func _init() -> void :
	mesh = PlaneMesh.new()
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("source_tex", TEX)
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visibility_range_end = 34.0
	visible = false


func update_wake(body: Node3D, travel: Vector3, delta: float, surface: int, water_y: float) -> void :
	travel.y = 0.0
	var c = body.combat
	visible = surface != Water.Surface.GROUND and c.swimmer and c.water_contact() and c.water_entry_sink() < 0.6
	if not visible:
		_time = 0.0
		return
	# Idle swimmers have a contact patch, but no directional tail.
	var moving := travel.length_squared() > pow(maxf(delta, 0.0001) * 0.2, 2.0)
	_time = fmod(_time + delta, 0.6) if moving else 0.0
	var frame := mini(5, int(_time / 0.1)) if moving else -1
	if frame != _frame:
		_frame = frame
		_mat.set_shader_parameter("frame", frame)
	if _span == 0.0:
		_span = clampf(body.look_height() * 1.8, 1.18, 4.2)
		mesh.size = Vector2.ONE * _span
		_mat.set_shader_parameter("span", _span)
		_mat.set_shader_parameter("phase", fposmod(body.global_position.x + body.global_position.z * 2.3, TAU))
	var dir := travel.normalized() if moving else Vector3.ZERO
	global_position = Vector3(body.global_position.x, water_y + 0.023, body.global_position.z) - dir * _span * 0.15
	if moving:
		global_rotation = Vector3(0.0, atan2(-dir.x, -dir.z), 0.0)
