extends CPUParticles3D
## Short burst of world-space droplets at the original shoreline event.

var body: Node3D
var shore_kind := "entry"
var size_mult := 1.0
var anchor := Vector3.INF
var opacity := 1.0


func _ready() -> void:
	emitting = false
	var height := clampf(body.look_height() * size_mult, 0.35, 2.5)
	if not anchor.is_finite():
		anchor = body.global_position
		anchor.y = body._water_surface_y()
	global_position = anchor
	one_shot = true
	amount = 22 if shore_kind == "entry" else 14
	lifetime = 0.52
	explosiveness = 0.91
	local_coords = false
	direction = Vector3.UP
	spread = 59.0
	gravity = Vector3(0, -10, 0)
	initial_velocity_min = 1.3 * sqrt(height)
	initial_velocity_max = 3.6 * sqrt(height)
	scale_amount_min = 0.52
	scale_amount_max = 1.12
	var drop := SphereMesh.new()
	drop.radius = 0.047 * height
	drop.height = 0.14 * height
	drop.radial_segments = 7
	drop.rings = 4
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.88, 0.96, opacity)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.25
	material_override = mat
	mesh = drop
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	finished.connect(queue_free)
	emitting = true
