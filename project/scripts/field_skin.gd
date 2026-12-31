extends RefCounted
## Secondary motion for rigid imports. All surfaces share model-space weights
## at seams. Keep the original mesh intact and cache only derived geometry.
const PIVOTS := {
	60: 0.339,
	81: 0.28,
	82: 0.5,
	83: 0.453,
	85: 0.574,
	90: 0.452,
	91: 0.406,
	92: 0.355,
	93: 0.531,
	95: 0.436,
	96: 0.563,
	97: 0.604,
	98: 0.363,
	99: 0.28,
	100: 0.62,
	101: 0.584,
	102: 0.426,
	103: 0.429,
	106: 0.582,
	108: 0.465,
	109: 0.496,
	110: 0.492,
	111: 0.28,
	113: 0.475,
	114: 0.446,
	116: 0.594,
	117: 0.596,
	118: 0.505,
	119: 0.473,
	120: 0.421,
	121: 0.473,
	124: 0.496,
	125: 0.546,
	126: 0.611,
	128: 0.418,
	131: 0.378,
	134: 0.336,
	136: 0.62,
	140: 0.293,
	141: 0.539,
	143: 0.401,
	144: 0.62,
	147: 0.62,
	148: 0.62,
}
# Shoulder height, half-width and relaxed arm angle, in the aligned model frame.
const ARMS := {
	83: Vector3(.486,.108,.0),
	106: Vector3(0.79,0.145,1.05), 108: Vector3(0.61,0.25,0.65),
	96: Vector3(0.59,0.18,0.86), 97: Vector3(0.67,0.17,0.85),
	143: Vector3(0.60,0.25,0.56), 124: Vector3(0.51,0.18,0.89),
	125: Vector3(0.59,0.17,1.07), 126: Vector3(0.62,0.22,0.68)
}
static var cache := {}

static func attach(model: Node3D, dex: int) -> void:
	if not PIVOTS.has(dex):
		return
	var parts := model.find_children("*", "MeshInstance3D", true, false)
	var inv := model.global_transform.affine_inverse()
	# Fit the paws along the corrected heading, then return pivots to model space.
	var heading := Basis(Vector3.UP,2.05) if dex == 136 else Basis.IDENTITY
	var bounds := AABB()
	var frames: Array[Transform3D] = []
	for part: MeshInstance3D in parts:
		if not part.mesh is ArrayMesh or part.skin or part.mesh.get_blend_shape_count() > 0:
			return
		var frame: Transform3D = Transform3D(heading, Vector3.ZERO) * inv * part.global_transform
		var box := frame * part.get_aabb()
		bounds = box if frames.is_empty() else bounds.merge(box)
		frames.append(frame)
	if bounds.size.y < 0.00001:
		return
	var sk := Skeleton3D.new()
	sk.name = "FieldSkeleton"
	model.add_child(sk)
	var pivot: float = PIVOTS[dex]
	var center := bounds.get_center()
	center.y = bounds.position.y + bounds.size.y * pivot
	var rigid := dex in [81,82,100,101,109,110,120,121,90,91,102]
	var lateral := dex in [144,118,119,98,99,93,85]
	var arms := ARMS.has(dex)
	var shoulder: Vector3 = ARMS.get(dex,Vector3.ZERO)
	var chain := dex in [95,147,148]
	var steps := dex in [103,106,96,97,125,126,141]
	var hip := 0.44 if dex == 106 else (0.24 if dex == 103 else 0.32)
	var names := ["Anchor","Flex"]
	if dex in [111,128,134,136]:
		names.append_array(["StepLeft","StepRight","HindLeft","HindRight"])
	elif dex == 85:
		names.append_array(["CrestLeft","CrestRight"])
	elif lateral:
		names.append_array(["FinLeft","FinRight"])
	if arms:
		names.append_array(["RelaxLeft","RelaxRight"])
	if steps:
		names.append_array(["StepLeft","StepRight"])
	if dex == 106:
		names.append_array(["SpringLeft","SpringRight"])
	if chain:
		names = ["Anchor"]
		for n in 12:
			names.append("Coil%d" % (n+1))
	for i in names.size():
		sk.add_bone(names[i])
		var origin := center
		if i > 1:
			origin.x += bounds.size.x * (0.18 if i == 2 else -0.18)
		if dex == 85 and i > 1:
			origin.y = bounds.position.y + bounds.size.y * 0.57
			origin.x = center.x + bounds.size.x * (0.1 if i == 2 else -0.1)
		if dex in [111,128,134,136] and i >= 2:
			origin = bounds.get_center() + bounds.size * Vector3(0.22 if i%2 == 0 else -0.22,-0.22,0.19 if i < 4 else -0.19)
		elif names[i].begins_with("Step"):
			origin.y = bounds.position.y + bounds.size.y * hip
			origin.x = center.x + bounds.size.x * (0.09 if i%2==0 else -0.09)
		elif arms and i > 1:
			origin.y = bounds.position.y + bounds.size.y * (shoulder.x if i < 4 else 0.32)
			origin.x = center.x + bounds.size.x * (shoulder.y if i < 4 else 0.09) * (1 if i%2==0 else -1)
		if chain and i>0:
			origin = Vector3(center.x, bounds.position.y + bounds.size.y * (i-1)/6.0,center.z) if i==1 else Vector3.UP*bounds.size.y/12.0
		if i > 0:
			sk.set_bone_parent(i,i-1 if chain else 0)
		if dex == 106 and i >= 6:
			sk.set_bone_parent(i,i-2)
			origin = Vector3.DOWN * bounds.size.y * 0.21
		sk.set_bone_rest(i,Transform3D(heading.inverse() if i == 0 else Basis.IDENTITY,origin if i > 0 else Vector3.ZERO))
	sk.reset_bone_poses()
	for k in parts.size():
		var part: MeshInstance3D = parts[k]
		var source := part.mesh as ArrayMesh
		var key := Vector2i(dex,k)
		if not cache.has(key):
			var mesh := ArrayMesh.new()
			for s in source.get_surface_count():
				var a := source.surface_get_arrays(s)
				var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
				var bones := PackedInt32Array()
				var weights := PackedFloat32Array()
				bones.resize(points.size()*4)
				weights.resize(points.size()*4)
				var heads := {}
				if dex == 85:
					# Keep each beak, eye and crest with its own head, even where
					# the three rest-pose silhouettes intersect.
					for island in _islands(points,a[Mesh.ARRAY_INDEX]):
						var box := AABB(points[island[0]],Vector3.ZERO)
						for n in island:
							box = box.expand(points[n])
						if box.position.y > 2.6 and absf(box.get_center().x)>0.18:
							for n in island:
								heads[n] = 2 if box.get_center().x>0.0 else 3
				var pendant: Dictionary = source.get_meta(&"pendant", {})
				for j in points.size():
					if pendant.has(j):
						bones[j*4] = 2
						weights[j*4] = 1.0
						continue
					var v := frames[k] * points[j]
					var h := (v.y - bounds.position.y) / bounds.size.y
					var x := (v.x - center.x) / maxf(bounds.size.x,0.00001)
					if chain:
						var station := clampf(h*12.0+0.5,0.0,11.9999)
						if dex == 95:
							# Keep the upper bend, face and horn on a single rigid link.
							station = minf(station,7.0)
						bones[j*4] = floori(station)
						bones[j*4+1] = floori(station)+1
						weights[j*4] = 1.0-fmod(station,1.0)
						weights[j*4+1] = fmod(station,1.0)
						continue
					var side := smoothstep(0.13,0.35,absf(x)) if lateral else 0.0
					if dex == 85:
						side = smoothstep(0.54,0.61,h) if heads.has(j) else 0.0
					var leg := steps and h < hip + 0.02
					if arms:
						side = smoothstep(shoulder.y-0.015,shoulder.y+0.10,absf(x)) * (1.0-smoothstep(0.12,0.235,absf(h-shoulder.x)))
					if dex == 83:
						# Wings and the stalk travel together as rigid pieces.
						# Stay off the two feet and the beak at the midline.
						side = smoothstep(.105,.157,absf(x))
					if leg:
						side = (1.0-smoothstep(hip*0.55,hip+0.02,h))*smoothstep(0.0,0.018 if dex == 106 else 0.055,absf(x))
					var flex := 1.0 if rigid else smoothstep(pivot-0.2,pivot+0.2,h)
					bones[j*4+1] = 1
					bones[j*4+2] = ((4 if leg and arms else 2) + (0 if x>0 else 1)) if lateral or arms or leg else 0
					if dex in [111,128,134,136]:
						var z := (v.z - center.z) / bounds.size.z
						side = (1.0 - smoothstep(0.14,0.33,h)) * smoothstep(0.0,0.07,absf(x)) * smoothstep(0.0,0.08,absf(z))
						# Keep toe vertices rigid even when the tail shifts the bounds center.
						side = lerpf(1.0,side,smoothstep(0.045,0.14,h))
						bones[j*4+2] = (2 if z > 0 else 4) + (0 if x > 0 else 1)
					if dex == 60:
						# Separate the rear paddle from the round body and planted feet.
						side = 0.0
						flex = 1.0 - smoothstep(0.18,0.42,(v.z-bounds.position.z)/bounds.size.z)
					if heads.has(j):
						bones[j*4+2] = heads[j]
					weights[j*4] = (1.0-flex)*(1.0-side)
					weights[j*4+1] = flex*(1.0-side)
					weights[j*4+2] = side
					if dex == 106 and leg:
						var lower := (1.0-smoothstep(0.19,0.27,h))*side
						bones[j*4+3] = bones[j*4+2]+2
						weights[j*4+2] = side-lower
						weights[j*4+3] = lower
				a[Mesh.ARRAY_BONES] = bones
				a[Mesh.ARRAY_WEIGHTS] = weights
				var flags := source.surface_get_format(s) & (0xfff << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
				mesh.add_surface_from_arrays(source.surface_get_primitive_type(s),a,[],{},flags)
				if mesh.get_surface_count() != s+1:
					push_error("Field skin failed for %d surface %d" % [dex,s])
					return
				mesh.surface_set_material(s,source.surface_get_material(s))
			# Bound retained geometry on phones. Live instances hold their own references.
			if cache.size() >= 32:
				cache.erase(cache.keys()[0])
			cache[key] = mesh
		var skin := Skin.new()
		var mesh_frame := Transform3D(heading.inverse(),Vector3.ZERO) * frames[k]
		for i in names.size():
			skin.add_bind(i,sk.get_bone_global_rest(i).affine_inverse()*mesh_frame)
		var overrides := []
		for s in source.get_surface_count():
			overrides.append(part.get_surface_override_material(s))
		part.mesh = cache[key]
		for s in overrides.size():
			if overrides[s]:
				part.set_surface_override_material(s,overrides[s])
		# The renderer applies the instance transform after skinning.
		# The original mesh frame is already represented by the inverse binds.
		part.reparent(sk, false)
		part.transform = Transform3D.IDENTITY
		part.skin = skin
		part.skeleton = part.get_path_to(sk)
		part.custom_aabb = (mesh_frame * part.mesh.get_aabb()).grow(bounds.size.length()*0.18)

# Correct malformed bind meshes before height fitting. Keep the source GLBs
# and UVs intact. Dimensions here are in the individual export's local units.
static var corrected := {}
static func prepare(model: Node3D) -> void:
	if not "/kanto/" in model.scene_file_path:
		return
	var id := model.scene_file_path.get_file().get_basename().to_int()
	if id == 136:
		model.rotate_y(2.05)
	elif id == 92:
		model.rotate_y(2.89)
	if id not in [23,46,78,97,126,136]:
		return
	for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if id == 136 and part.name not in [&"Object_86_baked",&"Object_82_baked"]:
			continue
		if id == 97 and part.name != &"Object_4":
			continue
		var src := part.mesh as ArrayMesh
		if not src:
			continue
		var key := src.get_rid()
		if corrected.has(key):
			part.mesh = corrected[key]
			continue
		var dst := ArrayMesh.new()
		for s in src.get_surface_count():
			var a := src.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			if id == 46 and src.surface_get_material(s).resource_name=="BodyB":
				# The pupil decal intersects the white eyeball in the source rest
				# pose. Separate it along its normals and bring the gaze forward.
				var normals:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
				var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
				for j in v.size():
					v[j]+=normals[j]*.00265
					uv[j]+=Vector2(-.024,-.152)
				a[Mesh.ARRAY_TEX_UV]=uv
			if id == 23 and part.skin and part.skin.get_bind_count() == 7:
				# The baked spine mixes tail and head on adjacent vertices.
				# Blend adjacent links only, with a rigid head above the neck.
				var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
				var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
				var links := [6,5,4,0,1,2]
				var heights := [-2.63,-2.43,-2.03,-1.68,-0.04,1.35]
				for j in v.size():
					var y := v[j].y
					var k := 0
					while k < 4 and y > heights[k+1]:
						k += 1
					var mix := smoothstep(0.0,1.0,clampf((y-heights[k])/(heights[k+1]-heights[k]),0.0,1.0))
					for b in 4:
						bones[4*j+b] = links[k+mini(1,b)]
						weights[4*j+b] = (1.0-mix if b==0 else mix if b==1 else 0.0)
					v[j].x *= 2.45
					v[j].z *= 1.95
				a[Mesh.ARRAY_BONES] = bones
				a[Mesh.ARRAY_WEIGHTS] = weights
			elif id == 136 and part.name == &"Object_82_baked":
				for island in _islands(v,a[Mesh.ARRAY_INDEX]):
					var plume := false
					for j in island:
						if v[j].z > 1.0:
							plume = true
							break
					if plume:
						var base := Vector3(-0.15,0.42,0.38)
						for j in island:
							v[j] = base + (v[j]-base).rotated(Vector3.UP,0.42)*0.70
			elif id == 136:
				# Relax outliers against the intact triangle boundary. Use matching
				# coordinates as a shared vertex so split UV islands stay closed.
				var edges := {}
				var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
				for i in idx.size():
					var p := v[idx[i]]
					if p.y >= 0.0:
						continue
					if not edges.has(p):
						edges[p] = {}
					for step in [1,2]:
						edges[p][v[idx[i-i%3+(i+step)%3]]] = true
				var solved := {}
				for p: Vector3 in edges:
					solved[p] = Vector3(0,-0.12,0)
				for iteration in 32:
					for p: Vector3 in edges:
						var mean := Vector3.ZERO
						for other in edges[p]:
							mean += solved.get(other,other)
						solved[p] = mean / edges[p].size()
				for j in v.size():
					if solved.has(v[j]):
						v[j] = solved[v[j]]
			else:
				var pendant := {}
				if id == 97:
					var triangles: PackedInt32Array = a[Mesh.ARRAY_INDEX]
					var adjacent := {}
					var queue := []
					for i in triangles.size():
						var point := triangles[i]
						if not adjacent.has(point):
							adjacent[point] = []
							if v[point].y < -2.0:
								queue.append(point)
						adjacent[point].append(triangles[i-i%3+(i+1)%3])
					while not queue.is_empty():
						var point: int = queue.pop_back()
						if not pendant.has(point):
							pendant[point] = true
							queue.append_array(adjacent[point])
					dst.set_meta(&"pendant",pendant)
				for j in v.size():
					var p := v[j]
					if pendant.has(j):
						# Hang vertically in the relaxed pose; follow the hand through its swing.
						p = Vector3(111,94,5) + (p-Vector3.UP*1.63).rotated(Vector3.BACK, ARMS[97].z)
					elif id == 78 and s in [2,3]:
						# Compress only the two oversized fire shells beyond their roots.
						p.y -= maxf(p.y-4.25,0.0)*0.71
						p.z += maxf(-p.z-1.64,0.0)*0.52
					elif id == 126:
						p.y += 39.0 * smoothstep(44.0,85.0,-p.z)
					v[j] = p
			a[Mesh.ARRAY_VERTEX] = v
			var flags := src.surface_get_format(s) & (0xfff << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
			dst.add_surface_from_arrays(src.surface_get_primitive_type(s),a,[],{},flags)
			dst.surface_set_material(s,src.surface_get_material(s))
		corrected[key] = dst
		part.mesh = dst

# Weld coincident positions for traversal only; UVs and topology stay intact.
static func _islands(v: PackedVector3Array, triangles: PackedInt32Array) -> Array:
	var adjacent := {}
	var first := {}
	for i in v.size():
		adjacent[i] = []
		var key := v[i].snapped(Vector3.ONE*0.0001)
		if first.has(key):
			adjacent[first[key]].append(i)
			adjacent[i].append(first[key])
		else:
			first[key] = i
	for i in triangles.size():
		adjacent[triangles[i]].append(triangles[i-i%3+(i+1)%3])
	var result := []
	for i in v.size():
		if not adjacent.has(i):
			continue
		var stack := [i]
		var group := []
		while not stack.is_empty():
			var point: int = stack.pop_back()
			if adjacent.has(point):
				group.append(point)
				stack.append_array(adjacent[point])
				adjacent.erase(point)
		result.append(group)
	return result
