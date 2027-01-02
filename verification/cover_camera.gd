extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	# Hold scene dependencies before threaded transitions on headless Godot.
	var _scene_overworld = load("res://scenes/world/overworld.tscn")
	# The dummy renderer can race mesh allocation during a fast checkpoint
	# change. Warm just the route and its nearby zones on the main thread.
	# Keep all masks, real meshes, collision bodies and camera checks active.
	var warm: Array[Resource] = []
	if DisplayServer.get_name()=="headless":
		var builder=load("res://scripts/world/world_builder.gd")
		for zone in ["route_1","pallet_town","pallet_woods","route_21","windward_cape"]:
			var file:String="res://data/maps/"+zone+".json"
			if not FileAccess.file_exists(file):continue
			var spec=JSON.parse_string(FileAccess.get_file_as_string(file))
			for path in builder._model_paths(spec):
				if ResourceLoader.exists(path):warm.append(load(path))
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
	# Include a rotated canopy in the sight query even when the registered
	# trunk is in another cell. Moving away must restore a previously hidden tree.
	var tree := MeshInstance3D.new()
	tree.mesh = BoxMesh.new()
	tree.rotation.y = 0.61
	tree.scale = Vector3(1.8, 2.1, 1.7)
	player.get_parent().add_child(tree)
	tree.global_position = rig.camera.global_position.lerp(player.global_position + Vector3.UP, 0.6)
	tree.set_meta("solid_tree", tree)
	var props = load("res://scripts/world/props.gd")
	props.register_fader(tree, Rect2(tree.global_position.x + 10.0, tree.global_position.z, 0.1, 0.1))
	rig._fade_buildings(0.1)
	if tree.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
		printerr("Solid tree still blocks the trainer")
		quit(1)
		return
	var shift := Vector3.RIGHT * 32.0
	rig.global_position += shift
	player.global_position += shift
	rig._fade_buildings(0.1)
	if tree.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
		printerr("Tree left hidden after leaving sight cells")
		quit(1)
		return
	rig.global_position -= shift
	player.global_position -= shift
	tree.queue_free()
	# The short orbit now cuts away the actual obstructing facade instead of
	# pitching the camera above every house in town. Exercise both directions
	# with a streamed building, its original meshes and the real wall body.
	await game.start_checkpoint("pallet")
	await create_timer(.65).timeout
	player = game.get_player()
	rig = game.get_camera_rig()
	var house := _closest_house(player.global_position)
	if not is_instance_valid(house):
		printerr("No registered Pallet Town house with a wall body")
		quit(1)
		return
	var box: AABB = house.get_meta("wall_bounds")
	var body: StaticBody3D = house.get_meta("wall_body")
	var meshes: Array = house.get_meta("geoms")
	var shapes := body.find_children("*", "CollisionShape3D", true, false)
	if meshes.is_empty() or shapes.is_empty():
		printerr("No facade meshes or collisions")
		quit(1)
		return
	var original_transform := body.global_transform
	for behind in [false, true, false]:
		var z := box.position.z - .95 if behind else box.end.z + 1.2
		player.global_position = Vector3(box.get_center().x, box.position.y + .02, z)
		player.reset_physics_interpolation()
		rig._user_yaw = 0.
		rig.snap()
		rig._apply(2.0)
		rig._fade_buildings(.1)
		var expected := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if behind else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var valid := body.is_inside_tree() and body.global_transform.is_equal_approx(original_transform)
		for shape: CollisionShape3D in shapes:
			valid = valid and not shape.disabled and shape.shape != null
		for mesh: MeshInstance3D in meshes:
			valid = valid and mesh.cast_shadow == expected
		if house.has_meta("coast_label"):
			valid = valid and house.get_meta("coast_label").visible != behind
		print("COVER behind=",behind," masked=",house.get_meta("cut_away",false),
			" meshes=",meshes.size()," shapes=",shapes.size()," eye=",rig.camera.global_position," wall=",box)
		if not valid or bool(house.get_meta("cut_away", false)) != behind:
			printerr("Building visibility, shadow or collision mismatch")
			quit(1)
			return
	print("Cover camera and model overlay checks passed")
	# Unload the streamed street first so pending mesh and audio requests
	# can finish while the test tree still processes frames.
	unload_current_scene()
	await process_frame
	await load("res://scripts/async_assets.gd").release_abandoned()
	await preload("compact.gd").settle(self)
	quit()


func _closest_house(point: Vector3) -> Node3D:
	var best: Node3D
	var distance := INF
	for prop: Node3D in load("res://scripts/world/props.gd").faders_near(point, 24.):
		if not prop.has_meta("wall_bounds") or not prop.has_meta("wall_body") or not prop.is_inside_tree():
			continue
		var bounds: AABB = prop.get_meta("wall_bounds")
		var score := bounds.get_center().distance_squared_to(point)
		if score < distance:
			best = prop
			distance = score
	return best
