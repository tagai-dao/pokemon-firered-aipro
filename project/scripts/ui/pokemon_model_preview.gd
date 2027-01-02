extends Control
## Shared 3D portrait for the Pokédex and party summary.

const Visual := preload("res://scripts/aipro_model_visual.gd")
const Props := preload("res://scripts/world/props.gd")
const UNSAFE_IDLE_TOKENS: PackedStringArray = [
	"swim", "dive", "water", "float", "sleep", "down", "faint",
	"fall", "jump", "fly", "run", "walk", "attack", "hit", "damage", "die",
]
const PREFERRED_IDLE_TOKENS: PackedStringArray = [
	"wait", "idle", "stand", "default", "breath", "ba01", "kw01", "fi01",
]
var _preview: SubViewportContainer
var _stage: SubViewport
var _model: Node3D
var _token := ""
var _edition := ""
var _turn := 0.0
var pose_clip: StringName = &"Idle"
var pose_facing := Vector3.ZERO
var _species := ""
var _shiny := false
var _bounds := AABB()
var full_body := false
var studio_portrait := false
## The interactive party / pause turntable is the only portrait with a shadow pass.
var showcase := false
var _hero_lighting := false
var _key_light: DirectionalLight3D
var _fill_light: DirectionalLight3D
var _rim_light: DirectionalLight3D
var _tail_light: OmniLight3D
var _tail_skeleton: Skeleton3D
var _tail_bone := -1
var _fire_t := 0.0
var _world_env: WorldEnvironment
var _pedestal: Node3D


static func _build_rock_tier(top_r: float, bot_r: float, h: float, sides: int, seed_offset: float, crag: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top_pts: Array[Vector3] = []
	var bot_pts: Array[Vector3] = []
	for i in sides:
		var ang := TAU * float(i) / float(sides)
		var n_top := 1.0 + sin(ang * 3.0 + seed_offset) * crag + cos(ang * 5.0 - seed_offset * 1.7) * (crag * 0.52)
		var n_bot := 1.0 + sin(ang * 3.0 + seed_offset + 0.55) * (crag * 1.25) + cos(ang * 4.0 + seed_offset) * (crag * 0.62)
		var rt := top_r * n_top
		var rb := bot_r * n_bot
		top_pts.append(Vector3(cos(ang) * rt, 0.0, sin(ang) * rt))
		bot_pts.append(Vector3(cos(ang) * rb, -h, sin(ang) * rb))
	var top_center := Vector3(0.0, 0.012, 0.0)
	var bot_center := Vector3(0.0, -h, 0.0)
	for i in sides:
		var j := (i + 1) % sides
		# Top walkable stone face (+Y normal, clockwise from above)
		st.add_vertex(top_center)
		st.add_vertex(top_pts[i])
		st.add_vertex(top_pts[j])
		# Outer rock bevel face (outward normal, clockwise from outside)
		st.add_vertex(top_pts[j])
		st.add_vertex(top_pts[i])
		st.add_vertex(bot_pts[i])
		st.add_vertex(top_pts[j])
		st.add_vertex(bot_pts[i])
		st.add_vertex(bot_pts[j])
		# Bottom cap (-Y normal)
		st.add_vertex(bot_center)
		st.add_vertex(bot_pts[j])
		st.add_vertex(bot_pts[i])
	st.generate_normals()
	return st.commit()


func _ensure_pedestal() -> void:
	if _pedestal != null or _stage == null:
		return
	_pedestal = Node3D.new()
	_pedestal.name = "HeroPedestal"

	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = Color("#423241")
	cap_mat.roughness = 0.90
	cap_mat.metallic = 0.03

	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color("#2A1E30")
	base_mat.roughness = 0.93
	base_mat.metallic = 0.02

	var pillar_mat := StandardMaterial3D.new()
	pillar_mat.albedo_color = Color("#1F1527")
	pillar_mat.roughness = 0.96
	pillar_mat.metallic = 0.01

	var crag_mat := StandardMaterial3D.new()
	crag_mat.albedo_color = Color("#372A3B")
	crag_mat.roughness = 0.90
	crag_mat.metallic = 0.03

	# Upper tier: wide flat-topped volcanic rock slab so both feet sit solidly inside stone
	var cap_mi := MeshInstance3D.new()
	cap_mi.mesh = _build_rock_tier(0.96, 1.16, 0.15, 14, 0.4, 0.085)
	cap_mi.material_override = cap_mat
	cap_mi.position = Vector3(0.0, 0.0, 0.0)
	_pedestal.add_child(cap_mi)

	# Mid tier: broader craggy volcanic ledge
	var base_mi := MeshInstance3D.new()
	base_mi.mesh = _build_rock_tier(1.12, 1.48, 0.40, 14, 1.9, 0.115)
	base_mi.material_override = base_mat
	base_mi.position = Vector3(0.0, -0.12, 0.0)
	_pedestal.add_child(base_mi)

	# Deep lower cliff pillar/skirt extending all the way down into the horizon ridge
	var pillar_mi := MeshInstance3D.new()
	pillar_mi.mesh = _build_rock_tier(1.42, 2.18, 1.35, 16, 3.2, 0.13)
	pillar_mi.material_override = pillar_mat
	pillar_mi.position = Vector3(0.0, -0.46, 0.0)
	_pedestal.add_child(pillar_mi)

	# Subtle sculpted flanking rock crags for natural volcanic mountain peak silhouette
	var crag_specs := [
		[Vector3(-0.98, -0.10, 0.28), Vector3(0.42, 0.62, 0.36), 0.3],
		[Vector3(1.00, -0.11, 0.22), Vector3(0.44, 0.66, 0.38), 1.8],
		[Vector3(0.18, -0.14, -0.92), Vector3(0.50, 0.56, 0.40), 3.1],
	]
	for spec in crag_specs:
		var cmi := MeshInstance3D.new()
		cmi.mesh = _build_rock_tier(0.78, 1.32, 1.0, 8, float(spec[2]), 0.14)
		cmi.material_override = crag_mat
		cmi.position = spec[0]
		cmi.scale = spec[1]
		_pedestal.add_child(cmi)

	# Grounded dark contact shadow disc directly beneath the Pokémon's feet on the rock slab
	var shadow_grad := Gradient.new()
	shadow_grad.offsets = PackedFloat32Array([0.0, 0.45, 0.78, 1.0])
	shadow_grad.colors = PackedColorArray([
		Color(0.051, 0.031, 0.071, 0.70),
		Color(0.051, 0.031, 0.071, 0.56),
		Color(0.051, 0.031, 0.071, 0.18),
		Color(0.051, 0.031, 0.071, 0.0),
	])
	var shadow_tex := GradientTexture2D.new()
	shadow_tex.width = 128
	shadow_tex.height = 128
	shadow_tex.fill = GradientTexture2D.FILL_RADIAL
	shadow_tex.fill_from = Vector2(0.5, 0.5)
	shadow_tex.fill_to = Vector2(0.5, 0.0)
	shadow_tex.gradient = shadow_grad
	var shadow_mat := StandardMaterial3D.new()
	shadow_mat.albedo_texture = shadow_tex
	shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	shadow_mat.render_priority = 1
	var shadow_quad := QuadMesh.new()
	shadow_quad.size = Vector2(1.72, 1.38)
	var shadow_mi := MeshInstance3D.new()
	shadow_mi.name = "ContactShadow"
	shadow_mi.mesh = shadow_quad
	shadow_mi.material_override = shadow_mat
	shadow_mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	shadow_mi.position = Vector3(0.0, 0.018, 0.04)
	_pedestal.add_child(shadow_mi)

	_stage.add_child(_pedestal)


func set_hero_lighting(enabled: bool = true) -> void:
	_hero_lighting = enabled
	_apply_lighting()
	_style_loaded_model()


func _apply_lighting() -> void:
	if _stage == null:
		return
	if full_body and not _edition.is_empty():
		_key_light.shadow_enabled = true
		_key_light.shadow_normal_bias = 0.2
		_key_light.shadow_opacity = 0.55
		_key_light.light_specular = 0.0
		_fill_light.light_specular = 0.0
		_stage.msaa_3d = Viewport.MSAA_4X
	if studio_portrait and not _hero_lighting:
		_stage.msaa_3d = Viewport.MSAA_4X
		if _world_env == null:
			_world_env = WorldEnvironment.new()
			_world_env.environment = Environment.new()
			_stage.add_child(_world_env)
		var env := _world_env.environment
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color("dce6ff")
		env.ambient_light_energy = 0.36
		_key_light.rotation_degrees = Vector3(-44, 32, 0)
		_key_light.light_color = Color("fff3e2")
		_key_light.light_energy = 1.0
		_fill_light.rotation_degrees = Vector3(-8, -48, 0)
		_fill_light.light_color = Color("c1dfff")
		_fill_light.light_energy = 0.32
		if _rim_light == null:
			_rim_light = DirectionalLight3D.new()
			_stage.add_child(_rim_light)
		_rim_light.rotation_degrees = Vector3(-26, -138, 0)
		_rim_light.light_color = Color("fff4d8")
		_rim_light.light_energy = 1.3
		if showcase:
			_stage.msaa_3d = Viewport.MSAA_2X
			env.ambient_light_color = Color("dee9ff")
			env.ambient_light_energy = 0.24
			_key_light.rotation_degrees = Vector3(-51, 29, 0)
			_key_light.light_energy = 0.49
			_key_light.shadow_enabled = true
			_key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			_key_light.shadow_opacity = 0.17
			_key_light.shadow_normal_bias = 1.3
			_key_light.shadow_blur = 2.0
			_fill_light.light_energy = 0.19
			_rim_light.light_energy = 0.42
		return
	if _hero_lighting:
		_stage.msaa_3d = Viewport.MSAA_4X
		if _world_env == null:
			_world_env = WorldEnvironment.new()
			_world_env.environment = Environment.new()
			_stage.add_child(_world_env)
		_world_env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_world_env.environment.ambient_light_color = Color("#ded8ff")
		_world_env.environment.ambient_light_energy = 0.45
		if _key_light != null:
			_key_light.rotation_degrees = Vector3(-34, -43, 0)
			_key_light.light_color = Color("#ffebcd")
			_key_light.light_energy = 1.10
		if _fill_light != null:
			_fill_light.rotation_degrees = Vector3(-12, 39, 0)
			_fill_light.light_color = Color("#c8dcff")
			_fill_light.light_energy = 0.45
		if _rim_light == null:
			_rim_light = DirectionalLight3D.new()
			_stage.add_child(_rim_light)
		# Strong warm golden-orange 3/4 rim-back light matching the sunset horizon
		_rim_light.rotation_degrees = Vector3(-8, 152, 0)
		_rim_light.light_color = Color("#FFB347")
		_rim_light.light_energy = 1.35
		_rim_light.visible = true
		if _tail_light == null:
			_tail_light = OmniLight3D.new()
			_stage.add_child(_tail_light)
		_tail_light.light_color = Color("#FF7E26")
		_tail_light.light_energy = 0.42
		_tail_light.omni_range = 0.92
		_tail_light.omni_attenuation = 1.0
		_tail_light.visible = true
		_ensure_pedestal()
		if _pedestal != null:
			_pedestal.visible = true
	else:
		if _world_env != null:
			_world_env.environment.ambient_light_energy = 0.0
		if _key_light != null:
			_key_light.rotation_degrees = Vector3(-52, -32, 0)
			_key_light.light_color = Color("#fff0db")
			_key_light.light_energy = 1.35
		if _fill_light != null:
			_fill_light.rotation_degrees = Vector3(-18, 48, 0)
			_fill_light.light_color = Color("#c5deff")
			_fill_light.light_energy = 0.52
		if _rim_light == null:
			_rim_light = DirectionalLight3D.new()
			_stage.add_child(_rim_light)
		_rim_light.rotation_degrees = Vector3(-26, 155, 0)
		_rim_light.light_color = Color("#ffebc8")
		_rim_light.light_energy = 1.05
		if full_body and not _edition.is_empty():
			_rim_light.light_specular = 0.0
			_key_light.light_energy = 0.79
			_fill_light.light_energy = 0.34
			_rim_light.light_energy = 0.72
			if _world_env == null:
				_world_env = WorldEnvironment.new()
				_world_env.environment = Environment.new()
				_stage.add_child(_world_env)
			var ambient := _world_env.environment
			ambient.fog_enabled = false
			ambient.ssr_enabled = false
			ambient.glow_enabled = false
			ambient.tonemap_mode = Environment.TONE_MAPPER_LINEAR
			ambient.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			ambient.ambient_light_color = Color("#fffaed")
			ambient.ambient_light_energy = 0.22
			if _edition == "prism":
				_key_light.light_energy = 1.05 if _species == "Snorlax" else 0.88
				_fill_light.light_energy = 0.49
				ambient.ambient_light_energy = 0.32 if _species == "Snorlax" else 0.18
		_rim_light.visible = true
		if _tail_light != null:
			_tail_light.visible = false
		if _pedestal != null:
			_pedestal.visible = false


func _fit_studio_grid() -> void:
	if not studio_portrait or _hero_lighting or _preview == null:
		return
	var factor := clampf(720.0 / maxf(1.0, maxf(size.x, size.y)), 1.0, 1.75)
	if showcase:
		# An integer 2:1 resolve puts a bilinear sample at the centre of each
		# block of four texels. Limit the long edge on oversized cards.
		factor = clampf(960.0 / maxf(1.0, maxf(size.x, size.y)), 1.0, 2.0)
		(_preview.material as ShaderMaterial).set_shader_parameter("sample_scale", factor)
	_preview.scale = Vector2.ONE / factor
	_preview.offset_right = size.x * (factor - 1.0)
	_preview.offset_bottom = size.y * (factor - 1.0)


func show_model(species: String, shiny := false, edition := "", token := "") -> bool:
	if species == _species and shiny == _shiny and token == _token and edition == _edition:
		return is_instance_valid(_model)
	_turn = 0.0
	_token = token
	_edition = edition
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
		if studio_portrait and not _hero_lighting:
			if showcase:
				var resolve := ShaderMaterial.new()
				resolve.shader = preload("res://shaders/portrait_resolve.gdshader")
				_preview.material = resolve
			resized.connect(_fit_studio_grid)
			_fit_studio_grid()
		_key_light = DirectionalLight3D.new()
		_key_light.rotation_degrees = Vector3(-52, -32, 0)
		_key_light.light_energy = 1.35
		_stage.add_child(_key_light)
		_fill_light = DirectionalLight3D.new()
		_fill_light.rotation_degrees = Vector3(-29, 145, 0)
		_fill_light.light_energy = 0.85
		_stage.add_child(_fill_light)
		_apply_lighting()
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
	# Cached rigs emit model_loaded inside attach(), streamed rigs emit it later.
	if _model.visible:
		_refresh_loaded_model()
	return true


# Small live displays sample this transparent stage directly. Keep loading
# on WebRegion so closing a wheel never resumes a coroutine on a freed rig.
var _badge_request := ""
var _badge_key := ""

func badge_texture(mon: RefCounted) -> Texture2D:
	if mon == null or mon.egg or DisplayServer.get_name() == "headless":
		return null
	var species := String(mon.art_species)
	var edition := str(mon.collection.get("edition", ""))
	var token := str(mon.collection.get("id", ""))
	var signature := "%s|%s|%s|%s" % [species, mon.shiny, edition, token]
	if _badge_key != signature:
		var part := "dex-" + str(preload("res://scripts/dex.gd").species(species).get("dex_no", 0))
		if species == "Pikachu" and edition in ["tea", "ash", "burning_shadows"]:
			part = "actor-lets_go_collector_pikachu"
		elif species == "Articuno" and edition == "fossil":
			part = "actor-lets_go_collector_articuno"
		elif species == "Pikachu":
			part = "actor-lets_go_pikachu"
		elif species == "Eevee":
			part = "actor-lets_go_partner_eevee"
		if not WebRegion.mounted.has(part) and WebRegion.available(part):
			if _badge_request != part:
				_badge_request = part
				WebRegion.ensure(part, true)
			return null
		full_body = true
		pose_facing = Vector3(-0.12, 0, 1) if species != "Gyarados" else Vector3(1, 0, 0.4)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		position = Vector2(-4096,-4096)
		size = Vector2(192,192)
		if not show_model(species, mon.shiny, edition, token):
			return null
		_stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_key_light.rotation_degrees = Vector3(-32,-23,0)
		_key_light.light_energy = 1.7
		_fill_light.rotation_degrees = Vector3(-10,49,0)
		_fill_light.light_energy = 0.78
		_badge_key = signature
		# Keep the baked portrait through the first draw of the new stage.
		return null
	if not portrait_ready():
		return null
	return _stage.get_texture()


func portrait_ready() -> bool:
	return is_instance_valid(_model) and _model.visible and _preview.visible


const AZURE_TOKEN := "3752517359105487050307756920797764561110447724822546163209933167667390312233"

func _default_facing() -> Vector3:
	if pose_facing != Vector3.ZERO:
		return pose_facing
	if full_body and not _edition.is_empty():
		if _edition == "prism":
			var turn := float({"Pikachu":0.85,"Dragonite":0.46,"Charmander":1.73,"Lapras":0.93,"Vulpix":0.42,"Jolteon":0.52,"Flareon":0.23,"Eevee":2.0,"Snorlax":0.78,"Psyduck":0.7,"Mewtwo":1.05,"Blastoise":0.71,"Charizard":0.86,"Venusaur":1.0}.get(_species,1.12))
			return Vector3(0.70 if _token == AZURE_TOKEN else turn,0,1)
		if _edition == "tea" and _token in preload("res://scripts/collection/edition_model.gd").STYLES:
			return Vector3(1.88,0,1)
		if _edition == "mew_v":
			return Vector3(1.32,0,1)
		return Vector3(-0.20 if _edition == "fossil" else 1.55, 0.0, 1.0)
	if _species == "Gyarados":
		return Vector3(1.0, 0.0, 0.40)
	if _hero_lighting:
		return Vector3(-1.0, 0.0, 0.95)
	if studio_portrait:
		return Vector3(0.64, 0.0, 1.0)
	return Vector3(0.48, 0.0, 1.0)


func _gui_input(event: InputEvent) -> void:
	if _token.is_empty() or _hero_lighting:
		return
	if event is InputEventScreenDrag or (event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		_turn += event.relative.x * 0.015
		accept_event()


func _process(delta: float) -> void:
	if is_visible_in_tree() and is_instance_valid(_model):
		var direction := _default_facing()
		_model.pose(direction.rotated(Vector3.UP, _turn), pose_clip, delta)
		_model.rotation.x = 0.0
		_model.rotation.z = 0.0
	if _hero_lighting and _tail_light != null and _tail_light.visible:
		_fire_t += delta
		_tail_light.light_energy = 0.42 + sin(_fire_t * 7.3) * 0.08 + sin(_fire_t * 13.1) * 0.04
		if is_instance_valid(_tail_skeleton) and _tail_bone >= 0:
			_tail_light.global_position = _tail_skeleton.global_transform * _tail_skeleton.get_bone_global_pose(_tail_bone).origin


func _refresh_loaded_model() -> void:
	# The rig ignores pose() while streaming. Face it before measuring the mesh.
	# The field rig looks over its shoulder to find a trainer. A full-size
	# preview has its own camera where its gaze should stay forward.
	_model.get_node("Motion").in_portrait = true
	_model.pose(_default_facing().rotated(Vector3.UP, _turn), pose_clip, 1.0)
	_model.rotation.x = 0.0
	_model.rotation.z = 0.0
	if full_body and _species == "Charizard" and _edition == "prism":
		_model.get_node("Motion").set_meta("collector_tail",true)
	if full_body and _species == "Pikachu" and not _edition.is_empty():
		var rigs = _model.find_children("*","Skeleton3D",true,false)
		if rigs.size():
			var rig: Skeleton3D = rigs[0]
			var tail := rig.find_bone("Tail1")
			if tail >= 0 and not rig.has_meta("portrait_tail"):
				rig.set_meta("portrait_tail",true)
				var parent := rig.get_bone_parent(tail)
				var axis := (rig.global_basis * rig.get_bone_global_rest(parent).basis).inverse() * _model.global_basis.x
				var yaw := (rig.global_basis * rig.get_bone_global_rest(parent).basis).inverse() * _model.global_basis.y
				var spread := Quaternion(yaw.normalized(),0.88) if _edition == "prism" else Quaternion.IDENTITY
				var modifier := SkeletonModifier3D.new()
				rig.add_child(modifier)
				modifier.modification_processed.connect(func():
					rig.set_bone_pose_rotation(tail,spread*Quaternion(axis.normalized(),-0.74 if _token == AZURE_TOKEN else -0.60)*rig.get_bone_pose_rotation(tail)))
	_ensure_upright_pose()
	_style_loaded_model()
	_bounds = _portrait_bounds() if not full_body else AABB()
	_fit_camera()
	_preview.show()


func _ensure_upright_pose() -> void:
	if not is_instance_valid(_model):
		return
	_select_safe_idle_animation()
	if _hero_lighting:
		return
	var motion := _model.get_node_or_null("Motion") as Node3D
	if motion == null or motion.get_child_count() == 0:
		return
	var imported: Node3D = null
	for child in motion.get_children():
		if child is Node3D:
			imported = child as Node3D
			break
	if imported == null or imported.has_meta(&"upright_fixed"):
		return
	imported.set_meta(&"upright_fixed", true)
	var skeletons := imported.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var skel := skeletons[0] as Skeleton3D
	var head_idx := -1
	var foot_indices: Array[int] = []
	for i in skel.get_bone_count():
		var raw := skel.get_bone_name(i).to_lower()
		if raw.begins_with("eff") or raw.begins_with("loc") or raw.begins_with("end"):
			continue
		var parts := raw.split(" ", false)
		if parts.is_empty():
			continue
		var b := String(parts[-1])
		if b.contains("_") and b.get_slice("_", b.get_slice_count("_") - 1).is_valid_int():
			b = b.left(b.rfind("_"))
		b = b.replace("left_", "l").replace("right_", "r").replace("_", "")
		if b == "head" and head_idx < 0:
			head_idx = i
		elif b in ["lfoot", "rfoot", "foot"]:
			foot_indices.append(i)
	if head_idx < 0 or foot_indices.is_empty():
		return
	var skel_to_motion := motion.global_transform.affine_inverse() * skel.global_transform
	var head_pos := skel_to_motion * skel.get_bone_global_rest(head_idx).origin
	var foot_pos := Vector3.ZERO
	for fi in foot_indices:
		foot_pos += skel_to_motion * skel.get_bone_global_rest(fi).origin
	foot_pos /= float(foot_indices.size())
	var up_vec := head_pos - foot_pos
	# Detect Z-up GLBs (e.g., Squirtle kanto/7.glb) where Head->Foot runs along Z instead of Y.
	if absf(up_vec.z) > 0.04 and absf(up_vec.z) > absf(up_vec.y) * 1.6 and up_vec.y < absf(up_vec.z) * 0.25:
		imported.position = Vector3.ZERO
		imported.scale = Vector3.ONE
		imported.rotation = Vector3(-PI * 0.5 if up_vec.z > 0.0 else PI * 0.5, 0.0, 0.0)
		skel.reset_bone_poses()
		# Re-fit upright model cleanly inside Motion so feet sit at y = 0 and height = 1.0.
		var to_motion := motion.global_transform.affine_inverse()
		var b := AABB()
		var first := true
		for mesh: MeshInstance3D in Props.meshes(imported):
			if mesh.mesh == null:
				continue
			var mb := (to_motion * mesh.global_transform) * mesh.get_aabb()
			b = mb if first else b.merge(mb)
			first = false
		if not first and b.size.y > 0.001:
			var origin := b.get_center()
			origin.y = b.position.y
			var norm := 1.0 / b.size.y
			imported.position = (imported.position - origin) * norm
			imported.scale *= norm
		# Re-bind procedural idle motion in the newly upright Y-up frame.
		if motion.has_method("bind") and "_joints" in motion:
			motion._joints.clear()
			motion.bind(imported, bool(motion._winged), motion._profile)


func _select_safe_idle_animation() -> void:
	if not is_instance_valid(_model):
		return
	var players := _model.find_children("*", "AnimationPlayer", true, false)
	for node in players:
		var ap := node as AnimationPlayer
		if ap == null:
			continue
		var anims := ap.get_animation_list()
		if anims.is_empty():
			continue
		var best_preferred := ""
		var best_safe := ""
		for clip_name in anims:
			var lower := String(clip_name).to_lower()
			if lower == "reset":
				continue
			var unsafe := false
			for bad in UNSAFE_IDLE_TOKENS:
				if lower.contains(bad):
					unsafe = true
					break
			if unsafe:
				continue
			if best_safe.is_empty():
				best_safe = String(clip_name)
			for good in PREFERRED_IDLE_TOKENS:
				if lower.contains(good):
					best_preferred = String(clip_name)
					break
			if not best_preferred.is_empty():
				break
		var chosen := best_preferred if not best_preferred.is_empty() else best_safe
		if chosen.is_empty():
			ap.stop()
		else:
			var anim := ap.get_animation(chosen)
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR
			if ap.current_animation != chosen or not ap.is_playing():
				ap.play(chosen)


func _style_loaded_model() -> void:
	if not is_instance_valid(_model):
		return
	var is_charizard := _species == "Charizard"
	if _hero_lighting and is_charizard:
		# The title has a single moving tail light and its own cliff shadows.
		for node_name in ["ContactShadow", "FlameGlow"]:
			var duplicate := _model.get_node_or_null(node_name) as Node3D
			if duplicate != null:
				duplicate.hide()
		_tail_skeleton = _model.find_child("*Skeleton*", true, false) as Skeleton3D
		if _tail_skeleton != null:
			_tail_bone = _tail_skeleton.find_bone("TailA03_48")
	for mesh: MeshInstance3D in Props.meshes(_model):
		if mesh.mesh == null:
			continue
		var mname := mesh.name.to_lower()
		var aabb := mesh.get_aabb()
		var is_flame := is_charizard and (
			mname in ["object_10", "object_11", "object_3", "object_4"]
			or mname.contains("flame")
			or mname.contains("fire")
			or (aabb.get_center().z < -0.70 and aabb.size.x < 0.28 and aabb.size.y > 0.20)
		)
		if is_flame:
			Visual.apply_tail_flame(mesh)
		elif (studio_portrait or (full_body and not _edition.is_empty())) and not _hero_lighting:
			# Use continuous diffuse shading for the small studio portrait. Keep
			# special shaders (shiny palettes, ornaments and flames) intact.
			for surface in mesh.mesh.get_surface_count():
				var cel := mesh.get_active_material(surface) as ShaderMaterial
				if cel == null or cel.shader != Visual.CEL_SHADER or cel.has_meta("bind_expression") or cel.has_meta("shiny_variant") or cel.get_shader_parameter("atlas_edges") == true:
					continue
				var mat := StandardMaterial3D.new()
				mat.cull_mode = BaseMaterial3D.CULL_DISABLED
				mat.albedo_color = cel.get_shader_parameter("base_color")
				if cel.get_shader_parameter("use_tex"):
					mat.albedo_texture = cel.get_shader_parameter("albedo_tex")
					# The large portrait is supersampled, so retain full texture detail.
					if showcase or size.x >= 240.0:
						mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
					mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					mat.alpha_scissor_threshold = 0.45
				mat.roughness = float(cel.get_shader_parameter("roughness_val"))
				var metal = cel.get_shader_parameter("metallic_val")
				mat.metallic = float(metal) if metal != null else 0.0
				var eye: bool = cel.get_shader_parameter("is_eye") == true
				mat.metallic_specular = 0.62 if eye else 0.28
				if full_body and not _edition.is_empty():
					if _edition == "mew_v":
						mat.cull_mode = BaseMaterial3D.CULL_BACK
						if mat.albedo_texture and "Iris1" in mat.albedo_texture.resource_path:
							mat.uv1_offset.y = 0.105
							mat.alpha_scissor_threshold = 0.65
						mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
					if "tailskin" in mname:
						mesh.lod_bias = 128.0
						# Render the thin lightning tip as a continuous double-sided fin.
						var arrays := mesh.mesh.surface_get_arrays(surface)
						var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
						for j in points.size():
							points[j].x *= 1.0 - smoothstep(0.65,0.96,points[j].y)
						arrays[Mesh.ARRAY_VERTEX] = points
						var fin := ArrayMesh.new()
						fin.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
						mesh.mesh = fin
						mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
					if _edition == "fossil" and surface == 2:
						mat.emission_enabled = true
						mat.emission = Color("#15456b")
					mat.metallic_specular = 0.08
					mat.roughness = 0.65
				elif showcase:
					# Eye atlases also cover the surrounding cheek. Diffuse
					# the moving glint so it never masks the painted pupil.
					if eye:
						mat.roughness = 0.35
						mat.metallic_specular = 0.52
					elif mat.metallic < 0.1:
						mat.metallic_specular = 0.20
				if cel.has_meta("face_tile"):
					# Eye paint often includes skin. Avoid putting the specular
					# highlight on an entire rectangular patch of cheek.
					mat.roughness = .609
					mat.metallic_specular = .29
					_model.expression.studio(cel,mat)
				mesh.set_surface_override_material(surface, mat)
		elif _hero_lighting:
			for surface in mesh.mesh.get_surface_count():
				var sm := mesh.get_surface_override_material(surface) as ShaderMaterial
				if sm == null:
					sm = mesh.get_active_material(surface) as ShaderMaterial
				if sm == null:
					continue
				var is_eye: bool = (sm.get_shader_parameter("is_eye") == true)
				sm.set_shader_parameter("shadow_tint", Color("#988bb2"))
				sm.set_shader_parameter("rim_color", Color("#FFB347"))
				sm.set_shader_parameter("rim_strength", 0.15 if is_eye else 0.36)


func _fit_camera() -> void:
	if not is_instance_valid(_model):
		return
	var camera := _stage.get_node("PreviewCamera") as Camera3D
	var bounds := _bounds
	if full_body:
		# The skin's mesh bounds can describe a T-pose or bind-space geometry.
		bounds = AABB(Vector3(-0.52, -0.06, -0.36), Vector3(1.04, 1.14, 0.72))
	if _hero_lighting and _pedestal != null and bounds.size.length() > 0.01:
		# Visual normalizes the rig to one unit. Fit the full idle wing and
		# tail sweep independently of the large cliff below the viewport.
		_pedestal.position = Vector3(-0.16, -0.004, 0.18)
		_pedestal.scale = Vector3(0.49, 0.64, 0.55)
		var hero_aspect := float(_stage.size.x) / maxf(_stage.size.y, 1.0)
		camera.size = maxf(1.67, 1.86 / maxf(hero_aspect, 0.01))
		var focus := Vector3(0.065, camera.size * 0.203, 0.0)
		camera.look_at_from_position(focus + Vector3(0, 0.44, 4.0), focus)
		return
	var center := bounds.get_center()
	if _edition == "mew_v" and full_body:
		center += _model.global_basis.z * 0.24
	var radius := maxf(bounds.size.length(), 0.3)
	var view := Vector3(0.0, 0.36, 2.5) if studio_portrait else Vector3(0.8, 0.55, 2.5)
	if showcase:
		# Fit the single shadow map around the rig, including idle sway.
		camera.near = radius * 1.3
		camera.far = radius * 4.0
		_key_light.directional_shadow_max_distance = camera.far
	camera.look_at_from_position(center + view * radius, center)
	var right := camera.global_basis.x.abs()
	var up := camera.global_basis.y.abs()
	var aspect := float(_stage.size.x) / maxf(_stage.size.y, 1.0)
	var width := right.dot(bounds.size)
	var height := up.dot(bounds.size)
	camera.size = maxf(maxf(height, width / maxf(aspect, 0.01)) * 1.14, 0.25)
	if _edition == "prism" and full_body:
		camera.size = maxf(1.56,1.82/maxf(aspect,0.01))
		if _species in ["Flareon","Jolteon","Dragonite","Vulpix","Lapras"]:
			var focus := Vector3(0,0.44,0)
			camera.look_at_from_position(focus+Vector3(0.8,0.32,2.5)*radius,focus)
			if _species == "Vulpix":
				_fill_light.light_energy = 0.85
		if _species=="Mewtwo":
			camera.position += _model.global_basis.z*0.27
	if _edition == "mew_v" and full_body:
		camera.size = maxf(1.85, 2.48 / maxf(aspect,0.01))
	if studio_portrait:
		# Keep the feet on the turntable as the view changes aspect ratio.
		camera.size = maxf(maxf(height * 1.15, width * 1.39 / maxf(aspect, 0.01)), 0.25)
		# Leave room for idle sway on tall party cards.
		camera.position.y = (0.0 if full_body else bounds.position.y) + camera.size * 0.34 / up.y + view.y * radius


func _portrait_bounds() -> AABB:
	var bounds := AABB()
	var has_vertices := false
	for mesh: MeshInstance3D in Props.meshes(_model):
		if studio_portrait and mesh.name == &"ContactShadow":
			continue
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
