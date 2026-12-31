extends Node3D
## Trees keep individual roots for gameplay and camera occlusion. Outside that
## range one shared draw per species and tier replaces hundreds of submissions.
const CANOPY := preload("res://shaders/coast_canopy.gdshader")
const BARK := "res://assets/coast/bark.png"
const CLUSTER := "res://assets/coast/leaf.png"
const SPECIES := ["elm", "fir"]
static var _library := {}
static var _materials := {}

static func mesh_for(pine: bool, lod: int) -> ArrayMesh:
	var key: String = "%s_%d" % [SPECIES[int(pine)], lod]
	if _library.has(key):
		return _library[key]
	var path := "res://assets/coast/%s.glb" % key
	if not ResourceLoader.exists(path):
		return null
	var inst := (load(path) as PackedScene).instantiate()
	var visual := inst as MeshInstance3D
	if not visual:
		visual = inst.find_child("*", true, false) as MeshInstance3D
	var result: ArrayMesh = visual.mesh if visual else null
	inst.free()
	if not result:
		return null
	var use_sprays := not pine
	if not _materials.has(use_sprays):
		var paint := ShaderMaterial.new()
		paint.shader = CANOPY
		paint.set_shader_parameter("bark", load(BARK))
		paint.set_shader_parameter("cluster", load(CLUSTER))
		paint.set_shader_parameter("cutouts", use_sprays)
		_materials[use_sprays] = paint
	result.surface_set_material(0, _materials[use_sprays])
	_library[key] = result
	return result

var _originals: Array[MeshInstance3D] = []
var _origins := PackedVector3Array()
var _transforms: Array[Transform3D] = []
var _conifer := PackedByteArray()
var _current := PackedByteArray()
var _groups: Array[MultiMesh] = []
var _last_eye := Vector3.INF
var _delay := 0.0

func populate(trees: Node3D) -> void:
	if Engine.is_editor_hint():
		return
	var sizes := [0,0]
	for tree in trees.get_children():
		if not tree.has_meta("solid_tree"):
			continue
		var source := tree.get_meta("solid_tree") as MeshInstance3D
		var family := int(source.mesh == mesh_for(true, 0))
		if source.mesh != mesh_for(bool(family), 0):
			continue
		sizes[family] += 1
		_originals.append(source)
		var local := (tree as Node3D).transform * source.transform
		_origins.append(local.origin)
		_transforms.append(local)
		_conifer.append(family)
		_current.append(0)
	if _originals.is_empty():
		queue_free()
		return
	name = "Windbreak"
	trees.add_child(self)
	for i in 4:
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh_for(i % 2 == 1, 1 if i < 2 else 2)
		if not batch.mesh:
			queue_free()
			return
		batch.instance_count = sizes[i % 2]
		batch.visible_instance_count = 0
		var visual := MultiMeshInstance3D.new()
		visual.multimesh = batch
		visual.name = ("Far" if i >= 2 else "Middle") + SPECIES[i % 2]
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(visual)
		_groups.append(batch)
	_process(0.0)

func _process(delta: float) -> void:
	_delay -= delta
	if _delay > 0.0 or not is_visible_in_tree():
		return
	_delay = .13
	var cam := get_viewport().get_camera_3d()
	if not cam:
		return
	var eye := to_local(cam.global_position)
	if eye.distance_squared_to(_last_eye) < .81:
		return
	_last_eye = eye
	var changed := false
	for i in _origins.size():
		# Opening paths and encounter layers may prune a tree after batching.
		# Remove its distant stand-in as well as its close mesh.
		if not is_instance_valid(_originals[i]):
			if _current[i] != 255:
				_current[i] = 255
				changed = true
			continue
		var d2 := eye.distance_squared_to(_origins[i])
		var tier := 0 if d2 < 22.*22. else (1 if d2 < 51.*51. else 2)
		if tier == _current[i]:
			continue
		changed = true
		_current[i] = tier
		_originals[i].visible = tier == 0
	if not changed:
		return
	var counts := [0,0,0,0]
	for i in _current.size():
		if _current[i] == 0 or _current[i] == 255:
			continue
		var k := (_current[i] - 1) * 2 + _conifer[i]
		_groups[k].set_instance_transform(counts[k], _transforms[i])
		counts[k] += 1
	for i in _groups.size():
		_groups[i].visible_instance_count = counts[i]
