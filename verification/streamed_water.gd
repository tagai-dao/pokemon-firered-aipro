extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	# Hold scene dependencies before threaded transitions on headless Godot.
	var _scene_overworld = load("res://scenes/world/overworld.tscn")
	var game = root.get_node("Game")
	await game.start_checkpoint("route19_surf")
	var ground = get_first_node_in_group("ground_holes")
	var water = load("res://scripts/world/water.gd")
	var zone = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/route_19.json"))
	var rects := []
	for body in water.bodies(zone.water, "route_19"):
		rects.append_array(water.body_holes(body))
	# Simulate an initial pack without coastal data, followed by two loads.
	ground.set_holes([])
	ground.include_water(rects)
	var first = ground._land
	ground.include_water(rects)
	if rects.is_empty() or first == null or first != ground._land:
		printerr("Missing water data or duplicate collision rebuild")
		quit(1)
		return
	for part in ground._base_parts:
		if part.has_point(Vector2(367, 191)):
			printerr("Grass still covers the Route 19 channel")
			quit(1)
			return
	print("PASS Route 19 late water load and duplicate registration")
	await preload("audio_shutdown.gd").drain(self)
	quit()
