extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	root.get_node("Settings").mobile_web = true
	var game = root.get_node("Game")
	var transitions = root.get_node("Transitions")
	var start := Time.get_ticks_msec()
	await transitions.go_to("res://scenes/world/overworld.tscn", "start", true)
	var streamer = get_first_node_in_group("zone_streamer")
	var player = game.get_player()
	if not streamer or streamer.active != "pallet_town" or not player or not player.controls_enabled:
		push_error("Arrival failed")
		quit(1)
		return
	var zone = streamer.loaded[streamer.active]
	var world = zone.get_node("World")
	print("Arrival ms ", Time.get_ticks_msec()-start, " decorated ", zone.is_decorated)
	if not zone.is_built or not world.terrain_complete:
		quit(1)
		return
	var pos: Vector3 = player.global_position
	for i in 600:
		await process_frame
		if zone.is_decorated and i >= 60 and streamer._loading.is_empty() and streamer._sprites_loading.is_empty() and streamer._pending.is_empty():
			break
	if not zone.is_decorated or player.global_position.y < pos.y - 2:
		quit(1)
		return
	await preload("compact.gd").settle(self)
	print("PASS mobile arrival and decoration")
	quit()
