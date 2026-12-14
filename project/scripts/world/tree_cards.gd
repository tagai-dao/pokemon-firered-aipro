extends RefCounted

const Props: = preload("res://scripts/world/props.gd")
const SHADER: = preload("res://shaders/hgss_foliage.gdshader")
const MANIFEST: = "res://assets/sprites/foliage/trees/v3/manifest.json"
static var _entries: = {}
const TRANSPARENT: = preload("res://shaders/tree_card_transparent.gdshader")
const CANOPY_SHADER: = preload("res://shaders/aipro_tree_canopy.gdshader")
const BARK_SHADER: = preload("res://shaders/aipro_tree_bark.gdshader")
static var _cards: = {}
static var _transparent: = {}
static var _tree_3d_meshes: = {}


static func _merged_3d_tree(conifer: bool) -> ArrayMesh:
	var key := "pine" if conifer else "oak"
	if _tree_3d_meshes.has(key):
		return _tree_3d_meshes[key] as ArrayMesh
	var path := "res://assets/aipro_3d/remaster_buildings/" + ("tree_pine_3d.glb" if conifer else "tree_oak_3d.glb")
	var packed := load(path) as PackedScene if ResourceLoader.exists(path) else null
	if packed == null:
		return null
	var inst := packed.instantiate() as Node3D
	if inst == null:
		return null
	var result := ArrayMesh.new()
	# Collect surfaces grouped by material so draw calls stay minimal (3-5 surfaces per tree).
	var by_mat: Dictionary = {}
	var stack: Array = [[inst, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var pair: Array = stack.pop_back()
		var node: Node = pair[0]
		var xf: Transform3D = pair[1]
		if node is Node3D and node != inst:
			xf = xf * (node as Node3D).transform
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.mesh != null:
				for si in mi.mesh.get_surface_count():
					var mat := mi.get_active_material(si)
					if not by_mat.has(mat):
						var st := SurfaceTool.new()
						st.begin(Mesh.PRIMITIVE_TRIANGLES)
						by_mat[mat] = st
					(by_mat[mat] as SurfaceTool).append_from(mi.mesh, si, xf)
		for child in node.get_children():
			stack.append([child, xf])
	for mat in by_mat.keys():
		var st: SurfaceTool = by_mat[mat]
		if mat != null:
			st.set_material(_upgrade_tree_mat(mat))
		st.commit(result)
	inst.free()
	_tree_3d_meshes[key] = result
	return result


static func _upgrade_tree_mat(mat: Material) -> Material:
	var base := mat as BaseMaterial3D
	if base == null:
		return mat
	var col := base.albedo_color
	var mname := base.resource_name.to_lower()
	var is_foliage := mname.contains("leaf") or mname.contains("canopy") or mname.contains("foliage") \
		or mname.contains("needle") or mname.contains("crown") or (col.g > col.r * 1.08 and col.g > col.b * 1.05)
	var sm := ShaderMaterial.new()
	if is_foliage:
		sm.shader = CANOPY_SHADER
		sm.set_shader_parameter("base_color", col)
		sm.set_shader_parameter("sway_strength", 0.042)
	else:
		sm.shader = BARK_SHADER
		sm.set_shader_parameter("base_color", col)
	return sm

static func entry(id: String) -> Dictionary:
	if _entries.is_empty():
		var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
		for tree in manifest.trees: _entries[tree.id] = tree
		var forest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/sprites/foliage/trees/viridian/manifest.json"))
		for tree in forest.trees: _entries[tree.id] = tree
	return _entries[id]

static func place(parent: Node3D, at: Vector3, config: Dictionary, sink: StaticBody3D = null) -> Node3D:
	var data: = entry(String(config.tree_card))
	var height: = float(config.get("height_m", data.height_m))
	var id_str := String(data.id).to_lower()
	var conifer := id_str.contains("pine") or id_str.contains("conifer") or id_str.contains("spruce")
	var mesh_3d := _merged_3d_tree(conifer)
	if mesh_3d != null:
		var root3d := Node3D.new()
		root3d.name = String(data.id)
		parent.add_child(root3d)
		root3d.global_position = at
		root3d.set_meta("tree_card", data.id)
		root3d.set_meta("height", height)
		if config.has("occluder_alpha"):
			root3d.set_meta("occluder_alpha", float(config.occluder_alpha))
		if config.get("fade_foreground", false):
			root3d.set_meta("fade_foreground", true)
		var mi3d := MeshInstance3D.new()
		mi3d.name = "TreeCard"
		mi3d.mesh = mesh_3d
		mi3d.set_meta("is_3d_tree", true)
		# Natural per-tree organic yaw, crown silhouette variety, and occasional conifer mix.
		var hval := absf(sin(at.x * 12.9898 + at.z * 78.233) * 43758.5453)
		var frac := hval - floorf(hval)
		var hval2 := absf(sin(at.x * 39.346 + at.z * 11.135) * 24634.6345)
		var frac2 := hval2 - floorf(hval2)
		var w_scale := height * lerpf(0.88, 1.22, frac)
		var h_scale := height * lerpf(0.94, 1.16, frac2)
		mi3d.scale = Vector3(w_scale, h_scale, w_scale)
		mi3d.rotation.y = frac * TAU
		mi3d.extra_cull_margin = height
		mi3d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		root3d.add_child(mi3d)
		var width3d := height * 0.72
		var rect3d := Rect2(at.x - width3d * 0.5, at.z - width3d * 0.5, width3d, width3d)
		root3d.set_meta("geoms", [mi3d])
		root3d.set_meta("rect", rect3d)
		root3d.add_to_group("leaf_source")
		Props.register_fader(root3d, rect3d)
		if not config.get("cover", false):
			Props._trunk_collider(parent, at, float(config.get("trunk_radius", maxf(0.20, height * 0.055))), height, sink)
		return root3d

	var key: = "%s:%.3f" % [data.id, height]
	if not _cards.has(key):
		var card_height: = height / cos(deg_to_rad(32))
		var aspect: = float(data.opaque_rect[2]) / float(data.opaque_rect[3])
		var quad: = QuadMesh.new()
		quad.size = Vector2(card_height * aspect, card_height)
		quad.center_offset.y = card_height / 2
		var material: = ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter("albedo_tex", load(data.texture))
		material.set_shader_parameter("uv_rect", Vector4(data.uv[0], data.uv[1], data.uv[2], data.uv[3]))
		material.set_shader_parameter("sway", 0.02)
		material.set_shader_parameter("mesh_height", card_height)
		material.set_shader_parameter("tree_volume_normals", true)
		var profile: Dictionary = data.normal_profile
		var lobes: = PackedVector4Array()
		for lobe in profile.lobes: lobes.append(Vector4(lobe[0], lobe[1], lobe[2], lobe[3]))
		material.set_shader_parameter("tree_lobes", lobes)
		material.set_shader_parameter("tree_lobe_depths", PackedFloat32Array(profile.depths))
		material.set_shader_parameter("tree_crown_bottom", profile.crown_bottom)
		material.set_shader_parameter("tree_trunk", Vector2(profile.trunk[0], profile.trunk[1]))
		material.set_shader_parameter("tree_card_aspect", aspect)
		_cards[key] = {"mesh": quad, "material": material}
	var resources: Dictionary = _cards[key]
	var root: = Node3D.new()
	root.name = String(data.id)
	parent.add_child(root)
	root.global_position = at
	root.set_meta("tree_card", data.id)
	root.set_meta("height", height)
	if config.has("occluder_alpha"):
		root.set_meta("occluder_alpha", float(config.occluder_alpha))
	if config.get("fade_foreground", false):
		root.set_meta("fade_foreground", true)
	var mesh: = MeshInstance3D.new()
	mesh.name = "TreeCard"
	mesh.mesh = resources.mesh
	mesh.material_override = resources.material
	mesh.extra_cull_margin = height
	root.add_child(mesh)
	Props.pallet_decor(mesh, true)



	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shadow: = MeshInstance3D.new()
	shadow.name = "TreeShadow"
	shadow.mesh = resources.mesh
	shadow.material_override = resources.material
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


	shadow.extra_cull_margin = height
	root.add_child(shadow)
	mesh.set_meta("shadow_twin", shadow)



	if not resources.has("warm"):
		resources["warm"] = true
		var warm: = MeshInstance3D.new()
		warm.name = "TreeFadeWarm"
		warm.mesh = resources.mesh
		warm.material_override = _twin(resources.material)
		warm.scale = Vector3.ONE * 0.001
		warm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(warm)
	var width: float = resources.mesh.size.x
	var rect: = Rect2(at.x - width / 2, at.z - height * tan(deg_to_rad(32)), width, height * tan(deg_to_rad(32)) + 0.1)
	root.set_meta("geoms", [mesh])
	root.set_meta("rect", rect)
	root.add_to_group("leaf_source")
	Props.register_fader(root, rect)
	if not config.get("cover", false):
		Props._trunk_collider(parent, at, float(config.get("trunk_radius", maxf(0.18, height * 0.055))), height, sink)
	return root


static func _twin(original: ShaderMaterial) -> ShaderMaterial:
	if not _transparent.has(original):
		var twin: = original.duplicate() as ShaderMaterial
		twin.shader = TRANSPARENT
		_transparent[original] = twin
	return _transparent[original]


static func set_fade(mesh: MeshInstance3D, amount: float) -> void :
	if mesh.has_meta("is_3d_tree"):
		mesh.transparency = clampf(amount, 0.0, 0.88)
		return
	if amount > 0.0 and not mesh.has_meta("tree_opaque_material"):
		var original: = mesh.material_override as ShaderMaterial
		mesh.set_meta("tree_opaque_material", original)
		mesh.material_override = _twin(original)
	elif amount <= 0.0 and mesh.has_meta("tree_opaque_material"):
		mesh.material_override = mesh.get_meta("tree_opaque_material")
		mesh.remove_meta("tree_opaque_material")
	mesh.transparency = 0.0
	mesh.set_instance_shader_parameter("tree_card_fade", amount if amount > 0.0 else null)

	var shadow: = mesh.get_meta("shadow_twin", null) as MeshInstance3D
	if is_instance_valid(shadow):

		shadow.visible = amount < 0.999
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
