extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var cape = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/route_25.json"))
	for entry in cape.water:
		if not entry.shores.has_all(["w", "e", "n", "s"]):
			push_error("Incomplete Cape shoreline at %s" % [entry.rect])
			quit(1)
			return
	var world = load("res://scenes/world/overworld.tscn")
	var door = load("res://scenes/door.tscn")
	await root.get_node("Game").start_checkpoint("cape")
	await create_timer(1.0).timeout
	# The coast facade replaced RemasterGeometry/CapePorch. Its court and
	# moving doors must all participate in the same camera fade.
	var zone = get_first_node_in_group("zone_streamer").loaded.get("route_25")
	var cottages := get_nodes_in_group("coast_entrances").filter(func(w):
		return zone and zone.is_ancestor_of(w) and w._address == "sea_cottage")
	if not world or not door or cottages.size() != 1:
		push_error("Expected one Cape cottage, got %s" % cottages.size())
		quit(1)
		return
	var wall = cottages[0]
	var prop = wall.get_parent().get_parent()
	var porch = wall.find_child("Court", true, false) as MeshInstance3D
	var entrance = zone.get_node_or_null("Doors/Door_sea_cottage")
	var geoms = prop.get_meta("geoms", [])
	if wall.landmark != "skywatch" or not porch or not porch.is_visible_in_tree() or porch not in geoms \
	or not prop.has_meta("wall_body") or not entrance or wall._door != entrance or entrance.target_spawn != "r25_cottage_in" \
	or prop.get_node_or_null("RemasterGeometry/CapePorch") or not wall._leaf_w or not wall._leaf_e:
		push_error("Invalid Cape facade, collision, entrance or fade group")
		quit(1)
		return
	for leaf in [wall._leaf_w, wall._leaf_e]:
		if not geoms.any(func(part): return leaf == part or leaf.is_ancestor_of(part)):
			push_error("Cape door missing from fade group")
			quit(1)
			return
	var surfaces: int = porch.mesh.get_surface_count()
	print("CAPE surfaces=", surfaces)
	await preload("compact.gd").settle(self)
	quit(0 if surfaces > 0 and surfaces <= 10 else 1)
