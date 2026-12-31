extends RefCounted
## Apply continuous strata to the wall tiles already in the cave maps.
## Group only immutable pieces sharing the same finish, shadow mode and
## visibility layers. Door, puzzle, collision and camera scripts retain
## their existing nodes and transforms.
const MATERIAL := preload("res://shaders/cave_strata.gdshader")
const MAPS := ["seafoam", "digletts_cave", "rock_tunnel", "mt_moon", "victory_road", "volcano"]
const Props := preload("res://scripts/world/props.gd")
static var _surfaces: Dictionary = {}

static func _material(kind: int) -> ShaderMaterial:
	if not _surfaces.has(kind):
		var stone := ShaderMaterial.new()
		stone.shader = MATERIAL
		stone.set_shader_parameter("rock",load("res://assets/textures/interior/cave_wall.png"))
		stone.set_shader_parameter("vein",kind)
		_surfaces[kind] = stone
	return _surfaces[kind]

static func install(room: Node3D, path: String) -> void:
	var map := path.get_base_dir().get_file()
	if map not in MAPS or Engine.is_editor_hint():
		return
	var props := room.get_node_or_null("Props") as Node3D
	if not props or props.has_meta("cavern_batches"):
		return
	var kind := 1 if map == "seafoam" else (2 if map == "volcano" else 0)
	var stone := _material(kind)
	var roof := preload("res://scripts/coast/outcrop.gd").new()
	var cards := []
	var groups := {}
	var inputs := {}
	var total := 0
	var visible := 0
	var limit := 8.2
	var world_to_room := props.global_transform.affine_inverse()
	for prop in props.get_children():
		var model = prop.get("model")
		if not model is String or not model.begins_with("hgss/"):
			continue
		var key: String = model.get_file()
		if not key.begins_with("wall_env") and key not in ["rock_fill","void","rock_card","rock_card_small"]:
			continue
		if not prop.visible or prop.fade_when_blocking or prop.arena_clear or prop.requires_flag != "" or prop.hidden_by_flag != "":
			continue
		var inst := prop.get_node_or_null("_gen_model") as Node3D
		if not inst or inst.is_queued_for_deletion():
			continue
		for node: MeshInstance3D in Props.meshes(inst):
			if not node.mesh or node.skin or not node.visible or node.mesh.get_surface_count() != 1:
				continue
			if key in ["rock_card","rock_card_small"]:
				if prop.billboard and not prop.collide:cards.append([node,prop])
				continue
			if key == "void":
				roof.collect(node,world_to_room*node.global_transform)
				continue
			var previous := node.get_active_material(0) as ShaderMaterial
			# Keep the special cutaway over the encounter on Mt Moon B2F.
			if previous and previous.shader and previous.shader.resource_path.ends_with("/moon_rim.gdshader"):
				continue
			total += 1
			if node.material_override:
				node.material_override = stone
			else:
				node.set_surface_override_material(0,stone)
			var xf := world_to_room*node.global_transform
			var cell := Vector2i(floori(xf.origin.x/limit),floori(xf.origin.z/limit))
			if node.mesh.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES:
				continue
			var id := [cell,node.layers,node.cast_shadow]
			if not groups.has(id):
				groups[id] = []
			groups[id].append([node,xf])
	if not cards.is_empty():_clusters(props,cards,stone,kind==1)
	roof.mount(props,kind)
	var clusters := 0
	for id: Array in groups:
		var group: Array = groups[id]
		if group.size()<3:
			continue
		var batch := _join(group,inputs)
		if batch==null:continue
		for row: Array in group:
			row[0].hide()
		var renderer := MeshInstance3D.new()
		renderer.mesh = batch
		renderer.layers = id[1]
		renderer.cast_shadow = id[2]
		renderer.name = "StoneCourse%d" % clusters
		renderer.material_override = stone
		props.add_child(renderer)
		clusters += 1
		visible += group.size()
	props.set_meta("cavern_batches", {"stone":total, "grouped":visible, "chunks":clusters})

# Bake the world-projected surface into room coordinates. Neither UVs nor
# tangents are consumed by this finish. Cache source arrays only during
# assembly so leaving a cave releases its geometry with the room.
static func _join(group: Array, inputs: Dictionary) -> ArrayMesh:
	var pos := PackedVector3Array()
	var norm := PackedVector3Array()
	var faces := PackedInt32Array()
	for row: Array in group:
		var src: Mesh = row[0].mesh
		var xf: Transform3D = row[1]
		if not inputs.has(src):
			inputs[src] = src.surface_get_arrays(0)
		var a: Array = inputs[src]
		if a[Mesh.ARRAY_NORMAL]==null or a[Mesh.ARRAY_VERTEX]==null:
			return null
		var first := pos.size()
		var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		pos.append_array(xf*verts)
		var direction := Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO)
		norm.append_array(direction*a[Mesh.ARRAY_NORMAL])
		if a[Mesh.ARRAY_INDEX]!=null:
			for vertex in a[Mesh.ARRAY_INDEX]:
				faces.append(first+vertex)
		else:
			for j in verts.size():faces.append(first+j)
	var attributes := []
	attributes.resize(Mesh.ARRAY_MAX)
	attributes[Mesh.ARRAY_VERTEX] = pos
	attributes[Mesh.ARRAY_NORMAL] = norm
	attributes[Mesh.ARRAY_INDEX] = faces
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,attributes)
	return result if result.get_surface_count()>0 else null

# The existing cave kit ships with the world. Fit its rock groups to the
# bottoms of the old screen-facing cards, using one draw per room.
static func _clusters(props:Node3D,cards:Array,stone:ShaderMaterial,ice:bool)->void:
	var path:="res://assets/models/cave_kit/cave-"+("crystals" if ice else "rocks")+".glb"
	if not ResourceLoader.exists(path):return
	var src:=load(path) as PackedScene
	if not src:return
	var sample:=src.instantiate()
	var pieces:=Props.meshes(sample)
	if pieces.size()!=1:
		sample.free()
		return
	var shape:Mesh=pieces[0].mesh
	sample.free()
	var bounds:=shape.get_aabb()
	if bounds.size.y<.01:return
	var pivot:=bounds.get_center()
	pivot.y=bounds.position.y
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.mesh=shape
	batch.instance_count=cards.size()
	for i in cards.size():
		var source:MeshInstance3D=cards[i][0]
		var origin:Node3D=cards[i][1]
		var target:=source.global_transform * source.mesh.get_aabb()
		var size:=target.size
		var spin:=Basis(Vector3.UP,fmod(i*2.42+origin.position.z*.79,TAU))
		var range3:=(Transform3D(spin,Vector3.ZERO)*bounds).size
		var tall:=size.y*(.807+.087*cos(i*3.805))
		var width:=minf(size.x*1.049/maxf(range3.x,range3.z),tall/range3.y)
		var stretch:=spin.scaled(Vector3(width,minf(tall/range3.y,width*1.43),width))
		batch.set_instance_transform(i,Transform3D(stretch,origin.position-stretch*pivot))
	var stacks:=MultiMeshInstance3D.new()
	stacks.name="MineralClusters"
	stacks.multimesh=batch
	stacks.layers=cards.front()[0].layers
	stacks.material_override=stone
	stacks.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	props.add_child(stacks)
	for row in cards:
		# Other descendants may be dormant source meshes from a previous
		# furniture pass. Record exactly which live surface we replaced.
		row[0].set_meta("cluster_source",true)
		row[0].hide()
