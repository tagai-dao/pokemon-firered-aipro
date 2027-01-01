extends SceneTree
## Exercise a scene switch while the cape is waiting for the next build slice.
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var script = load("res://scripts/coast/headland.gd")
	var stage := Node3D.new()
	root.add_child(stage)
	for frames in [0, 1, 2, 3, 5]:
		var cape = script.new()
		stage.add_child(cape)
		for i in frames:
			await process_frame
		cape.free()
		await process_frame
		await process_frame
	var builder = load("res://scripts/world/world_builder.gd")
	for frames in [0, 1, 2, 3, 5]:
		var world = builder.new()
		world.map_file = "res://data/maps/pallet_town.json"
		world.frame_budget = 1
		stage.add_child(world)
		for i in frames:
			await process_frame
		world.free()
		await process_frame
		await process_frame
	print("WORLD_UNLOAD finished 5 exits")
	stage.queue_free()
	await process_frame
	print("CAPE_UNLOAD finished 5 exits")
	quit()
