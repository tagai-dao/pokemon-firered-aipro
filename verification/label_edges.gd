extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1280, 720)
	view.own_world_3d = true
	root.add_child(view)
	var camera := Camera3D.new()
	camera.position = Vector3(0,1.75,6)
	view.add_child(camera)
	camera.current = true
	var actor = load("res://scenes/creature.tscn").instantiate()
	actor.trainer_owned = true
	actor.owner_name = "Researcher"
	actor.species = "Squirtle"
	actor.position.x = camera.project_position(Vector2(75,360),6).x
	actor.process_mode = Node.PROCESS_MODE_DISABLED
	view.add_child(actor)
	var lbl: Label3D = actor.label
	print("initial ",lbl.text," ",lbl.get_aabb()," visible=",lbl.visible)
	var initially_hidden := not lbl.visible
	await process_frame
	await process_frame
	print("settled ",lbl.get_aabb()," visible=",lbl.visible)
	actor.refresh_label()
	var ok: bool = initially_hidden and not lbl.visible and lbl.get_aabb().size.x > 0.0
	for x in [640, 1205, 640, 75, 640]:
		actor.position.x = camera.project_position(Vector2(x,360),6).x
		actor.refresh_label()
		await process_frame
		print("screen x=", x, " box=",lbl.get_aabb()," visible=",lbl.visible)
		ok = ok and lbl.visible == (x == 640)
	for y in [45, 5, 45, 360, 675, 715, 675]:
		actor.position.y = camera.project_position(Vector2(640,y),6).y - lbl.position.y
		actor.refresh_label()
		await process_frame
		print("screen y=", y," visible=",lbl.visible)
		ok = ok and lbl.visible == (y > 5 and y < 715)
	# The same projected centre should fit a short name, but not a long one.
	actor.position = Vector3(camera.project_position(Vector2(91,360),6).x, 0, 0)
	actor.owner_name = ""
	actor.refresh_label()
	ok = ok and lbl.visible
	actor.owner_name = "Researcher"
	actor.refresh_label()
	ok = ok and not lbl.visible
	view.queue_free()
	await process_frame
	print("label edges ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
