extends Control
## Shared 3D portrait for the Pokédex and party summary.

const Visual := preload("res://scripts/aipro_model_visual.gd")
const Props := preload("res://scripts/world/props.gd")
var _preview: SubViewportContainer
var _stage: SubViewport
var _model: Node3D
var _token := ""
var _turn := 0.0
var _species := ""
var _shiny := false
var _bounds := AABB()
var full_body := false


func show_model(species: String, shiny := false, edition := "", token := "") -> bool:
	if species == _species and shiny == _shiny and token == _token:
		return is_instance_valid(_model)
	_turn = 0.0
	_token = token
	_species = species
	_shiny = shiny
	if is_instance_valid(_model):
		_model.get_parent().free()
		_model = null
	if _preview != null:
		_preview.hide()
	if species.is_empty():
		return false
	if _preview == null:
		_preview = SubViewportContainer.new()
		_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_preview.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_preview.stretch = true
		add_child(_preview)
		_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_stage = SubViewport.new()
		_stage.own_world_3d = true
		_stage.transparent_bg = true
		_stage.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
		_preview.add_child(_stage)
		_stage.size_changed.connect(_fit_camera)
		var key := DirectionalLight3D.new()
		key.rotation_degrees = Vector3(-52, -32, 0)
		key.light_energy = 1.35
		_stage.add_child(key)
		var fill := DirectionalLight3D.new()
		fill.rotation_degrees = Vector3(-29, 145, 0)
		fill.light_energy = 0.85
		_stage.add_child(fill)
		var camera := Camera3D.new()
		camera.name = "PreviewCamera"
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		_stage.add_child(camera)
	var source := Sprite3D.new()
	_stage.add_child(source)
	_model = Visual.attach(source, species, 1.0, shiny, false, edition)
	if _model == null:
		source.free()
		return false
	_model.model_loaded.connect(_refresh_loaded_model, CONNECT_ONE_SHOT)
	_model.set_enabled(true)
	_model.dress_collection(edition,token)
	var direction := Vector3(0.28, 0, 1)
	if species == "Gyarados":
		direction = Vector3(1, 0, 0.40)
	_model.pose(direction, &"Idle", 1.0)
	_bounds = _portrait_bounds() if not full_body else AABB()
	_fit_camera()
	_preview.show()
	return true


func _gui_input(event: InputEvent) -> void:
	if _token.is_empty():
		return
	if event is InputEventScreenDrag or (event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		_turn += event.relative.x * 0.015
		accept_event()


func _process(delta: float) -> void:
	if is_visible_in_tree() and is_instance_valid(_model):
		var direction := Vector3(1, 0, 0.40) if _species == "Gyarados" else Vector3(0.28, 0, 1)
		_model.pose(direction.rotated(Vector3.UP, _turn), &"Idle", delta)


func _refresh_loaded_model() -> void:
	_bounds = _portrait_bounds() if not full_body else AABB()
	_fit_camera()


func _fit_camera() -> void:
	if not is_instance_valid(_model):
		return
	var camera := _stage.get_node("PreviewCamera") as Camera3D
	var bounds := _bounds
	if full_body:
		# The skin's mesh bounds can describe a T-pose or bind-space geometry.
		bounds = AABB(Vector3(-0.52, -0.06, -0.36), Vector3(1.04, 1.14, 0.72))
	var center := bounds.get_center()
	var radius := maxf(bounds.size.length(), 0.3)
	camera.look_at_from_position(center + Vector3(0.8, 0.55, 2.5) * radius, center)
	var right := camera.global_basis.x.abs()
	var up := camera.global_basis.y.abs()
	var aspect := float(_stage.size.x) / maxf(_stage.size.y, 1.0)
	var width := right.dot(bounds.size)
	var height := up.dot(bounds.size)
	camera.size = maxf(maxf(height, width / maxf(aspect, 0.01)) * 1.14, 0.25)


func _portrait_bounds() -> AABB:
	var bounds := AABB()
	var has_vertices := false
	for mesh: MeshInstance3D in Props.meshes(_model):
		if mesh.skin == null:
			var box := mesh.global_transform * mesh.get_aabb()
			bounds = bounds.merge(box) if has_vertices else box
			has_vertices = true
			continue
		var skeleton := mesh.get_node_or_null(mesh.skeleton) as Skeleton3D
		if skeleton == null:
			continue
		var binds: Array[Transform3D] = []
		for i in mesh.skin.get_bind_count():
			var bone := mesh.skin.get_bind_bone(i)
			if bone < 0:
				bone = skeleton.find_bone(mesh.skin.get_bind_name(i))
			var pose := skeleton.get_bone_global_pose(bone) if bone >= 0 else Transform3D.IDENTITY
			binds.append(mesh.global_transform * pose * mesh.skin.get_bind_pose(i))
		for surface in mesh.mesh.get_surface_count():
			var arrays := mesh.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] if arrays[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
			var influences := 8 if mesh.mesh.surface_get_format(surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS else 4
			for i in vertices.size():
				var point := mesh.global_transform * vertices[i]
				if not weights.is_empty():
					point = Vector3.ZERO
					for j in influences:
						var slot := i * influences + j
						if weights[slot] > 0.0 and joints[slot] < binds.size():
							point += (binds[joints[slot]] * vertices[i]) * weights[slot]
				bounds = bounds.expand(point) if has_vertices else AABB(point, Vector3.ZERO)
				has_vertices = true
	return bounds
