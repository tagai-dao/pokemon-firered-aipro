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


# Reshape the existing leaf clusters once per shared mesh. Keeping this out of
# the vertex shader gives the sightline test a real bounding box for each crown.
enum Crown { ROUND, SPREADING, UPRIGHT, OPEN }

static func _leaf_transform(xf: Transform3D, leaf: String, crown: int, pallet: bool) -> Transform3D:
	var p := xf.origin
	var seed := hash(leaf) ^ (crown * 173)
	# Adjacent numbered pieces otherwise differ by only one in the low bits.
	if pallet:
		seed = hash(seed)
	var size := lerpf(0.86, 1.04, float(seed & 255) / 255.0)
	var lift := lerpf(-0.032, 0.032, float((seed >> 8) & 255) / 255.0)
	if pallet:
		# Let the lowest tufts follow the forks, leaving a window under the
		# crown. Group neighbouring tufts into shoulders of different heights.
		var angle := atan2(p.z, p.x)
		var shoulder := sin(angle * 3.0 + crown * 1.7)
		var top := smoothstep(0.57, 0.90, p.y)
		if leaf.begins_with("LeafDeep"):
			p.y = 0.578 + (p.y - 0.55) * 0.66 + shoulder * 0.026
			xf.basis = xf.basis.scaled(Vector3(1.03, 0.82, 1.05))
		else:
			p.y += shoulder * 0.045 * (1.0 - top)
			p.x += 0.06 * top
			p.z *= 1.0 + shoulder * 0.13
		match crown:
			Crown.SPREADING:
				xf.basis = xf.basis.scaled(Vector3(1.11, 0.81, 1.02))
				p.z *= 1.14
			Crown.UPRIGHT:
				xf.basis = xf.basis.scaled(Vector3(0.82, 1.14, 0.83))
				p.x *= 1.0 - top * 0.49
				p.z *= 1.0 - top * 0.49
			Crown.OPEN:
				p.x += top * (0.09 if p.x > 0.0 else -0.09)
				p.y -= top * 0.075 if p.x > 0.0 else 0.0
			Crown.ROUND:
				p.x *= 0.91
				p.z *= 0.91
		xf.basis = xf.basis.rotated(Vector3.FORWARD, shoulder * 0.24)
	match crown:
		Crown.SPREADING:
			p.x *= 1.16
			p.y = 0.54 + (p.y - 0.54) * 0.78 + p.x * 0.11
		Crown.UPRIGHT:
			p.x *= 0.73
			p.z *= 0.72
			p.y += maxf(0.0, p.y - 0.52) * 0.20
		Crown.OPEN:
			p.z *= 1.08
			p.y += p.z * 0.20
			size *= 0.92
	xf.origin = p + Vector3.UP * lift
	xf.basis = xf.basis.scaled(Vector3.ONE * size)
	return xf


# Reuse the oak's tapered branch mesh. Its original upper end points into
# the trunk. Two overlapping lengths create a bend below the lifted foliage.
static func _append_fork(batch: SurfaceTool, mesh: Mesh, surface: int, origin: Vector3, crown: int, index: int) -> void:
	var outward := Vector3(origin.x, 0.0, origin.z).normalized()
	var reach := 0.144 if crown == Crown.UPRIGHT else 0.183
	var bend := 0.32 + 0.022 * ((index + crown) % 4)
	var start := outward * 0.031 + Vector3.UP * (bend - 0.102)
	var elbow := outward * reach * 0.71 + Vector3.UP * bend
	var tip := outward.rotated(Vector3.UP, 0.19) * reach + Vector3.UP * 0.56
	var length := mesh.get_aabb().size.y
	for i in 2:
		var a := start if i == 0 else elbow.lerp(start, 0.13)
		var b := elbow.lerp(tip, 0.065) if i == 0 else tip
		var radius := 1.02 if i == 0 else 0.68
		var basis := Basis(Quaternion(Vector3.UP, (b - a).normalized()))
		basis = basis.scaled_local(Vector3(radius, a.distance_to(b) / length, radius))
		batch.append_from(mesh, surface, Transform3D(basis, (a + b) * 0.5))


# The oak's closed leaf lobes are roughly 4:5 ellipsoids with large radial
# spikes. Relax the spikes before batching, keeping the original index budget.
static func _append_leaf(batch: SurfaceTool, mesh: Mesh, surface: int, xf: Transform3D, offset: int) -> int:
	var arrays := mesh.surface_get_arrays(surface)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var stretch := Vector3(1.0, 1.25, 1.0)
	var radius := 0.0
	for p in points:
		radius += (p * stretch).length()
	radius /= points.size()
	var normal_basis := xf.basis.inverse().transposed()
	for p in points:
		var direction := (p * stretch).normalized()
		var rounded := direction * radius / stretch
		batch.set_normal((normal_basis * (direction * stretch)).normalized())
		batch.add_vertex(xf * p.lerp(rounded, 0.84))
	for index in indices:
		batch.add_index(offset + index)
	return offset + points.size()


static func _merged_3d_tree(conifer: bool, crown: int = Crown.ROUND, pallet: bool = false) -> ArrayMesh:
	var woodland := preload("res://scripts/coast/grove.gd").mesh_for(conifer, 0)
	if woodland:
		return woodland
	var key := "pine" if conifer else "oak%d" % crown
	if pallet and not conifer:
		key += "_pallet"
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
	var leaf_offsets: Dictionary = {}
	var stack: Array = [[inst, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var pair: Array = stack.pop_back()
		var node: Node = pair[0]
		var xf: Transform3D = pair[1]
		if node is Node3D and node != inst:
			xf = xf * (node as Node3D).transform
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			var broadleaf := not conifer and mi.name.begins_with("Leaf")
			if broadleaf:
				xf = _leaf_transform(xf, mi.name, crown, pallet)
			if mi.mesh != null:
				for si in mi.mesh.get_surface_count():
					var mat := mi.get_active_material(si)
					if not by_mat.has(mat):
						var st := SurfaceTool.new()
						st.begin(Mesh.PRIMITIVE_TRIANGLES)
						by_mat[mat] = st
					if broadleaf:
						leaf_offsets[mat] = _append_leaf(by_mat[mat], mi.mesh, si, xf, leaf_offsets.get(mat, 0))
					elif pallet and not conifer and mi.name.begins_with("Branch_"):
						_append_fork(by_mat[mat], mi.mesh, si, xf.origin, crown, String(mi.name).get_slice("_", 1).to_int())
					else:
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
		sm.set_shader_parameter("leaf_relief_tex", preload("res://assets/textures/leaf_relief.png"))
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

static func place(parent: Node3D, at: Vector3, config: Dictionary, sink: StaticBody3D = null, pallet: bool = false, highland: bool = false) -> Node3D:
	var data: = entry(String(config.tree_card))
	var height: = float(config.get("height_m", data.height_m))
	var id_str := String(data.id).to_lower()
	var conifer := id_str.contains("pine") or id_str.contains("conifer") or id_str.contains("spruce")
	var seed := hash(Vector2(at.x, at.z))
	var border := bool(config.get("border_tree", false))
	# Original cards describe only broadleaves. Keep the orchard, framing
	# trees, colliders and individual placements. Group pines into stands
	# along the high passes so every distance tier uses the same species.
	if highland and (border or config.get("forest_tree",false)) and not config.get("boss_frame",false) and id_str in ["01_oak_neutral","06_chestnut","05_birch","07_poplar"]:
		var stand:=Vector2i(floori(at.x/12.),floori(at.z/11.))
		conifer=posmod(hash(stand),9)<4
	var crown := (seed & 3) if border else Crown.ROUND
	if id_str.contains("poplar") or id_str.contains("birch"):
		crown = Crown.UPRIGHT
	elif id_str.contains("elm") or id_str.contains("willow"):
		crown = Crown.SPREADING
	elif id_str.contains("linden") or id_str.contains("maple"):
		crown = Crown.OPEN
	var mesh_3d := _merged_3d_tree(conifer, crown, pallet)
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
		# Separate yaw, width and height. The two planted rows keep their
		# authored roots and colliders, with glimpses through the lower row.
		var width_roll := float((seed >> 2) & 1023) / 1023.0
		var height_roll := float((seed >> 12) & 1023) / 1023.0
		var yaw_roll := float((seed >> 22) & 1023) / 1023.0
		var w_scale := height * lerpf(0.88, 1.12, width_roll)
		var h_scale := height * lerpf(0.94, 1.10, height_roll)
		if border:
			var back_row := float(config.get("border_row", 0.0)) > 0.0
			var grove := sin(at.x * 0.56 + at.z * 0.47)
			w_scale *= 0.94 + grove * 0.06
			h_scale = height * (lerpf(0.80, 1.06, height_roll) + grove * 0.08 + (0.21 if back_row else 0.0))
		mi3d.scale = Vector3(w_scale, h_scale, w_scale)
		mi3d.rotation.y = yaw_roll * TAU
		mi3d.extra_cull_margin = height * .08
		mi3d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		root3d.add_child(mi3d)
		root3d.set_meta("solid_tree", mi3d)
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
		mesh.transparency = 0.0
		var fade_val: float = clampf(amount, 0.0, 0.72) if amount > 0.01 else 0.0
		if mesh.mesh == null:
			return
		var sc: int = mesh.mesh.get_surface_count()
		if fade_val <= 0.0:
			if mesh.has_meta("tree_3d_fading"):
				for i in sc:
					mesh.set_surface_override_material(i, null)
				mesh.remove_meta("tree_3d_fading")
			return
		var mats: Array = mesh.get_meta("tree_3d_fade_mats", [])
		if mats.size() != sc:
			mats = []
			for i in sc:
				var base := mesh.mesh.surface_get_material(i)
				var dup := base.duplicate() if base != null else null
				mats.append(dup)
			mesh.set_meta("tree_3d_fade_mats", mats)
		if not mesh.has_meta("tree_3d_fading"):
			for i in sc:
				if mats[i] != null:
					mesh.set_surface_override_material(i, mats[i])
			mesh.set_meta("tree_3d_fading", true)
		for m in mats:
			if m is ShaderMaterial:
				(m as ShaderMaterial).set_shader_parameter("tree_fade", fade_val)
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
