extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var game = root.get_node("Game")
	await game.start_checkpoint("pallet")
	root.get_node("Clock").set_time(0, 18, 41)
	var player = game.get_player()
	var rig = game.get_camera_rig()
	var buddy = await game.send_out(0)
	await create_timer(0.6).timeout
	if not is_instance_valid(buddy) or not buddy.is_in_group("companion"):
		printerr("Missing field partner")
		quit(1)
		return
	var props = load("res://scripts/world/props.gd")
	var count := 0
	for tree in props.faders_near(player.global_position, 32.0):
		if not tree.has_meta("solid_tree"):
			continue
		var mesh = tree.get_meta("solid_tree")
		var center: Vector3 = mesh.global_transform * mesh.get_aabb().get_center()
		var span: Vector3 = mesh.global_transform.basis.get_scale().abs() * mesh.get_aabb().size
		var edge := span.length() + 1.0
		for blocked in [true, false]:
			var foot := center + Vector3(0, -1, -edge)
			var offset := Vector3.ZERO if blocked else Vector3.RIGHT * edge
			player.global_position = foot + offset
			buddy.global_position = foot + offset + Vector3.RIGHT
			rig.global_position = foot + offset
			rig.camera.global_position = center + offset
			rig._fade_buildings(0.016)
			if (mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY) != blocked:
				printerr("Tree visibility mismatch at ", center, " blocked=", blocked)
				quit(1)
				return
		count += 1
		if count >= 32:
			break
	if count == 0:
		printerr("No solid trees tested")
		quit(1)
		return
	print("PASS Pallet dusk camera entry and recovery with companion, trees=", count)
	quit()
