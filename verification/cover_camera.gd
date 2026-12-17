extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	# Hold scene dependencies before threaded transitions on headless Godot.
	var _scene_overworld = load("res://scenes/world/overworld.tscn")
	var game = root.get_node("Game")
	await game.start_checkpoint("route1")
	var player = game.get_player()
	var rig = game.get_camera_rig()
	await create_timer(0.4).timeout
	var blocker := MeshInstance3D.new()
	blocker.mesh = BoxMesh.new()
	player.get_parent().add_child(blocker)
	blocker.global_position = rig.camera.global_position.lerp(player.global_position + Vector3.UP, 0.6)
	blocker.set_meta("tree_card", true)
	blocker.set_meta("height", 6.0)
	var footprint := Rect2(Vector2(blocker.position.x, blocker.position.z) - Vector2.ONE, Vector2(2, 2))
	blocker.set_meta("rect", footprint)
	blocker.set_meta("geoms", [blocker])
	load("res://scripts/world/props.gd").register_fader(blocker, footprint)
	rig._fade_buildings(0.1)
	if player._cover_meshes.is_empty() or player._cover_meshes[0].material_overlay == null:
		printerr("Missing trainer overlay")
		quit(1)
		return
	for mesh in player._cover_meshes:
		if mesh.name == &"ContactShadow":
			printerr("Shadow plane included in trainer silhouette")
			quit(1)
			return
	blocker.position.x += 20.0
	rig._fade_buildings(0.1)
	if player._cover_meshes[0].material_overlay != null:
		printerr("Overlay not released")
		quit(1)
		return
	blocker.queue_free()
	var zones = get_first_node_in_group("zone_streamer")
	zones.active = "pallet_town"
	player.global_position = Vector3(-7.5, 0, -12)
	rig._apply(2.0)
	if rig._house_shot < 0.9:
		printerr("Roof camera not active")
		quit(1)
		return
	player.global_position.x += 15.0
	player.global_position.z += 25.0
	rig._apply(2.0)
	if rig._house_shot > 0.01:
		printerr("Roof camera did not release")
		quit(1)
		return
	print("Cover camera and model overlay checks passed")
	quit()
