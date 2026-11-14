extends MeshInstance3D









const WaterShore: = preload("res://scripts/world/water_shore.gd")
const Water: = preload("res://scripts/world/water.gd")
const PathMask: = preload("res://scripts/world/terrain/path_mask.gd")
const PLANE_SIZE: = 1200.0
const HOLE_MAX: = 384
const GROUND_LAYER: = 1 | 4
const LAND_THICKNESS: = 1.0
const SAFETY_Y: = -3.0

var _land: Node3D
var _floor: Node3D
var _hole_count: = 0


func _ready() -> void :
	_floor = get_parent().get_node_or_null("Floor")
	set_holes(_scan_maps())



func _scan_maps() -> Array:
	var out: Array = []
	var dir: = DirAccess.open("res://data/maps")
	if dir == null:
		return out
	for f in dir.get_files():
		if not f.ends_with(".json"):
			continue
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/%s" % f))
		if not d is Dictionary:
			continue
		for body in Water.bodies((d as Dictionary).get("water", []), f.get_basename()):
			var plateau: = false
			for rect: Rect2 in body.rects:
				if not is_zero_approx(PathMask.height_at(d, rect.get_center().x, rect.get_center().y)):
					plateau = true
					break
			if plateau:
				continue
			for h: Rect2 in Water.body_holes(body):
				out.append(h)
	return out



func set_holes(rects: Array) -> void :
	_hole_count = mini(rects.size(), HOLE_MAX)
	var holes: = PackedVector4Array()
	holes.resize(HOLE_MAX)


	var side: float = PLANE_SIZE
	if mesh is PlaneMesh:
		side = (mesh as PlaneMesh).size.x
	var parts: Array = [Rect2( - side * 0.5, - side * 0.5, side, side)]
	for i in _hole_count:
		var r: Rect2 = rects[i]
		holes[i] = Vector4(r.position.x, r.position.y, r.end.x, r.end.y)
		parts = WaterShore.minus(parts, r)
	var mat: = _ground_mat()
	if mat != null:
		mat.set_shader_parameter("holes", holes)
		mat.set_shader_parameter("hole_count", _hole_count)
	_rebuild_land(parts)
	if _floor != null:
		_floor.position.y = SAFETY_Y if _hole_count > 0 else 0.0



func _ground_mat() -> ShaderMaterial:
	if material_override is ShaderMaterial:
		return material_override
	if mesh != null and mesh.material is ShaderMaterial:
		return mesh.material
	return null



func _rebuild_land(parts: Array) -> void :
	if is_instance_valid(_land):
		_land.queue_free()
	_land = null
	if _hole_count == 0:
		return
	_land = Node3D.new()
	_land.name = "LandHoles"
	add_child(_land)
	for p: Rect2 in parts:
		if p.size.x <= 0.01 or p.size.y <= 0.01:
			continue
		var body: = StaticBody3D.new()
		body.collision_layer = GROUND_LAYER
		body.collision_mask = 0
		var cs: = CollisionShape3D.new()
		var bs: = BoxShape3D.new()
		bs.size = Vector3(p.size.x, LAND_THICKNESS, p.size.y)
		cs.shape = bs
		body.add_child(cs)
		body.position = Vector3(p.get_center().x, - LAND_THICKNESS * 0.5, p.get_center().y)
		_land.add_child(body)
