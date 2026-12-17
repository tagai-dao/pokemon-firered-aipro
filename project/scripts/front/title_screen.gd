extends Control


const FireRedLogo := preload("res://scripts/front/firered_logo.gd")
const ModelPreview := preload("res://scripts/ui/pokemon_model_preview.gd")
const SUNSET_SHADER := preload("res://shaders/title_sunset.gdshader")
const ROCK_GLB_PATH := "res://assets/models/title_rock.glb"

const SUNSET_CLOUDS_SHADER_CODE := """
shader_type canvas_item;

uniform float time_sec = 0.0;
uniform vec2 resolution = vec2(1280.0, 720.0);
uniform vec2 sun_center = vec2(0.795, 0.60);

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.53);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.52;
	for (int i = 0; i < 4; i++) {
		v += amp * vnoise(p);
		p = p * 2.04 + vec2(13.7, 29.3);
		amp *= 0.48;
	}
	return v;
}

float ign(vec2 px) {
	return fract(52.9829189 * fract(dot(px, vec2(0.06711056, 0.00583715))));
}

void fragment() {
	vec2 uv = UV;
	float aspect = resolution.x / max(resolution.y, 1.0);
	vec2 sun_d = (uv - sun_center) * vec2(aspect, 1.0);
	float sun_glow = exp(-dot(sun_d, sun_d) / 0.42);

	// Upper-center and upper-right painterly stratocumulus sunset cloud bank
	float drift_hi = time_sec * 0.0075;
	float drift_lo = time_sec * 0.0115;

	// Band 1: sweeping high twilight clouds across upper sky
	vec2 p1 = vec2(uv.x * 2.85 - drift_hi, uv.y * 6.8);
	float d1 = fbm(p1) * 0.68 + fbm(p1 * 1.9 + vec2(3.1, -1.4)) * 0.32;
	float d1_up = fbm(p1 + vec2(0.0, -0.18)) * 0.68 + fbm((p1 + vec2(0.0, -0.18)) * 1.9 + vec2(3.1, -1.4)) * 0.32;
	float m1_y = smoothstep(0.04, 0.17, uv.y) * (1.0 - smoothstep(0.32, 0.47, uv.y));
	float m1_x = smoothstep(0.10, 0.44, uv.x);
	float c1 = smoothstep(0.47, 0.75, d1) * m1_y * (0.48 + 0.52 * m1_x);

	// Band 2: sunlit mid-horizon cloud streaks glowing warmly behind Charizard
	vec2 p2 = vec2(uv.x * 3.6 - drift_lo + 4.7, uv.y * 9.2 + 1.3);
	float d2 = fbm(p2) * 0.64 + fbm(p2 * 2.1 + vec2(-2.4, 1.9)) * 0.36;
	float d2_up = fbm(p2 + vec2(0.0, -0.22)) * 0.64 + fbm((p2 + vec2(0.0, -0.22)) * 2.1 + vec2(-2.4, 1.9)) * 0.36;
	float m2_y = smoothstep(0.24, 0.37, uv.y) * (1.0 - smoothstep(0.50, 0.65, uv.y));
	float m2_x = smoothstep(0.18, 0.52, uv.x);
	float c2 = smoothstep(0.49, 0.77, d2) * m2_y * (0.42 + 0.58 * m2_x);

	// Painterly backlit shading: #6B3A5E twilight tops, #FF9C66 lit undersides
	vec3 col_top = vec3(0.420, 0.227, 0.369);     // #6B3A5E twilight plum top
	vec3 col_mid = vec3(0.745, 0.355, 0.410);     // Warm rose-coral mid cloud
	vec3 col_under = vec3(1.000, 0.612, 0.400);   // #FF9C66 backlit apricot underside
	vec3 col_rim = vec3(1.000, 0.800, 0.500);     // Golden rim near sun

	// Positive when density is thicker above -> we are on the bright lit underside
	float under1 = clamp((d1_up - d1) * 3.4 + 0.46 + (uv.y - 0.14) * 1.15, 0.0, 1.0);
	vec3 rgb1 = mix(col_top, col_mid, smoothstep(0.18, 0.62, under1));
	rgb1 = mix(rgb1, col_under, smoothstep(0.48, 0.92, under1) * (0.58 + 0.42 * sun_glow));
	rgb1 = mix(rgb1, col_rim, smoothstep(0.65, 1.0, under1) * sun_glow * 0.55);

	float under2 = clamp((d2_up - d2) * 3.2 + 0.58 + (uv.y - 0.30) * 1.25, 0.0, 1.0);
	vec3 rgb2 = mix(col_top, col_mid, smoothstep(0.15, 0.55, under2));
	rgb2 = mix(rgb2, col_under, smoothstep(0.42, 0.88, under2) * (0.72 + 0.28 * sun_glow));
	rgb2 = mix(rgb2, col_rim, smoothstep(0.60, 1.0, under2) * sun_glow * 0.65);

	float a1 = c1 * 0.52;
	float a2 = c2 * 0.56;
	float alpha = clamp(a1 + a2 * (1.0 - a1), 0.0, 0.72);
	vec3 final_col = (rgb1 * a1 + rgb2 * a2 * (1.0 - a1)) / max(alpha, 0.001);

	// Subtle IGN dither to prevent banding
	float dither = (ign(FRAGCOORD.xy) + ign(FRAGCOORD.xy + vec2(17.0, 31.0)) - 1.0) * (0.55 / 255.0);
	final_col = clamp(final_col + vec3(dither), 0.0, 1.0);

	COLOR = vec4(final_col, alpha);
}
"""

const MON_SIZE := Vector2(620, 640)
const MON_RIGHT := 0.0
const MON_TOP := 80.0

const LOGO_TITLE_POS := Vector2(72, 68)
const LOGO_MENU_POS := Vector2(48, 16)
const LOGO_MENU_SCALE := Vector2(0.70, 0.70)

var _logo: Control
var _game_name: Label
var _emblem: Control
var _press: Label
var _mon: Control
var _sky_mat: ShaderMaterial
var _cloud_mat: ShaderMaterial
var _vista: Control
var _tail_spill_light: OmniLight3D
var _logo_tw: Tween
var _t := 0.0
var _press_on := false
var _menu_mode := false


static func _make_spark_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 0.75, 1.0])
	g.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 0.96, 0.88, 0.72),
		Color(1.0, 0.85, 0.65, 0.18),
		Color(1.0, 0.80, 0.55, 0.0),
	])
	var gt := GradientTexture2D.new()
	gt.width = 16
	gt.height = 16
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	gt.gradient = g
	return gt


static func _make_add_material() -> CanvasItemMaterial:
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return mat


func _init() -> void :
	theme = UiKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var sky := ColorRect.new()
	sky.color = Color.WHITE
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = SUNSET_SHADER
	_sky_mat.set_shader_parameter("resolution", Vector2(1280.0, 720.0))
	_sky_mat.set_shader_parameter("sun_center", Vector2(0.795, 0.60))
	sky.material = _sky_mat
	add_child(sky)

	var clouds := ColorRect.new()
	clouds.color = Color.WHITE
	clouds.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clouds.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cloud_shader := Shader.new()
	cloud_shader.code = SUNSET_CLOUDS_SHADER_CODE
	_cloud_mat = ShaderMaterial.new()
	_cloud_mat.shader = cloud_shader
	_cloud_mat.set_shader_parameter("resolution", Vector2(1280.0, 720.0))
	_cloud_mat.set_shader_parameter("sun_center", Vector2(0.795, 0.60))
	clouds.material = _cloud_mat
	add_child(clouds)

	_vista = Control.new()
	_vista.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vista.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vista.draw.connect(_draw_vista)
	add_child(_vista)

	var spark_tex := _make_spark_texture()
	var add_mat := _make_add_material()

	var embers := CPUParticles2D.new()
	embers.position = Vector2(640, 750)
	embers.amount = 64
	embers.lifetime = 7.5
	embers.preprocess = 7.5
	embers.texture = spark_tex
	embers.material = add_mat
	embers.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	embers.emission_rect_extents = Vector2(700, 18)
	embers.direction = Vector2(0.18, -1)
	embers.spread = 22.0
	embers.gravity = Vector2(0, -10)
	embers.initial_velocity_min = 24.0
	embers.initial_velocity_max = 62.0
	embers.scale_amount_min = 0.28
	embers.scale_amount_max = 0.82
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	ramp.colors = PackedColorArray([
		Color(1.0, 0.90, 0.55, 0.0),
		Color(1.0, 0.74, 0.34, 0.85),
		Color(1.0, 0.38, 0.14, 0.0),
	])
	embers.color_ramp = ramp
	add_child(embers)

	_mon = ModelPreview.new()
	_mon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mon.set_hero_lighting(true)
	add_child(_mon)
	_mon.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_mon.offset_left = -MON_RIGHT - MON_SIZE.x
	_mon.offset_right = -MON_RIGHT
	_mon.offset_top = MON_TOP
	_mon.offset_bottom = MON_TOP + MON_SIZE.y

	_logo = FireRedLogo.new(true)
	_logo.position = LOGO_TITLE_POS
	_logo.size = Vector2(624, 252)
	_logo.modulate.a = 0.0
	add_child(_logo)
	_game_name = Label.new()
	_game_name.text = "K A N T O    •    3 D"
	_game_name.position = Vector2(0, 248)
	_game_name.size = Vector2(624, 38)
	_game_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_game_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_game_name.add_theme_font_size_override("font_size", 22)
	_game_name.add_theme_color_override("font_color", Color(1.0, 0.96, 0.88, 0.92))
	_game_name.add_theme_color_override("font_shadow_color", Color(0.08, 0.04, 0.12, 0.65))
	_game_name.add_theme_constant_override("shadow_offset_x", 0)
	_game_name.add_theme_constant_override("shadow_offset_y", 2)
	_logo.add_child(_game_name)

	_emblem = FireRedLogo.new()
	add_child(_emblem)
	_emblem.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_emblem.offset_left = -206
	_emblem.offset_right = -30
	_emblem.offset_top = 22
	_emblem.offset_bottom = 198
	_emblem.hide()

	_press = Label.new()
	_press.theme_type_variation = "HeaderLabel"
	_press.add_theme_color_override("font_color", UiKit.PAPER)
	_press.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	_press.add_theme_constant_override("shadow_offset_y", 2)
	_press.position = Vector2(244, 490)
	_press.size = Vector2(280, 62)
	_press.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_press.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var pill := StyleBoxFlat.new()
	pill.bg_color = Color(0.12, 0.065, 0.16, 0.78)
	pill.border_color = Color(1.0, 0.8, 0.53, 0.88)
	pill.set_border_width_all(2)
	pill.set_corner_radius_all(31)
	pill.shadow_size = 8
	pill.shadow_color = Color(0.13, 0.045, 0.1, 0.32)
	_press.add_theme_stylebox_override("normal", pill)
	_press.visible = false
	add_child(_press)


func _ready() -> void :
	_mon.show_model("Charizard")
	if _mon._preview != null:
		var mist := ShaderMaterial.new()
		mist.shader = preload("res://shaders/title_cliff_edge.gdshader")
		_mon._preview.material = mist
	_install_sculpted_rock_pedestal()
	_refresh_press()
	_sync_sky_layout()
	_soften_version_watermark()
	call_deferred("_install_soft_footer_scrim")
	resized.connect(_sync_sky_layout)
	Controls.on_device_changed(_refresh_press)


static func _load_title_rock() -> Node3D:
	if ResourceLoader.exists(ROCK_GLB_PATH):
		var packed := ResourceLoader.load(ROCK_GLB_PATH) as PackedScene
		if packed != null:
			var inst := packed.instantiate()
			if inst is Node3D:
				return inst as Node3D
	var abs_path := ProjectSettings.globalize_path(ROCK_GLB_PATH)
	if FileAccess.file_exists(abs_path):
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(abs_path, state) == OK:
			var scene := doc.generate_scene(state)
			if scene is Node3D:
				return scene as Node3D
	return null


static func _configure_rock_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.layers |= 1 << 8
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(s)
				if mat is StandardMaterial3D:
					var sm := mat.duplicate() as StandardMaterial3D
					# The baked basalt already carries its dark tones. Multiplying it
					# by the rock's dark vertex tint crushes the texture in WebGL.
					sm.vertex_color_use_as_albedo = false
					sm.albedo_color = Color("#9A7988")
					sm.roughness = maxf(sm.roughness, 0.82)
					sm.metallic = minf(sm.metallic, 0.04)
					if not sm.emission_enabled:
						sm.emission_enabled = true
						sm.emission = Color("#593249")
						sm.emission_energy_multiplier = 0.32
					mi.set_surface_override_material(s, sm)
	for child in node.get_children():
		_configure_rock_materials(child)


static func _make_contact_shadow_material(peak_alpha: float) -> StandardMaterial3D:
	var shadow_grad := Gradient.new()
	shadow_grad.offsets = PackedFloat32Array([0.0, 0.38, 0.72, 1.0])
	shadow_grad.colors = PackedColorArray([
		Color(0.03, 0.015, 0.05, peak_alpha),
		Color(0.03, 0.015, 0.05, peak_alpha * 0.86),
		Color(0.04, 0.02, 0.06, peak_alpha * 0.34),
		Color(0.04, 0.02, 0.06, 0.0),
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
	shadow_mat.render_priority = 2
	return shadow_mat


func _install_sculpted_rock_pedestal() -> void:
	if _mon == null or _mon._pedestal == null:
		return
	var rock := _load_title_rock()
	if rock == null:
		return
	rock.name = "SculptedBasaltCliff"
	_configure_rock_materials(rock)
	var pedestal: Node3D = _mon._pedestal
	for child in pedestal.get_children():
		if child.name != "ContactShadow":
			child.queue_free()
	var sunset := DirectionalLight3D.new()
	sunset.rotation_degrees = Vector3(-38, 32, 0)
	sunset.light_color = Color("#ffb778")
	sunset.light_energy = 1.55
	sunset.light_cull_mask = 1 << 8
	pedestal.add_child(sunset)
	pedestal.add_child(rock)
	pedestal.move_child(rock, 0)

	# Deepen & tighten grounded contact shadows directly beneath Charizard's claws
	var main_shadow := pedestal.get_node_or_null("ContactShadow") as MeshInstance3D
	if main_shadow != null:
		var q := QuadMesh.new()
		q.size = Vector2(1.58, 1.26)
		main_shadow.mesh = q
		main_shadow.material_override = _make_contact_shadow_material(0.72)
		main_shadow.position = Vector3(0.0, 0.026, 0.04)

	var claw_mat := _make_contact_shadow_material(0.68)
	for claw_spec in [
		["ClawShadowL", Vector3(-0.28, 0.028, 0.07), Vector2(0.58, 0.48)],
		["ClawShadowR", Vector3(0.28, 0.028, 0.05), Vector2(0.58, 0.48)],
	]:
		var cmi := MeshInstance3D.new()
		cmi.name = claw_spec[0]
		var cq := QuadMesh.new()
		cq.size = claw_spec[2]
		cmi.mesh = cq
		cmi.material_override = claw_mat
		cmi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		cmi.position = claw_spec[1]
		pedestal.add_child(cmi)

	# Enhance warm orange firelight spill from Charizard's tail flame onto tail and rock ledge
	_tail_spill_light = OmniLight3D.new()
	_tail_spill_light.name = "TailRockSpillLight"
	_tail_spill_light.light_cull_mask = 1 << 8
	_tail_spill_light.light_color = Color("#FF6E1A")
	_tail_spill_light.light_energy = 3.2
	_tail_spill_light.omni_range = 3.8
	_tail_spill_light.omni_attenuation = 1.05
	_tail_spill_light.position = Vector3(0.76, 0.44, -0.34)
	pedestal.add_child(_tail_spill_light)


func _install_soft_footer_scrim() -> void:
	var parent_node := get_parent()
	if parent_node == null:
		return
	var footer := parent_node.get("_footer_bar") as Control
	if footer == null or footer.get_node_or_null("SoftFooterScrim") != null:
		return
	# Hide hard opaque footer drawing while keeping visibility sync with PkHintBar intact
	footer.self_modulate = Color(1.0, 1.0, 1.0, 0.0)
	footer.offset_top = -96.0
	footer.offset_bottom = 0.0
	var scrim := Control.new()
	scrim.name = "SoftFooterScrim"
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scrim.draw.connect(func() -> void:
		var w := scrim.size.x
		var h := scrim.size.y
		if w <= 0.0 or h <= 0.0:
			return
		var mid_y := h * 0.52
		var c_top := Color(0.06, 0.04, 0.09, 0.0)
		var c_mid := Color(0.06, 0.04, 0.09, 0.34)
		var c_bot := Color(0.06, 0.04, 0.09, 0.78)
		scrim.draw_polygon(
			PackedVector2Array([Vector2(0.0, 0.0), Vector2(w, 0.0), Vector2(w, mid_y), Vector2(0.0, mid_y)]),
			PackedColorArray([c_top, c_top, c_mid, c_mid])
		)
		scrim.draw_polygon(
			PackedVector2Array([Vector2(0.0, mid_y), Vector2(w, mid_y), Vector2(w, h), Vector2(0.0, h)]),
			PackedColorArray([c_mid, c_mid, c_bot, c_bot])
		)
	)
	footer.add_child(scrim)


func _soften_version_watermark() -> void:
	var dbg := get_node_or_null("/root/Debug")
	if dbg == null:
		return
	for child in dbg.get_children():
		if child is CanvasLayer and child.layer == 100:
			for node in child.get_children():
				if node is Label and node.text.begins_with("v"):
					node.add_theme_color_override("font_color", Color(0.94, 0.91, 0.86, 0.40))
					node.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.22))


func _exit_tree() -> void :
	Controls.off_device_changed(_refresh_press)


func _sync_sky_layout() -> void:
	if size.x > 0.0 and size.y > 0.0:
		if _sky_mat != null:
			_sky_mat.set_shader_parameter("resolution", size)
		if _cloud_mat != null:
			_cloud_mat.set_shader_parameter("resolution", size)
	if _vista != null:
		_vista.queue_redraw()
	if _mon != null:
		_mon.offset_top = maxf(0.0, size.y - MON_SIZE.y)
		_mon.offset_bottom = size.y


func _refresh_press(_device: String = "") -> void :
	_press.text = "TAP TO START" if Controls.device() == "touch"\
	else tr("PRESS %s") % Controls.key_label("pk_ok")


func play_intro() -> void :
	_menu_mode = false
	_logo.position = LOGO_TITLE_POS
	_logo.pivot_offset = _logo.size * 0.5
	_logo.scale = Vector2(1.3, 1.3)
	_game_name.modulate.a = 1.0
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_logo_tw = tw
	tw.tween_property(_logo, "modulate:a", 1.0, 0.25)
	tw.tween_property(_logo, "scale", Vector2.ONE, 0.35)
	await tw.finished
	if _menu_mode:
		return
	_logo.pivot_offset = Vector2.ZERO
	UiKit.sfx("menu_open")
	show_press_start(true)


func show_instant() -> void :
	_logo.pivot_offset = Vector2.ZERO
	_logo.position = LOGO_TITLE_POS
	_logo.modulate.a = 1.0
	_logo.scale = Vector2.ONE
	_game_name.modulate.a = 1.0
	show_press_start(false)


func show_menu_brand() -> void:
	_emblem.hide()
	_logo.modulate.a = 1.0
	show_press_start(false)
	_menu_mode = true
	_animate_logo_layout(true)


func show_press_start(on: bool) -> void :
	if on:
		_emblem.hide()
		if _menu_mode:
			_menu_mode = false
			_animate_logo_layout(false)
	_press_on = on
	_press.visible = on


func _animate_logo_layout(compact: bool) -> void:
	if _logo_tw != null and _logo_tw.is_valid():
		_logo_tw.kill()
	_logo.pivot_offset = Vector2.ZERO
	var target_pos := LOGO_MENU_POS if compact else LOGO_TITLE_POS
	var target_scale := LOGO_MENU_SCALE if compact else Vector2.ONE
	var target_name_a := 0.0 if compact else 1.0
	_logo_tw = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_mon.pivot_offset = Vector2(_mon.size.x, _mon.size.y * 0.68)
	_logo_tw.tween_property(_mon, "scale", Vector2.ONE * (0.79 if compact else 1.0), 0.26)
	_logo_tw.tween_property(_logo, "position", target_pos, 0.26)
	_logo_tw.tween_property(_logo, "scale", target_scale, 0.26)
	_logo_tw.tween_property(_game_name, "modulate:a", target_name_a, 0.18)


func _process(delta: float) -> void :
	_t += delta
	if _press_on:
		_press.modulate.a = 0.92 + 0.08 * cos(_t * 3.25)
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("time_sec", _t)
	if _cloud_mat != null:
		_cloud_mat.set_shader_parameter("time_sec", _t)
	if is_instance_valid(_tail_spill_light):
		_tail_spill_light.light_energy = 3.2 + sin(_t * 8.1) * 0.45 + cos(_t * 14.7) * 0.25


func _draw_ridge_band(pts: PackedVector2Array, top_col: Color, bot_col: Color) -> void:
	var cols := PackedColorArray()
	var bottom_y := pts[0].y
	var min_y := bottom_y
	for p in pts:
		min_y = minf(min_y, p.y)
	var span := maxf(bottom_y - min_y, 1.0)
	for p in pts:
		var t := clampf((p.y - min_y) / span, 0.0, 1.0)
		cols.append(top_col.lerp(bot_col, t))
	_vista.draw_polygon(pts, cols)


func _draw_vista() -> void:
	var w := size.x if size.x > 0.0 else 1280.0
	var h := size.y if size.y > 0.0 else 720.0

	# Ultra-distant atmospheric horizon peaks barely emerging through warm golden-coral mist
	var horizon_pts := PackedVector2Array([
		Vector2(0, h),
		Vector2(0, h * 0.725),
		Vector2(w * 0.08, h * 0.695),
		Vector2(w * 0.16, h * 0.668),
		Vector2(w * 0.24, h * 0.702),
		Vector2(w * 0.34, h * 0.662),
		Vector2(w * 0.43, h * 0.646),
		Vector2(w * 0.52, h * 0.688),
		Vector2(w * 0.62, h * 0.654),
		Vector2(w * 0.71, h * 0.638),
		Vector2(w * 0.80, h * 0.674),
		Vector2(w * 0.88, h * 0.648),
		Vector2(w * 0.95, h * 0.665),
		Vector2(w, h * 0.682),
		Vector2(w, h),
	])
	_draw_ridge_band(horizon_pts, Color(0.76, 0.38, 0.39, 0.22), Color(0.96, 0.60, 0.38, 0.05))

	# Upper golden-peach atmospheric haze veil softening distant peaks
	_vista.draw_polygon(
		PackedVector2Array([Vector2(0, h * 0.60), Vector2(w, h * 0.60), Vector2(w, h * 0.75), Vector2(0, h * 0.75)]),
		PackedColorArray([Color(1.0, 0.68, 0.42, 0.0), Color(1.0, 0.68, 0.42, 0.0), Color(1.0, 0.66, 0.40, 0.18), Color(1.0, 0.66, 0.40, 0.14)])
	)

	# Far misty Kanto mountain silhouettes dissolving into warm sunset haze
	var far_pts := PackedVector2Array([
		Vector2(0, h),
		Vector2(0, h * 0.78),
		Vector2(w * 0.06, h * 0.755),
		Vector2(w * 0.12, h * 0.715),
		Vector2(w * 0.18, h * 0.735),
		Vector2(w * 0.25, h * 0.750),
		Vector2(w * 0.32, h * 0.700),
		Vector2(w * 0.38, h * 0.678),
		Vector2(w * 0.45, h * 0.718),
		Vector2(w * 0.53, h * 0.742),
		Vector2(w * 0.60, h * 0.712),
		Vector2(w * 0.67, h * 0.692),
		Vector2(w * 0.74, h * 0.722),
		Vector2(w * 0.82, h * 0.730),
		Vector2(w * 0.89, h * 0.676),
		Vector2(w * 0.95, h * 0.694),
		Vector2(w, h * 0.720),
		Vector2(w, h),
	])
	_draw_ridge_band(far_pts, Color(0.54, 0.27, 0.37, 0.34), Color(0.84, 0.46, 0.36, 0.08))

	# Luminous warm horizon mist layer between far and near ranges (atmospheric perspective)
	var mist_top := h * 0.68
	var mist_mid := h * 0.79
	var mist_bot := h * 0.91
	_vista.draw_polygon(
		PackedVector2Array([Vector2(0, mist_top), Vector2(w, mist_top), Vector2(w, mist_mid), Vector2(0, mist_mid)]),
		PackedColorArray([Color(1.0, 0.64, 0.40, 0.0), Color(1.0, 0.68, 0.42, 0.0), Color(1.0, 0.66, 0.40, 0.24), Color(1.0, 0.60, 0.38, 0.18)])
	)
	_vista.draw_polygon(
		PackedVector2Array([Vector2(0, mist_mid), Vector2(w, mist_mid), Vector2(w, mist_bot), Vector2(0, mist_bot)]),
		PackedColorArray([Color(1.0, 0.60, 0.38, 0.18), Color(1.0, 0.66, 0.40, 0.24), Color(0.28, 0.13, 0.24, 0.0), Color(0.28, 0.13, 0.24, 0.0)])
	)

	# Nearer dusk ridge with soft twilight-mauve crest fading into deep foreground shadow
	var near_pts := PackedVector2Array([
		Vector2(0, h),
		Vector2(0, h * 0.865),
		Vector2(w * 0.05, h * 0.842),
		Vector2(w * 0.10, h * 0.818),
		Vector2(w * 0.16, h * 0.838),
		Vector2(w * 0.23, h * 0.852),
		Vector2(w * 0.29, h * 0.815),
		Vector2(w * 0.35, h * 0.794),
		Vector2(w * 0.42, h * 0.828),
		Vector2(w * 0.49, h * 0.845),
		Vector2(w * 0.56, h * 0.822),
		Vector2(w * 0.63, h * 0.808),
		Vector2(w * 0.70, h * 0.836),
		Vector2(w * 0.77, h * 0.850),
		Vector2(w * 0.84, h * 0.816),
		Vector2(w * 0.90, h * 0.802),
		Vector2(w * 0.96, h * 0.820),
		Vector2(w, h * 0.835),
		Vector2(w, h),
	])
	_draw_ridge_band(near_pts, Color(0.30, 0.15, 0.27, 0.52), Color(0.12, 0.07, 0.16, 0.80))

	# Subtle warm sunset rim highlight hugging the top silhouette of the nearer ridge
	var crest_pts := PackedVector2Array()
	for i in range(1, near_pts.size() - 1):
		crest_pts.append(near_pts[i])
	_vista.draw_polyline(crest_pts, Color(0.98, 0.58, 0.38, 0.20), 2.0, true)
