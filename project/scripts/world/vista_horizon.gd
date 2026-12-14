extends Node3D
## Grand outdoor horizon backdrop: two-tier Kanto mountain silhouettes and drifting cumulus clouds.
## Ultra-lightweight (3 draw calls total, no shadows) for WebGL 2.0 Compatibility.

var _clouds: Node3D
var _drift := 0.0


func _ready() -> void:
	_build_ridge_ring("FoothillsRing", 215.0, 22.0, 112, 13.0, Color(0.24, 0.42, 0.34), Color(0.42, 0.56, 0.64), 0.42)
	_build_ridge_ring("MountainRing", 335.0, 62.0, 128, 37.0, Color(0.32, 0.46, 0.64), Color(0.84, 0.90, 0.96), 0.58)
	_build_clouds()


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		# Subtle parallax so the distant Kanto range feels monumental without clipping.
		global_position = Vector3(cam.global_position.x, 0.0, cam.global_position.z)
	if _clouds != null:
		_drift += delta * 0.0045
		_clouds.rotation.y = _drift


func _ridge_height(angle: float, seed_off: float, max_h: float) -> float:
	var h := 0.0
	h += 0.48 * (0.5 + 0.5 * sin(angle * 3.0 + seed_off))
	h += 0.28 * (0.5 + 0.5 * sin(angle * 7.0 - seed_off * 1.7))
	h += 0.16 * (0.5 + 0.5 * sin(angle * 13.0 + seed_off * 2.3))
	h += 0.08 * (0.5 + 0.5 * sin(angle * 23.0 - seed_off * 0.9))
	# Shape ridges into natural mountain peaks with wide valleys.
	return max_h * pow(clampf(h, 0.08, 1.0), 1.35)


func _build_ridge_ring(node_name: String, radius: float, max_h: float, segs: int, seed_off: float,
		base_col: Color, peak_col: Color, haze_strength: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base_y := -12.0
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var h0 := _ridge_height(a0, seed_off, max_h)
		var h1 := _ridge_height(a1, seed_off, max_h)
		var r0 := radius + sin(a0 * 5.0 + seed_off) * 14.0
		var r1 := radius + sin(a1 * 5.0 + seed_off) * 14.0

		var b0 := Vector3(cos(a0) * r0, base_y, sin(a0) * r0)
		var b1 := Vector3(cos(a1) * r1, base_y, sin(a1) * r1)
		var t0 := Vector3(cos(a0) * (r0 + 10.0), h0, sin(a0) * (r0 + 10.0))
		var t1 := Vector3(cos(a1) * (r1 + 10.0), h1, sin(a1) * (r1 + 10.0))

		var c_t0 := base_col.lerp(peak_col, clampf(h0 / maxf(max_h, 1.0), 0.0, 1.0))
		var c_t1 := base_col.lerp(peak_col, clampf(h1 / maxf(max_h, 1.0), 0.0, 1.0))

		var n := (t0 - b0).cross(b1 - b0).normalized()
		if n.dot(Vector3(-cos(a0), 0.0, -sin(a0))) < 0.0:
			n = -n

		st.set_normal(n)
		st.set_uv(Vector2(0.0, 0.0))
		st.set_color(base_col)
		st.add_vertex(b0)
		st.set_uv(Vector2(0.0, 1.0))
		st.set_color(c_t0)
		st.add_vertex(t0)
		st.set_uv(Vector2(1.0, 1.0))
		st.set_color(c_t1)
		st.add_vertex(t1)

		st.set_uv(Vector2(0.0, 0.0))
		st.set_color(base_col)
		st.add_vertex(b0)
		st.set_uv(Vector2(1.0, 1.0))
		st.set_color(c_t1)
		st.add_vertex(t1)
		st.set_uv(Vector2(1.0, 0.0))
		st.set_color(base_col)
		st.add_vertex(b1)

	var mesh := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/vista_mountain.gdshader")
	mat.set_shader_parameter("haze_strength", haze_strength)

	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 64.0
	add_child(mi)


func _build_clouds() -> void:
	_clouds = Node3D.new()
	_clouds.name = "SkyClouds"
	add_child(_clouds)

	# Build one stylized multi-puff cloud mesh and instance it 36 times via MultiMesh.
	var puff := SphereMesh.new()
	puff.radial_segments = 10
	puff.rings = 6
	puff.radius = 1.0
	puff.height = 1.2

	var st := SurfaceTool.new()
	var lobes := [
		[Vector3(0.0, 0.25, 0.0), Vector3(4.8, 2.2, 3.2)],
		[Vector3(-3.6, -0.1, 0.4), Vector3(3.4, 1.7, 2.6)],
		[Vector3(3.8, -0.15, -0.3), Vector3(3.6, 1.8, 2.8)],
		[Vector3(1.2, 0.9, -0.5), Vector3(2.8, 1.7, 2.3)],
		[Vector3(-1.5, 0.75, 0.6), Vector3(2.5, 1.5, 2.1)],
	]
	for lobe in lobes:
		var pos: Vector3 = lobe[0]
		var sc: Vector3 = lobe[1]
		st.append_from(puff, 0, Transform3D(Basis.IDENTITY.scaled(sc), pos))
	var cloud_mesh := st.commit()

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.98, 0.99, 1.0, 0.92)
	mat.emission_enabled = true
	mat.emission = Color(0.86, 0.92, 0.98)
	mat.emission_energy_multiplier = 0.28
	mat.roughness = 0.95
	mat.metallic = 0.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var count := 36
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cloud_mesh
	mm.instance_count = count

	var rng := RandomNumberGenerator.new()
	rng.seed = 202604
	for i in count:
		var a := TAU * float(i) / float(count) + rng.randf_range(-0.12, 0.12)
		var dist := rng.randf_range(145.0, 325.0)
		var y := rng.randf_range(48.0, 86.0)
		var s := rng.randf_range(2.2, 4.4)
		var b := Basis(Vector3.UP, -a + PI * 0.5).scaled(Vector3(s, s * rng.randf_range(0.75, 1.05), s))
		mm.set_instance_transform(i, Transform3D(b, Vector3(cos(a) * dist, y, sin(a) * dist)))

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "CloudDeck"
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 128.0
	_clouds.add_child(mmi)
