extends SceneTree
## Use the same shipped checkpoint, weather seed and input-free camera for each comparison.
## godot --path project --audio-driver Dummy --resolution 1280x720 --script ../verification/coast_compare.gd -- /tmp/coast

var game: Node
var directory: String
var player: Node3D

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	directory = args[0] if args.size() else "/tmp/coast"
	DirAccess.make_dir_recursive_absolute(directory)
	TranslationServer.set_locale("zh_CN")
	var hold := load("res://scenes/world/overworld.tscn")
	game = root.get_node("Game")
	load("res://scripts/state/save_game.gd").enabled=false
	var dbg := root.get_node("Debug")
	dbg.fps_on = false
	dbg.no_encounters = true
	dbg.no_trainers = true
	seed(1703)
	var checkpoints := ["pallet","route1","viridian"]
	if args.has("pewter"):
		checkpoints.append("pewter")
	for checkpoint in checkpoints:
		if args.size() > 1 and not args.has(checkpoint):
			continue
		await game.start_checkpoint(checkpoint)
		root.get_node("Clock").set_time(0, 12, 0)
		current_scene.get_node("TimeOfDay").apply_period("midday", 0.0)
		player = game.get_player()
		if not game.is_out(0):
			await game.send_out(0, player.global_position + Vector3.LEFT * 1.2)
		await create_timer(4.2).timeout
		await _shot(checkpoint, player.global_position)
		if checkpoint in ["viridian","pewter"] and args.has("exterior"):
			for door_node in get_nodes_in_group("coast_entrances"):
				if not is_instance_valid(door_node) or absf(door_node.global_position.z - player.global_position.z) > 64.:
					continue
				if door_node.landmark not in ["teahouse","clinic","museum","arena","academy"]:
					continue
				var key := String(checkpoint) + "_" + String(door_node.landmark)
				print("COAST_PORTAL ",key," ",door_node.global_position)
				await _shot(key,door_node.global_position+Vector3(0,.032,3.88))
				if door_node.landmark in ["museum","academy","arena"]:
					await _shot(key + "_gate",door_node.global_position+Vector3(0,.032,1.189))
		if checkpoint == "viridian" and args.has("exterior"):
			await _shot("orchard",Vector3(5.8,.04,-137.82))
			await _shot("produce",Vector3(13.62,.04,-137.13))
			await _shot("square",Vector3(10.25,.04,-133.2))
			if args.has("profile"):
				await _profile()
		if checkpoint == "pallet":
			await _shot("crossroads", Vector3(0,0.02,5))
			await _shot("institute", Vector3(7.2,0.02,8.25))
			if args.has("exterior"):
				for entrance in get_nodes_in_group("coast_entrances"):
					print("COAST_PORTAL ", entrance.get_parent().get_parent().name, " ", entrance.global_position, " ", entrance.get_parent().get_parent().get_meta("wall_bounds"))
				await _shot("foyer",Vector3(7.2,.02,13.9))
				await _shot("residence",Vector3(-6.97,.02,.13))
				await _shot("open", Vector3(7.2,0.02,4.62))
				await _shot("rival", Vector3(6.7,0.02,-3.38))
				await _shot("behind", Vector3(7.55,0.02,-1.58))
			await _shot("verge", Vector3(0,0.02,-10.0))
			root.get_node("Clock").set_time(0, 20, 0)
			current_scene.get_node("TimeOfDay").apply_period("night", 0.0)
			await _shot("night", Vector3(0,0.02,5))
	for kind in ["AudioStreamPlayer","AudioStreamPlayer2D","AudioStreamPlayer3D"]:
		for sound in root.find_children("*",kind,true,false):sound.stop()
	await create_timer(.35,true,false,true).timeout
	quit()

func _shot(label: String, at: Vector3) -> void:
	player.global_position = at
	player.reset_physics_interpolation()
	var rig = game.get_camera_rig()
	rig.snap()
	await create_timer(1.3).timeout
	var frame_times: Array[int] = []
	for i in 20:
		var t := Time.get_ticks_usec()
		await process_frame
		frame_times.push_back(Time.get_ticks_usec() - t)
	frame_times.sort()
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	var err := im.save_png(directory.path_join(label + ".png"))
	assert(err == OK)
	print("COAST_CAPTURE ", label, " ", player.global_position, " ", im.get_size(), " ", RenderingServer.get_current_rendering_method(), " calls=", int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), " primitives=", int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)), " median_us=", frame_times[10], " p95_us=", frame_times[18])
func _profile() -> void:
	# Test-only isolation. Measure the actual viewport cost of each loaded
	# neighbourhood, and then its heaviest branches, one at a time.
	await create_timer(1.5).timeout
	var loader := get_first_node_in_group("zone_streamer")
	for zone in loader.loaded:
		var pivot := loader.loaded[zone] as Node3D
		if not is_instance_valid(pivot) or not pivot.visible:
			continue
		var diff := await _isolate(pivot)
		print("COAST_ZONE ",zone," ",diff)
		if diff<200:
			continue
		var leaves: Array[Node] = pivot.get_children()
		while not leaves.is_empty():
			var part: Node = leaves.pop_front()
			if not is_instance_valid(part) or not part is Node3D or not part.visible:
				continue
			if part.get_child_count()==0:
				continue
			if part.get_child_count()<8 and part.get_parent()!=pivot and part.name!="World" and part.get_parent().name!="World":
				continue
			var sub := await _isolate(part)
			if sub > 60:
				print("COAST_BRANCH ",part.get_path()," ",sub," children ",part.get_child_count())
				if part.get_child_count()<36:
					leaves.append_array(part.get_children())


func _isolate(part: Node3D) -> int:
	await RenderingServer.frame_post_draw
	var n := root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	part.hide()
	await RenderingServer.frame_post_draw
	var diff := n-root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	part.show()
	await RenderingServer.frame_post_draw
	return diff
