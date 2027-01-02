extends SceneTree
## Exercise the actual Saffron rows, including the authored jitter and yaw.

var failures := 0


func _initialize() -> void:
	ProjectSettings.set_setting("aipro/league_online_enabled", false)
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		if failures < 5:
			printerr("FAIL tree lines ", label)


func _run() -> void:
	var snapshots := []
	var sizes := []
	var states := []
	var timings := []
	for reference in [true, false]:
		var world = load(get_script().resource_path.get_base_dir().path_join("tree_line_rows.gd")).new()
		world.reference = reference
		world.map_file = "res://data/maps/saffron_city.json"
		world.frame_budget = 0
		world.data = world._read_build_map(world.map_file)
		world._rng.seed = hash(world.map_file)
		world._root = Node3D.new()
		world.add_child(world._root)
		root.add_child(world)
		var started := Time.get_ticks_usec()
		await world._tree_lines()
		timings.append(Time.get_ticks_usec() - started)
		states.append(world._rng.state)
		var group: Node = world._root.get_node("TreeLines")
		sizes.append(group.find_children("*", "", true, false).size())
		_check(group.find_children("*", "CollisionShape3D", true, false).is_empty(), "passable rows")
		var snapshot := []
		for item in group.get_children():
			if not item.has_meta("solid_tree"):
				continue
			var tree := item.get_meta("solid_tree") as MeshInstance3D
			_check(tree.is_visible_in_tree() and item.is_in_group("leaf_source"), "visible leaf source")
			_check(item.get_meta("geoms") == [tree], "camera geometry")
			_check((tree != item) == reference, "eligible billboard replacement")
			snapshot.append([tree.mesh, tree.global_transform, item.get_meta("rect"),
					tree.visibility_range_end, tree.cast_shadow])
		snapshots.append(snapshot)
		world.free()
		load("res://scripts/world/props.gd").trim_unused()
	var count: int = snapshots[0].size()
	_check(count > 1000 and count == snapshots[1].size(), "same row population")
	_check(states[0] == states[1], "same generator state")
	_check(sizes[1] == count and sizes[0] > count, "removed hidden models")
	var max_error := 0.0
	for i in mini(count, snapshots[1].size()):
		var a: Array = snapshots[0][i]
		var b: Array = snapshots[1][i]
		_check(a[0] == b[0] and a[3] == b[3] and a[4] == b[4], "mesh and rendering")
		var first: Transform3D = a[1]
		var second: Transform3D = b[1]
		max_error = maxf(max_error, first.origin.distance_to(second.origin))
		for axis in 3:
			max_error = maxf(max_error, first.basis[axis].distance_to(second.basis[axis]))
		max_error = maxf(max_error, a[2].position.distance_to(b[2].position))
		max_error = maxf(max_error, a[2].size.distance_to(b[2].size))
	_check(max_error < 0.0002, "size and placement")
	print("TREE_LINES count=", count, " nodes=", sizes, " max_error=", max_error,
			" usec=", timings, " failures=", failures)
	quit(1 if failures else 0)
