extends MultiMeshInstance3D
## A bounded set of surface marks in world space, separate from ride physics.

const MARKS := 16
const LIFE := 1.12
const SPACING := 0.72
const SHADER := preload("res://shaders/remaster_wake.gdshader")

var _samples: Array[Dictionary] = []
var _last := Vector3.INF


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	var plane := PlaneMesh.new()
	plane.size = Vector2(1.0, 1.0)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = plane
	multimesh.instance_count = MARKS + 1
	multimesh.visible_instance_count = 0
	multimesh.custom_aabb = AABB(Vector3(-2048, -128, -2048), Vector3(4096, 512, 4096))
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func sample(at: Vector3, direction: Vector3, active: bool, width: float, delta: float, afloat := false) -> void:
	for i in range(_samples.size() - 1, -1, -1):
		_samples[i].time += delta
		if _samples[i].time >= LIFE:
			_samples.remove_at(i)
	if not active:
		_last = Vector3.INF
	elif at.distance_squared_to(_last) >= SPACING * SPACING:
		var point := at - direction * width * 0.24
		for rect: Rect2 in Game.water_rects():
			if rect.has_point(Vector2(point.x, point.z)):
				point.y = Game.water_level_of(rect) + 0.028
				if _samples.size() >= MARKS:
					_samples.pop_front()
				_samples.append({"at": point, "yaw": atan2(direction.x, direction.z), "width": width, "time": 0.0})
				_last = at
				break
	for i in _samples.size():
		var mark := _samples[i]
		var age := float(mark.time) / LIFE
		var spread := float(mark.width) * lerpf(0.74, 1.54, age)
		var transform := Transform3D(Basis(Vector3.UP, float(mark.yaw)), mark.at)
		transform = transform.scaled_local(Vector3(spread, 1.0, 1.72 + age * 0.4))
		multimesh.set_instance_transform(i, transform)
		multimesh.set_instance_custom_data(i, Color(age, 0.0, 0.0, 1.0))
	var count := _samples.size()
	if afloat:
		for rect: Rect2 in Game.water_rects():
			if rect.has_point(Vector2(at.x, at.z)):
				var center := Vector3(at.x, Game.water_level_of(rect) + 0.032, at.z)
				var ring := Transform3D(Basis.IDENTITY, center).scaled_local(Vector3(width, 1.0, width))
				multimesh.set_instance_transform(count, ring)
				multimesh.set_instance_custom_data(count, Color(0, 1, 0, 1))
				count += 1
				break
	multimesh.visible_instance_count = count
