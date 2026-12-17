extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var gallery = load("res://scripts/ui/trainer_gallery.gd").new()
	root.add_child(gallery)
	await process_frame
	var animator = gallery._portrait._model._animation
	for clip in ["Idle", "Run", "Ride", "Walk"]:
		var cycle: Animation = animator.get_animation(clip)
		var checked := 0
		for t in cycle.get_track_count():
			if cycle.track_get_type(t) != Animation.TYPE_ROTATION_3D:
				continue
			var bone := cycle.track_get_path(t).get_concatenated_subnames()
			if bone not in [&"LFingerC2", &"RFingerC2"]:
				continue
			var rot: Quaternion = cycle.track_get_key_value(t, 0)
			if (absf(rot.z) > 0.20) == (clip == "Idle"):
				checked += 1
		if checked != 2:
			printerr("Hand rotation mismatch ", clip)
			quit(1)
			return
	gallery._moves.select(2)
	gallery._pose(2)
	gallery._rotate(1.0)
	for i in 12:
		await process_frame
	if gallery._portrait._model._clip != &"Run" or gallery._portrait.pose_facing.is_equal_approx(Vector3.BACK):
		printerr("Gallery pose or yaw reset")
		quit(1)
		return
	gallery.queue_free()
	var studio = load("res://scripts/ui/portrait_studio.gd").new()
	root.add_child(studio)
	studio.show_mon(load("res://scripts/stats/mon.gd").create("Squirtle",5))
	await process_frame
	await process_frame
	if not studio.preview.portrait_ready() or studio._fallback.visible:
		printerr("Portrait did not replace fallback")
		quit(1)
		return
	studio.show_mon(null)
	studio.queue_free()
	var bag = load("res://scripts/ui/item_model_preview.gd").new()
	root.add_child(bag)
	bag.size = Vector2(320,320)
	for id in ["potion","poke_ball","super_potion"]:
		bag.show_item(id)
		await process_frame
		if not is_instance_valid(bag._active_node) or not bag._active_node.visible:
			printerr("Missing model ", id)
			quit(1)
			return
	bag.clear_item()
	bag.queue_free()
	await process_frame
	print("PASS portrait, gallery and bag switching")
	quit()
