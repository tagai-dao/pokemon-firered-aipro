extends RefCounted
## Optional WebGL check used by sprint_stream. Measure actual submissions,
## then restore the exported settings before exercising the road crossing.


# Compare the live collision, camera and door geometry with a build that
# still loads the full source meshes. Keep instance IDs out of the digest.
static func building_layout(tree, area: String, zone: Node) -> void:
	var rows := []
	var guides := 0
	var entrances := 0
	var markers := 0
	var valid := true
	var generated := zone.get_node_or_null("World/_Generated/Buildings")
	if generated:
		for prop in generated.get_children():
			if not prop.is_in_group("fade_building"):
				continue
			var row := [prop.name, prop.global_transform, prop.get_meta("rect"), prop.get_meta("height")]
			var pivot := prop.get_node_or_null("RemasterGeometry") as Node3D
			if pivot:
				row.append(pivot.global_transform)
			var body := prop.get_meta("wall_body") as StaticBody3D if prop.has_meta("wall_body") else null
			if body:
				for shape in body.get_children():
					if shape is CollisionShape3D and shape.shape is BoxShape3D:
						row.append([shape.global_transform, shape.shape.size])
			var source := prop.get_meta("_prop_source") as PackedScene if prop.has_meta("_prop_source") else null
			if source and source.resource_path.begins_with("res://data/web_geometry/buildings/"):
				guides += 1
				var hidden := 0
				for part in prop.find_children("*", "MeshInstance3D", true, false):
					if part.mesh is PlaceholderMesh and not part.visible:
						hidden += 1
				valid = valid and hidden > 0 and pivot != null and pivot.get_child_count() > 0
			rows.append(row)
	var portals := zone.get_node_or_null("Doors")
	if portals:
		for door in portals.get_children():
			if door is Node3D:
				rows.append([door.name, door.global_transform])
				if door is Marker3D:
					markers += 1
				else:
					entrances += 1
	tree.check(valid, "building guides hidden behind visible facades " + area)
	print("BUILDING_LAYOUT ", area, " buildings=", rows.size() - entrances - markers,
			" entrances=", entrances, " markers=", markers,
			" guides=", guides, " geometry=", var_to_str(rows).sha256_text())


static func verify(tree) -> void:
	await tree.frames(30)
	var near := []
	var mid := []
	var grass := []
	for m in tree.root.find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null:
			continue
		if m.mesh.resource_name.begins_with("ajisai_near_Mesh_"):
			near.append(m)
		elif m.mesh.resource_name.begins_with("ajisai_Mesh_"):
			mid.append(m)
	tree.check(not near.is_empty() and near.size() == mid.size(), "two flower levels per planting")
	var aligned := true
	for i in mini(near.size(), mid.size()):
		aligned = (aligned and near[i].transform == mid[i].transform and near[i].custom_aabb == mid[i].custom_aabb
			and near[i].visibility_range_end == 4.5 and mid[i].visibility_range_begin == 4.5)
	tree.check(aligned, "same flower bounds and switch point")
	var complete := true
	for patch in tree.get_nodes_in_group("tall_grass"):
		var tufts = patch.get_node("_gen_tufts")
		var shape = patch.get_node("_gen_shape")
		var reach: float = tufts.material_override.get_shader_parameter("fade_end")
		complete = (complete and reach == 52.0 and tufts.visibility_range_end >= reach + patch.size.length() * 0.5
			and shape.shape.size.x == patch.size.x and shape.shape.size.z == patch.size.y and not shape.disabled)
		grass.append([tufts, tufts.visibility_range_end, reach])
	tree.check(not grass.is_empty() and complete, "only cull grass after every tuft fades, keep collisions")
	var was_paused: bool = tree.paused
	tree.paused = true
	for original in [true, false]:
		for plant in near:
			plant.visibility_range_end = 6.45 if original else 4.5
		for plant in mid:
			plant.visibility_range_begin = 6.45 if original else 4.5
		for item in grass:
			item[0].visibility_range_end = 0.0 if original else item[1]
			item[0].material_override.set_shader_parameter("fade_end", 0.0 if original else item[2])
		for tick in 4:
			await RenderingServer.frame_post_draw
		var primitives := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		print("DETAIL ground=", grass.size(), " shrubs=", near.size(), " original_ranges=", original,
			" primitives=", primitives, " draws=", draws)
	tree.paused = was_paused
