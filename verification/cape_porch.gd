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
	var cottage = current_scene.find_child("SeaCottage", true, false)
	var porch = cottage.get_node_or_null("RemasterGeometry/CapePorch") if cottage else null
	if not world or not door or not porch or not porch in cottage.get_meta("geoms", []):
		push_error("Cape porch missing or outside fade group")
		quit(1)
		return
	print("CAPE surfaces=",porch.mesh.get_surface_count())
	quit(0 if porch.mesh.get_surface_count() <= 10 else 1)
