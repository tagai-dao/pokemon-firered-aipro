class_name ItemModelPreview
extends Control
## Interactive 3D SubViewport turntable showcase for Bag items.

const Items := preload("res://scripts/items.gd")
const BAG_ITEMS_GLB := "res://assets/models/bag_items.glb"
const POKEDEX_GLB := "res://assets/models/pokedex.glb"

const SPRAY_FINISH := preload("res://shaders/spray_finish.gdshader")
const SPRAY_YAW := -0.435
const TURNTABLE_SPEED := 0.54
const BOB_AMP := 0.032
const BOB_SPEED := 2.25
const BASE_Y := 0.0
const SHADOW_Y := -0.80

const INGREDIENT_STYLES := {
	"rice": {"shape": "parcel", "color": "#efe9dc"},
	"salt": {"shape": "parcel", "color": "#e2ecf6"},
	"spices": {"shape": "parcel", "color": "#d85c2a"},
	"bitter_herbs": {"shape": "berry", "color": "#4b9440"},
	"honey": {"shape": "vial", "color": "#e9a92a"},
	"milk": {"shape": "vial", "color": "#f6f3ea"},
}

var _preview: SubViewportContainer
var _stage: SubViewport
var _camera: Camera3D
var _pivot: Node3D
var _shadow: MeshInstance3D
var _library_root: Node3D
var _pokedex_node: Node3D
var _meshes: Dictionary = {}
var _base_materials: Dictionary = {}

var _active_node: Node3D
var _current_id := ""
var _yaw := -0.35
var _pitch := 0.0
var _time := 0.0
var _pop_t := 1.0
var _dragging := false
var _touch_index := -1
var _inspect_hold := 0.0
var _active := true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	clip_contents = true


func _reset_pointer() -> void:
	_dragging = false
	_touch_index = -1
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func set_active(active: bool) -> void:
	_active = active
	set_process_input(active)
	if not active:
		_reset_pointer()
	if _stage != null:
		_stage.render_target_update_mode = (
			SubViewport.UPDATE_WHEN_VISIBLE if active else SubViewport.UPDATE_DISABLED
		)
	set_process(active)


func clear_item() -> void:
	_reset_pointer()
	_current_id = ""
	if _active_node != null:
		_active_node.visible = false
		_active_node = null
	if _shadow != null:
		_shadow.visible = false
	if _preview != null:
		_preview.visible = false


func show_item(item_id: String) -> void:
	if item_id.is_empty():
		clear_item()
		return
	var same := (item_id == _current_id and _active_node != null)
	_current_id = item_id
	_ensure_stage()
	if _preview != null:
		_preview.visible = true
	if same:
		_active_node.visible = true
		if _shadow != null:
			_shadow.visible = true
		return

	_hide_all_models()
	_set_spray_lighting(false)
	_inspect_hold = 0.0
	_reset_pointer()
	_pop_t = 0.0
	_pitch = 0.0

	if item_id == "pokedex":
		var dex := _ensure_pokedex()
		if dex != null:
			dex.visible = true
			_active_node = dex
			_yaw = -0.35
			if _shadow != null:
				_shadow.visible = true
			return

	var meta: Dictionary = Items.item(item_id)
	var mesh_key := _resolve_mesh_name(item_id, meta)
	var mesh_node := _meshes.get(mesh_key, null) as MeshInstance3D
	if mesh_node == null and not _meshes.is_empty():
		mesh_node = _meshes.values()[0] as MeshInstance3D
	if mesh_node == null:
		if _shadow != null:
			_shadow.visible = false
		return

	_apply_item_tint(mesh_node, item_id, meta, mesh_key)
	if mesh_key == "spray":
		_set_spray_lighting(true)
	mesh_node.visible = true
	_active_node = mesh_node
	_yaw = SPRAY_YAW if mesh_key == "spray" else -0.38
	if _shadow != null:
		_shadow.visible = true


func _set_spray_lighting(enabled: bool) -> void:
	# Rake the soft key across the bevel instead of lighting the nozzle face-on.
	var key := _stage.get_node("KeyLight") as DirectionalLight3D
	var fill := _stage.get_node("FillLight") as DirectionalLight3D
	key.rotation_degrees = Vector3(-47, -54, 0) if enabled else Vector3(-34, -36, 0)
	key.light_energy = 1.06 if enabled else 0.94
	fill.light_energy = 0.21 if enabled else 0.29
	_camera.fov = 31.3 if enabled else _regular_fov()


func _ensure_stage() -> void:
	if _preview != null:
		return

	_preview = SubViewportContainer.new()
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var downsample := ShaderMaterial.new()
	downsample.shader = preload("res://shaders/item_downsample.gdshader")
	_preview.material = downsample
	_preview.stretch = true
	_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_preview)
	resized.connect(_fit_sample_grid)
	_fit_sample_grid()

	_stage = SubViewport.new()
	_stage.own_world_3d = true
	_stage.transparent_bg = true
	_stage.msaa_3d = Viewport.MSAA_4X
	_stage.render_target_update_mode = (
		SubViewport.UPDATE_WHEN_VISIBLE if _active else SubViewport.UPDATE_DISABLED
	)
	_preview.add_child(_stage)

	# Studio WorldEnvironment
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.86, 0.90, 0.98)
	env.ambient_light_energy = 0.30
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.90
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_stage.add_child(world_env)

	# 3-point Switch studio lighting: warm key, cool cyan-lavender rim, soft fill
	var key_light := DirectionalLight3D.new()
	key_light.name = "KeyLight"
	key_light.light_color = Color("#FFF4E2")
	key_light.light_energy = 0.94
	key_light.rotation_degrees = Vector3(-34.0, -36.0, 0.0)
	_stage.add_child(key_light)

	var rim_light := DirectionalLight3D.new()
	rim_light.name = "RimLight"
	rim_light.light_color = Color("#9EC8FF")
	rim_light.light_energy = 0.86
	rim_light.rotation_degrees = Vector3(-16.0, 148.0, 0.0)
	_stage.add_child(rim_light)

	var fill_light := DirectionalLight3D.new()
	fill_light.name = "FillLight"
	fill_light.light_color = Color("#DCE6FF")
	fill_light.light_energy = 0.29
	fill_light.rotation_degrees = Vector3(-20.0, 52.0, 0.0)
	_stage.add_child(fill_light)

	# Camera framed for normalized ~0.78m radius items + contact shadow
	_camera = Camera3D.new()
	_camera.name = "ItemCamera"
	_camera.fov = 33.0
	_camera.near = 0.1
	_camera.far = 30.0
	_stage.add_child(_camera)
	_camera.look_at_from_position(Vector3(0.0, 0.60, 3.25), Vector3(0.0, -0.025, 0.0), Vector3.UP)

	# Subtle radial contact shadow disc underneath the floating item
	_shadow = _build_contact_shadow()
	_shadow.visible = false
	_stage.add_child(_shadow)

	# Turntable pivot
	_pivot = Node3D.new()
	_pivot.name = "ItemPivot"
	_pivot.position = Vector3(0.0, BASE_Y, 0.0)
	_stage.add_child(_pivot)

	_load_item_library()


func _build_contact_shadow() -> MeshInstance3D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.42, 0.78, 1.0])
	grad.colors = PackedColorArray([
		Color(0.07, 0.10, 0.18, 0.42),
		Color(0.07, 0.10, 0.18, 0.28),
		Color(0.07, 0.10, 0.18, 0.08),
		Color(0.07, 0.10, 0.18, 0.0),
	])
	var tex := GradientTexture2D.new()
	tex.width = 128
	tex.height = 128
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.gradient = grad

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.render_priority = 1

	var quad := QuadMesh.new()
	quad.size = Vector2(1.42, 0.86)

	var mi := MeshInstance3D.new()
	mi.name = "ContactShadow"
	mi.mesh = quad
	mi.material_override = mat
	mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	mi.position = Vector3(0.0, SHADOW_Y, 0.0)
	return mi


func _instantiate_glb(path: String) -> Node3D:
	if ResourceLoader.exists(path):
		var packed := load(path) as PackedScene
		if packed != null:
			var inst := packed.instantiate()
			if inst is Node3D:
				return inst
	# Runtime fallback if .glb has not been pre-imported yet
	var abs_path := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_path):
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(abs_path, state) == OK:
			var scene := doc.generate_scene(state)
			if scene is Node3D:
				return scene
	return null


func _load_item_library() -> void:
	_library_root = _instantiate_glb(BAG_ITEMS_GLB)
	if _library_root == null:
		return
	_library_root.name = "BagItemsLibrary"
	_pivot.add_child(_library_root)
	_collect_library_meshes(_library_root)


func _collect_library_meshes(node: Node) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			var key := mi.name.to_lower()
			mi.visible = false
			mi.position = Vector3.ZERO
			_meshes[key] = mi
			var mats: Array = []
			if mi.mesh != null:
				for s in mi.mesh.get_surface_count():
					var base_mat := mi.mesh.surface_get_material(s)
					mats.append(base_mat)
			_base_materials[key] = mats
		elif child.get_child_count() > 0:
			_collect_library_meshes(child)


func _ensure_pokedex() -> Node3D:
	if _pokedex_node != null:
		return _pokedex_node
	var raw := _instantiate_glb(POKEDEX_GLB)
	if raw == null:
		return null
	var wrapper := Node3D.new()
	wrapper.name = "PokedexShowcase"
	wrapper.add_child(raw)
	_pivot.add_child(wrapper)

	# Normalize Pokedex bounds to match ~0.78m item radius centered at origin
	var aabb := _compute_hierarchy_aabb(raw, Transform3D.IDENTITY)
	if aabb.size.length() > 0.001:
		var center := aabb.get_center()
		var max_r := aabb.size.length() * 0.5
		var s := 0.78 / maxf(max_r, 0.001)
		raw.scale = Vector3.ONE * s
		raw.position = -center * s
	wrapper.visible = false
	_pokedex_node = wrapper
	return _pokedex_node


func _compute_hierarchy_aabb(node: Node, parent_xform: Transform3D) -> AABB:
	var xform := parent_xform
	if node is Node3D:
		xform = parent_xform * (node as Node3D).transform
	var box := AABB()
	var has_box := false
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			box = xform * mi.get_aabb()
			has_box = true
	for child in node.get_children():
		var child_box := _compute_hierarchy_aabb(child, xform)
		if child_box.size.length() > 0.0:
			box = box.merge(child_box) if has_box else child_box
			has_box = true
	return box


func _hide_all_models() -> void:
	for mi in _meshes.values():
		if is_instance_valid(mi):
			mi.visible = false
	if is_instance_valid(_pokedex_node):
		_pokedex_node.visible = false
	_active_node = null


func _resolve_mesh_name(item_id: String, meta: Dictionary) -> String:
	var cat := String(meta.get("category", ""))
	if cat == "balls":
		return item_id if _meshes.has(item_id) else "poke_ball"
	if cat == "tm":
		return "tm"
	var icon: Dictionary = meta.get("icon", {})
	var shape := String(icon.get("shape", ""))
	if shape != "" and _meshes.has(shape):
		return shape
	if INGREDIENT_STYLES.has(item_id):
		return String(INGREDIENT_STYLES[item_id].get("shape", "parcel"))
	if cat == "berries":
		return "berry"
	if cat == "medicine":
		return "spray"
	return "device"


func _parse_color(hex: String, fallback: Color) -> Color:
	if hex.is_empty():
		return fallback
	return Color.from_string(hex, fallback)


func _regular_fov() -> float:
	# Reserve enough width for spherical items in the portrait showcase.
	var aspect := size.x / maxf(size.y, 1.0)
	return lerpf(36.0, 33.0, smoothstep(0.82, 0.92, aspect))


func _fit_sample_grid() -> void:
	if _camera != null and _active_node != _meshes.get("spray"):
		_camera.fov = _regular_fov()
	# Downsample the small 3D view on WebGL, where multisampling varies by driver.
	# Keep the interactive parent and its hit area at native resolution.
	var factor := clampf(588.0 / maxf(1.0, maxf(size.x, size.y)), 1.0, 2.0)
	(_preview.material as ShaderMaterial).set_shader_parameter("sample_radius", 0.65 * (factor - 1.0))
	_preview.scale = Vector2.ONE / factor
	_preview.offset_right = size.x * (factor - 1.0)
	_preview.offset_bottom = size.y * (factor - 1.0)


func _apply_item_tint(mesh_node: MeshInstance3D, item_id: String, meta: Dictionary, mesh_key: String) -> void:
	if mesh_node.mesh == null:
		return
	var icon: Dictionary = meta.get("icon", {})
	var fallback_hex := ""
	if INGREDIENT_STYLES.has(item_id):
		fallback_hex = String(INGREDIENT_STYLES[item_id].get("color", ""))
	var icon_col := _parse_color(String(icon.get("color", fallback_hex)), Color("#9b59d0"))
	var top_col := _parse_color(String(meta.get("top", "")), icon_col)
	var default_accent := Color("#dc2626") if item_id == "premier_ball" else icon_col
	var accent_col := _parse_color(String(meta.get("accent", "")), default_accent)

	var base_list: Array = _base_materials.get(mesh_key, [])
	for s in mesh_node.mesh.get_surface_count():
		var src_mat: Material = base_list[s] if s < base_list.size() else mesh_node.mesh.surface_get_material(s)
		if src_mat == null:
			continue
		var mname := src_mat.resource_name.to_lower()
		if mesh_key == "spray" and (mname in ["spray porcelain", "spray alloy"] or mname.begins_with("tint_mat")):
			var finish := ShaderMaterial.new()
			finish.shader = SPRAY_FINISH
			finish.set_shader_parameter("alloy", mname == "spray alloy")
			if mname.begins_with("tint_mat"):
				finish.set_shader_parameter("lacquer", true)
				finish.set_shader_parameter("tint", icon_col)
			mesh_node.set_surface_override_material(s, finish)
			continue
		var mat := src_mat.duplicate() as StandardMaterial3D
		if mat == null:
			continue
		if mesh_key == "spray":
			mat.vertex_color_use_as_albedo = true
			mat.vertex_color_is_srgb = false

		if mname.begins_with("cap_mat"):
			mat.albedo_color = Color("#adc3da")
			mat.clearcoat_enabled = false
			mat.roughness = 0.51
		elif mname.begins_with("label_mat"):
			mat.albedo_color = Color("#e7e9db")
			mat.roughness = 0.71
		elif mname.begins_with("band_mat"):
			mat.albedo_color = Color("#253149")
		elif mname.begins_with("top_mat"):
			mat.albedo_color = top_col
		elif mname.begins_with("accent_mat"):
			mat.albedo_color = accent_col
		elif mname.begins_with("tint_mat"):
			mat.albedo_color = icon_col
			if mesh_key == "vial":
				mat.emission_enabled = true
				mat.emission = icon_col
				mat.emission_energy_multiplier = 0.42
				mat.roughness = 0.16
			elif mesh_key == "tm":
				mat.metallic = 0.80
				mat.roughness = 0.16
				mat.emission_enabled = true
				mat.emission = icon_col
				mat.emission_energy_multiplier = 0.16
			elif mesh_key == "nugget":
				mat.metallic = 0.92
				mat.roughness = 0.16
			elif mesh_key == "candy":
				mat.roughness = 0.14
				mat.clearcoat_enabled = true
				mat.clearcoat = 0.90
		elif mname.begins_with("screen_mat"):
			var screen_tint := Color("#26d8ef").lerp(icon_col, 0.28)
			mat.albedo_color = screen_tint
			mat.emission_enabled = true
			mat.emission = screen_tint
			mat.emission_energy_multiplier = 0.92

		mesh_node.set_surface_override_material(s, mat)


func _input(event: InputEvent) -> void:
	# The game's touch overlay consumes native gestures before GUI dispatch.
	# Capture only touches started on this item, leaving menu buttons alone.
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag):
		return
	if not _active or _active_node == null or not is_visible_in_tree():
		return
	var local := make_input_local(event)
	if event is InputEventScreenTouch and event.pressed:
		if _dragging or _touch_index != -1 or not Rect2(Vector2.ZERO, size).has_point(local.position):
			return
		var panel := get_parent()
		if panel.has_method("modal") and panel.modal():
			return
	elif event.index != _touch_index:
		return
	_gui_input(local)
	get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if not _active or _active_node == null:
		return
	if event is InputEventScreenTouch:
		if event.pressed and _touch_index == -1 and not _dragging:
			_touch_index = event.index
		elif not event.pressed and event.index == _touch_index:
			_touch_index = -1
		accept_event()
		return
	if event is InputEventMouse and (event.device == InputEvent.DEVICE_ID_EMULATION or _touch_index != -1):
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		mouse_default_cursor_shape = Control.CURSOR_DRAG if _dragging else Control.CURSOR_POINTING_HAND
		accept_event()
		return
	var movement: Vector2
	if event is InputEventScreenDrag and event.index == _touch_index:
		movement = event.relative
	elif event is InputEventMouseMotion and _dragging:
		movement = event.relative
	else:
		return
	_inspect_hold = 2.5
	_yaw += movement.x * 0.015
	_pitch = clampf(_pitch + movement.y * 0.009, -0.45, 0.45)
	accept_event()


func _process(delta: float) -> void:
	if not _active or not is_visible_in_tree() or _pivot == null or _active_node == null:
		return
	_time += delta
	if not _dragging and _touch_index == -1:
		# Consume only time beyond the inspection delay, including after a frame stall.
		var motion := maxf(0.0, delta - _inspect_hold)
		_inspect_hold = maxf(0.0, _inspect_hold - delta)
		if motion > 0.0:
			if _active_node == _meshes.get("spray"):
				_yaw = lerp_angle(_yaw, SPRAY_YAW + 0.045 * sin(_time * 0.82), 1.0 - exp(-3.0 * motion))
			else:
				_yaw = wrapf(_yaw + TURNTABLE_SPEED * motion, -PI, PI)
			_pitch = lerpf(_pitch, 0.0, 1.0 - exp(-5.0 * motion))
	if _pop_t < 1.0:
		_pop_t = minf(1.0, _pop_t + delta * 6.5)
	var ease_out := 1.0 - pow(1.0 - _pop_t, 3.0)
	var sc := lerpf(0.84, 1.0, ease_out)
	var bob := sin(_time * BOB_SPEED) * BOB_AMP

	_pivot.position = Vector3(0.0, BASE_Y + bob, 0.0)
	_pivot.rotation = Vector3(_pitch, _yaw, 0.0)
	_pivot.scale = Vector3.ONE * sc

	if _shadow != null and _shadow.visible:
		var shadow_scale := (1.0 - bob * 1.45) * sc
		if _active_node == _meshes.get("spray"):
			_shadow.scale = Vector3(0.79 * shadow_scale, 0.86 * shadow_scale, 1.0)
		else:
			_shadow.scale = Vector3(shadow_scale, shadow_scale, 1.0)
