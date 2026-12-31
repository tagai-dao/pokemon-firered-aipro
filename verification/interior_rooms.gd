extends SceneTree

var _failed := 0
var _count := 0


func _initialize() -> void:
	call_deferred("_run")


func _scan(path: String) -> PackedStringArray:
	var files := PackedStringArray()
	for file in DirAccess.get_files_at(path):
		if file.ends_with(".tscn"):
			files.append(path.path_join(file))
	for folder in DirAccess.get_directories_at(path):
		files.append_array(_scan(path.path_join(folder)))
	return files


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	# The standalone room scan has no player. The daily tower profile flow
	# is exercised only when entering with a player via the game's transitions.
	var game := root.get_node("Game")
	game.flags["daily_profile"] = true
	for path in _scan("res://scenes/interiors"):
		print("ROOM ", path)
		var packed := load(path) as PackedScene
		var scene := packed.instantiate() if packed else null
		if scene == null:
			printerr("ROOM FAILED ", path)
			_failed += 1
			continue
		_count += 1
		world.add_child(scene)
		await process_frame
		# Flush deferred shader updates before disposing an entire room. In a
		# headless scan there is no automatic draw between these two events.
		if DisplayServer.get_name()=="headless":
			RenderingServer.force_draw(false)
		scene.queue_free()
		await process_frame
	print("ROOMS ", _count, " loaded; ", _failed, " failed")
	quit(1 if _failed > 0 else 0)
