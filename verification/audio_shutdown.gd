extends RefCounted

## The fixed-FPS test loop can finish a scene before the real-time Dummy
## mixer has received its stop. Stop sources before waiting for audio ticks.
static func drain(tree: SceneTree) -> void:
	if tree.current_scene != null:
		tree.unload_current_scene()
		await tree.process_frame
	await load("res://scripts/async_assets.gd").release_abandoned()
	tree.paused = true
	for kind in ["AudioStreamPlayer", "AudioStreamPlayer2D", "AudioStreamPlayer3D"]:
		for player in tree.root.find_children("*", kind, true, false):
			player.stop()
	# Leave time for the mixer without advancing a new encounter or track.
	OS.delay_msec(160)
	await tree.process_frame
