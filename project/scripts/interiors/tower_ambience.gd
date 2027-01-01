@tool
extends Node3D




@export var room_size: = Vector2(21.6, 18.0)

@export var spots: = PackedVector3Array()

@export var mote_color: = Color(0.8, 0.74, 1.0)

@export var soul_color: = Color(0.76, 0.88, 1.0)


@export var mist_color: = Color(0.72, 0.68, 0.95)

@export var lit_souls: = 4


@export var mist_clouds: = PackedVector3Array()

var _souls: Array[Node3D] = []
var _phases: Array[float] = []
var _base_y: Array[float] = []

const WILD_FRAME_PAD: = 2.0


func _ready() -> void :

	if not Engine.is_editor_hint():
		var battle: = get_node_or_null("/root/Battle")
		if battle != null:
			battle.wild_frame_pad = WILD_FRAME_PAD
	_build_motes()
	_build_memorials()
	_build_mist()


	var done: = false
	if not Engine.is_editor_hint():
		var game: = get_node_or_null("/root/Game")
		done = game != null and bool(game.flags.get("tower_6f_done", false))
	if not done:
		for i in mist_clouds.size():
			_build_mist_cloud(mist_clouds[i], i)
	_build_souls()


func _exit_tree() -> void :
	if Engine.is_editor_hint():
		return
	var battle: = get_node_or_null("/root/Battle")
	if battle != null:
		battle.wild_frame_pad = battle.FRAME_PAD


func _glow_texture() -> ImageTexture:


	var n: = 32
	var img: = Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c: = (n - 1) * 0.5
	for y in n:
		for x in n:
			var d: = clampf(Vector2(x - c, y - c).length() / c, 0.0, 1.0)
			var v: = pow(1.0 - d, 1.5)
			img.set_pixel(x, y, Color(v, v, v, v))
	return ImageTexture.create_from_image(img)


func _build_motes() -> void :
	var p: = GPUParticles3D.new()
	p.name = "Motes"
	p.amount = 160
	p.lifetime = 11.0
	p.preprocess = 11.0
	p.local_coords = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3( - room_size.x, -1, - room_size.y), Vector3(room_size.x * 2.0, 5, room_size.y * 2.0))
	var pm: = ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(room_size.x * 0.46, 1.35, room_size.y * 0.46)
	pm.gravity = Vector3(0, 0.012, 0)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.03
	pm.initial_velocity_max = 0.16
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.22
	pm.turbulence_noise_scale = 3.2
	pm.scale_min = 0.6
	pm.scale_max = 1.5
	var fade: = Curve.new()
	fade.add_point(Vector2(0.0, 0.0))
	fade.add_point(Vector2(0.2, 1.0))
	fade.add_point(Vector2(0.8, 1.0))
	fade.add_point(Vector2(1.0, 0.0))
	var ct: = CurveTexture.new()
	ct.curve = fade
	pm.alpha_curve = ct
	p.process_material = pm
	var q: = QuadMesh.new()
	q.size = Vector2(0.13, 0.13)
	var m: = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _glow_texture()
	m.albedo_color = Color(mote_color.r, mote_color.g, mote_color.b, 0.85)
	m.emission_enabled = true
	m.emission = mote_color
	m.emission_energy_multiplier = 2.0
	q.material = m
	p.draw_pass_1 = q
	p.position.y = 1.5
	add_child(p)


func _build_mist() -> void :
	var p: = GPUParticles3D.new()
	p.name = "GroundMist"
	p.amount = 96
	p.lifetime = 15.0
	p.preprocess = 15.0
	p.local_coords = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3( - room_size.x, -1, - room_size.y), Vector3(room_size.x * 2.0, 3, room_size.y * 2.0))
	var pm: = ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(room_size.x * 0.48, 0.08, room_size.y * 0.48)
	pm.gravity = Vector3(0, 0.004, 0)
	pm.direction = Vector3(1, 0, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.01
	pm.initial_velocity_max = 0.06
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.06
	pm.turbulence_noise_scale = 4.0
	pm.scale_min = 0.9
	pm.scale_max = 2.2
	p.process_material = pm
	var q: = QuadMesh.new()
	q.size = Vector2(3.2, 1.2)
	var m: = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _glow_texture()
	m.albedo_color = Color(mist_color.r, mist_color.g, mist_color.b, 0.105)
	m.no_depth_test = false
	q.material = m
	p.draw_pass_1 = q
	p.position.y = 0.18
	add_child(p)





func _build_mist_cloud(at: Vector3, index: int) -> void :
	var p: = GPUParticles3D.new()
	p.name = "TowerMist" if index == 0 else "TowerMist%d" % (index + 1)



	p.amount = 110
	p.lifetime = 12.0
	p.preprocess = 12.0
	p.local_coords = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-4, -1, -4), Vector3(8, 4, 8))
	var pm: = ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(2.0, 0.62, 1.5)
	pm.gravity = Vector3(0, 0.02, 0)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.02
	pm.initial_velocity_max = 0.09
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.16
	pm.turbulence_noise_scale = 3.0
	pm.scale_min = 0.65
	pm.scale_max = 1.35
	var fade: = Curve.new()
	fade.add_point(Vector2(0.0, 0.0))
	fade.add_point(Vector2(0.25, 1.0))
	fade.add_point(Vector2(0.75, 1.0))
	fade.add_point(Vector2(1.0, 0.0))
	var ct: = CurveTexture.new()
	ct.curve = fade
	pm.alpha_curve = ct
	p.process_material = pm
	var q: = QuadMesh.new()
	q.size = Vector2(0.95, 0.95)
	var m: = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _glow_texture()

	m.albedo_color = Color(0.8, 0.77, 1.0, 0.34)

	m.emission_enabled = true
	m.emission = Color(0.52, 0.45, 0.95)
	m.emission_energy_multiplier = 0.22
	m.no_depth_test = false
	q.material = m
	p.draw_pass_1 = q

	p.position = Vector3(at.x, 0.95, at.z)
	add_child(p)







var _marowak: Sprite3D = null
var _marowak_fx: Node3D = null


func mist_point() -> Vector3:
	return mist_clouds[0] if mist_clouds.size() > 0 else Vector3.ZERO


func _mist_nodes() -> Array:
	return find_children("TowerMist*", "GPUParticles3D", true, false)


func _make_marowak(at: Vector3) -> void :
	if _marowak != null and is_instance_valid(_marowak):
		return
	var s: = Sprite3D.new()
	s.name = "TowerMarowak"
	s.texture = load("res://scripts/pokemon_sprites.gd").icon_fitted("Marowak", 192)
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.shaded = true
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s.pixel_size = 1.15 / 192.0
	s.offset.y = 96.0
	s.position = Vector3(at.x, 0, at.z)
	s.modulate = Color(0.86, 0.8, 1.0, 0.0)
	add_child(s)
	_marowak = s
	load("res://scripts/aipro_model_visual.gd").attach(s, "Marowak", 1.15, false, true)
	_set_spirit_presence(0.0)


func _set_spirit_presence(amount: float) -> void:
	if is_instance_valid(_marowak):
		load("res://scripts/aipro_model_visual.gd").set_subject_opacity(amount, _marowak)



func _converge(at: Vector3) -> GPUParticles3D:
	var p: = GPUParticles3D.new()
	p.name = "TowerCondense"
	p.amount = 140
	p.lifetime = 1.4
	p.one_shot = true
	p.explosiveness = 0.0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 4, 6))
	var pm: = ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(2.2, 0.9, 1.8)
	pm.gravity = Vector3.ZERO
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.05
	pm.radial_accel_min = -2.2
	pm.radial_accel_max = -1.4
	pm.scale_min = 0.5
	pm.scale_max = 1.0
	var fade: = Curve.new()
	fade.add_point(Vector2(0.0, 0.0))
	fade.add_point(Vector2(0.15, 1.0))
	fade.add_point(Vector2(0.85, 1.0))
	fade.add_point(Vector2(1.0, 0.0))
	var ct: = CurveTexture.new()
	ct.curve = fade
	pm.alpha_curve = ct
	p.process_material = pm
	var q: = QuadMesh.new()
	q.size = Vector2(0.7, 0.7)
	var m: = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _glow_texture()
	m.albedo_color = Color(0.82, 0.79, 1.0, 0.5)
	q.material = m
	p.draw_pass_1 = q
	p.position = Vector3(at.x, 0.95, at.z)
	add_child(p)
	p.emitting = true
	return p



func condense() -> void :
	var at: = mist_point()
	_make_marowak(at)
	var fx: = _converge(at)
	_marowak_fx = fx
	for p in _mist_nodes():
		var tw: = create_tween()
		tw.tween_property(p, "amount_ratio", 0.0, 1.2)
	var tw2: = create_tween()
	tw2.tween_method(_set_spirit_presence, 0.0, 1.0, 1.5)
	await tw2.finished
	for p in _mist_nodes():
		p.emitting = false
		p.visible = false



func hide_marowak() -> void :
	if _marowak != null and is_instance_valid(_marowak):
		_marowak.visible = false
	if _marowak_fx != null and is_instance_valid(_marowak_fx):
		_marowak_fx.queue_free()
		_marowak_fx = null



func show_marowak() -> void :
	if _marowak != null and is_instance_valid(_marowak):
		_marowak.visible = true
		_set_spirit_presence(1.0)



func reform_mist() -> void :
	if _marowak != null and is_instance_valid(_marowak):
		_marowak.queue_free()
		_marowak = null
	for p in _mist_nodes():
		p.visible = true
		p.emitting = true
		var tw: = create_tween()
		tw.tween_property(p, "amount_ratio", 1.0, 0.8)



func disperse() -> void :
	var at: = mist_point()
	if _marowak != null and is_instance_valid(_marowak):
		var tw: = create_tween()
		tw.tween_method(_set_spirit_presence, _marowak.modulate.a, 0.0, 0.7)
		await tw.finished

	for i in 3:
		var fx: = _converge(at + Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.6, 0.6)))
		var pm: = fx.process_material as ParticleProcessMaterial
		pm.radial_accel_min = 1.0
		pm.radial_accel_max = 2.2
		pm.emission_box_extents = Vector3(0.4, 0.3, 0.4)
		fx.restart()
	if _marowak != null and is_instance_valid(_marowak):
		_marowak.queue_free()
		_marowak = null
	for p in _mist_nodes():
		p.queue_free()
	await get_tree().create_timer(0.6).timeout


func _build_souls() -> void :
	var count: = mini(spots.size(), 8)
	for i in count:
		var root: = Node3D.new()
		root.name = "Soul%d" % i
		root.position = Vector3(spots[i].x, 0.0, spots[i].z)
		var orb: = MeshInstance3D.new()
		var sm: = SphereMesh.new()
		sm.radius = 0.095
		sm.height = 0.19
		orb.mesh = sm
		var mat: = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = soul_color
		mat.emission_enabled = true
		mat.emission = soul_color
		mat.emission_energy_multiplier = 3.2
		orb.material_override = mat
		orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(orb)
		var halo: = MeshInstance3D.new()
		var hq: = QuadMesh.new()
		hq.size = Vector2(0.62, 0.62)
		halo.mesh = hq
		var hm: = StandardMaterial3D.new()
		hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		hm.albedo_texture = _glow_texture()
		hm.albedo_color = Color(soul_color.r, soul_color.g, soul_color.b, 0.42)
		hm.no_depth_test = false
		halo.material_override = hm
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(halo)
		if i < lit_souls:
			var light: = OmniLight3D.new()
			light.light_color = soul_color
			light.light_energy = 0.95
			light.omni_range = 3.8
			light.shadow_enabled = false
			root.add_child(light)
		add_child(root)
		_souls.append(root)
		_phases.append(float(i) * 1.7)
		_base_y.append(0.62 + float(i % 4) * 0.25)


func _process(_delta: float) -> void :
	var t: = Time.get_ticks_msec() * 0.001
	for i in _souls.size():
		if is_instance_valid(_souls[i]):
			_souls[i].position.y = _base_y[i] + sin(t * 0.9 + _phases[i]) * 0.12


# Combine the stone moulding and brass inlay into one shared draw surface.
func _memorial_trim(offering: int) -> ArrayMesh:
	var parts := [
		[Vector3(0, 0.80, 0), Vector3(0.45, 0.052, 0.19), Color("b7b4c6")],
		[Vector3(0, 0.75, 0), Vector3(0.42, 0.048, 0.158), Color("524f68")],
		[Vector3(0, 0.11, 0), Vector3(0.49, 0.046, 0.20), Color("858395")],
		[Vector3(0, 0.60, 0.075), Vector3(0.077, 0.077, 0.019), Color("e3c184")],
		[Vector3(0, 0.423, 0.085), Vector3(0.144, 0.016, 0.012), Color("615671")],
		[Vector3(0, 0.365, 0.085), Vector3(0.091, 0.014, 0.012), Color("615671")],
	]
	if offering == 1:
		parts.append_array([
			[Vector3(-0.17, 0.06, 0.18), Vector3(0.115, 0.12, 0.10), Color("bd8561")],
			[Vector3(-0.17, 0.15, 0.18), Vector3(0.155, 0.075, 0.095), Color("619877")],
			[Vector3(-0.12, 0.22, 0.17), Vector3(0.089, 0.09, 0.088), Color("fff5cb")],
			[Vector3(-0.205, 0.20, 0.19), Vector3(0.10, 0.086, 0.091), Color("f391ae")],
			[Vector3(-0.18, 0.245, 0.145), Vector3(0.079, 0.075, 0.069), Color("ffc2d9")],
		])
	elif offering == 2:
		parts.append_array([
			[Vector3(0.16, 0.025, 0.18), Vector3(0.14, 0.05, 0.12), Color("b68850")],
			[Vector3(0.16, 0.103, 0.18), Vector3(0.078, 0.115, 0.078), Color("ffe2ad")],
			[Vector3(0.16, 0.206, 0.18), Vector3(0.047, 0.077, 0.047), Color(2.0, 1.48, 0.65)],
		])
	return _stone_parts(parts, true)


func _stone_parts(parts: Array, shadow: bool = false) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	if shadow:
		# A flattened contact patch shares the trim surface and its arena visibility.
		for i in 16:
			for point in [Vector3.ZERO, Vector3.RIGHT.rotated(Vector3.UP, -TAU * i / 16.0), Vector3.RIGHT.rotated(Vector3.UP, -TAU * (i + 1) / 16.0)]:
				surface.set_color(Color("0d091c") if point == Vector3.ZERO else Color("595564"))
				surface.set_normal(Vector3.UP)
				surface.add_vertex(point * Vector3(0.42, 0, 0.275) + Vector3(0, 0.006, 0.036))
	var box := BoxMesh.new()
	for part in parts:
		box.size = part[1]
		var arrays := box.get_mesh_arrays()
		for index in arrays[Mesh.ARRAY_INDEX]:
			surface.set_color(part[2])
			surface.set_normal(arrays[Mesh.ARRAY_NORMAL][index])
			surface.add_vertex(arrays[Mesh.ARRAY_VERTEX][index] + part[0])
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	surface.set_material(mat)
	return surface.commit()


func _build_memorials() -> void:
	var props := get_node_or_null("../Props")
	if not props:
		return
	var trims := [_memorial_trim(0), _memorial_trim(1), _memorial_trim(2)]
	var finishes := {}
	var index := 0
	for node in props.get_children():
		if node.get("model") == "lavender_town/stone":
			var detail := MeshInstance3D.new()
			detail.name = "MemorialTrim"
			detail.mesh = trims[[0, 1, 0, 0, 2, 0, 1][index % 7]]
			var tint: Color = [Color("aaa5be"), Color("e7d9cd"), Color.WHITE, Color("bebdd2"), Color("ced4dc")][index % 5]
			index += 1
			for mesh in node.find_children("*", "MeshInstance3D", true, false):
				for i in mesh.mesh.get_surface_count():
					var original := mesh.get_active_material(i) as StandardMaterial3D
					if original == null:
						continue
					var key := [original, tint]
					if not finishes.has(key):
						var variant := original.duplicate() as StandardMaterial3D
						variant.albedo_color *= tint
						finishes[key] = variant
					mesh.set_surface_override_material(i, finishes[key])
			detail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(detail)
		elif node.name in [&"Wall1a", &"Wall2a"] and is_equal_approx(node.size.z, 14.4) and node.size.y <= 1.0:
			_add_inlay(node)
		elif node.name.match("Stairs*Pit") or node.name.match("Stairs*Step0"):
			var light := OmniLight3D.new()
			light.name = "LandingGlow"
			light.light_color = Color("ffd896")
			light.light_energy = 2.0
			light.omni_range = 2.45
			light.position.y = 1.05
			node.add_child(light)


func _add_inlay(wall: Node3D) -> void:
	var size: Vector3 = wall.get("size")
	var side := signf(wall.position.x)
	var edge := -side * size.x * 0.5
	var bronze := Color("af966e")
	var parts := [
		[Vector3(edge + side * 0.24, size.y + 0.02, 0), Vector3(0.46, 0.04, size.z), Color("49445e")],
		[Vector3(edge + side * 0.065, size.y + 0.055, 0), Vector3(0.06, 0.035, size.z), bronze],
		[Vector3(edge + side * 0.39, size.y + 0.055, 0), Vector3(0.038, 0.035, size.z), bronze],
	]
	for i in roundi(size.z / 1.8):
		var z := -size.z * 0.5 + 0.9 + i * 1.8
		parts.append([Vector3(edge + side * 0.23, size.y + 0.066, z), Vector3(0.19, 0.046, 0.19), bronze])
		parts.append([Vector3(edge + side * 0.23, size.y + 0.091, z), Vector3(0.102, 0.018, 0.102), Color("756387")])
	# Border the open aisle. Stop short of the stair opening and the rear tombs.
	for offset in [1.04, 1.15]:
		parts.append([Vector3(edge - side * offset, 0.006, 1.8), Vector3(0.034, 0.008, 7.15), bronze])
	var band := MeshInstance3D.new()
	band.name = "AisleInlay"
	band.mesh = _stone_parts(parts)
	band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wall.add_child(band)
