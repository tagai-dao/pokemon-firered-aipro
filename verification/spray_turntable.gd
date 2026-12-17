extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var view = load("res://scripts/ui/item_model_preview.gd").new()
	root.add_child(view)
	view.size = Vector2(240,220)
	view.show_item("potion")
	var ok: bool = view._active_node != null and view._active_node == view._meshes.get("spray")
	ok = ok and is_equal_approx(view._camera.fov, 31.3)
	var key := view._stage.get_node("KeyLight") as DirectionalLight3D
	var fill := view._stage.get_node("FillLight") as DirectionalLight3D
	ok = ok and is_equal_approx(key.light_energy, 1.06) and is_equal_approx(fill.light_energy, 0.21)
	for extent in [Vector2(240,220), Vector2(320,260), Vector2(580,430)]:
		view.size = extent
		await process_frame
		var rendered: Vector2 = view._preview.size * view._preview.scale
		print("SPRAY bounds=", rendered, " grid=",view._stage.size)
		ok = ok and rendered.distance_to(extent) < 1.5
		ok = ok and absf(view._stage.size.x - minf(extent.x * 2, maxf(588, extent.x))) < 1.5
	for tick in 600:
		view._process(1.0 / 60.0)
		ok = ok and absf(view._yaw + 0.435) <= 0.046
	var drag := InputEventScreenDrag.new()
	drag.relative = Vector2(150,35)
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	view._gui_input(touch)
	view._gui_input(drag)
	touch.pressed = false
	view._gui_input(touch)
	var angle: float = view._yaw
	view._process(1.0)
	ok = ok and is_equal_approx(view._pitch, 0.315)
	ok = ok and angle > 1.5 and is_equal_approx(view._yaw,angle)
	for tick in 240:
		view._process(1.0 / 60.0)
	ok = ok and absf(view._yaw + 0.435) < 0.055
	ok = ok and absf(view._pitch) < 0.001
	print("SPRAY held=",angle," returned=",view._yaw)
	view.show_item("poke_ball")
	ok = ok and is_equal_approx(view._camera.fov, 33.0)
	ok = ok and is_equal_approx(key.light_energy, 0.94) and is_equal_approx(fill.light_energy, 0.29)
	ok = ok and key.rotation_degrees.is_equal_approx(Vector3(-34, -36, 0))
	view.size = Vector2(239,294)
	await process_frame
	ok = ok and is_equal_approx(view._camera.fov, 36.0)
	var start: float = view._yaw
	view._process(1.0)
	ok = ok and view._active_node != null and absf(view._yaw-start)>0.5
	touch.pressed = true
	view._gui_input(touch)
	view._gui_input(drag)
	var held: float = view._yaw
	drag.index = 1
	view._gui_input(drag)
	touch.index = 1
	touch.pressed = false
	view._gui_input(touch)
	view._process(4.0)
	print("BALL long touch drift=", view._yaw - held)
	ok = ok and is_equal_approx(view._yaw, held)
	touch.index = 0
	view._gui_input(touch)
	for tick in 120:
		view._process(1.0 / 60.0)
	print("BALL hold drift=",view._yaw-held," pitch=",view._pitch)
	ok = ok and is_equal_approx(view._yaw, held) and is_equal_approx(view._pitch, 0.315)
	for tick in 120:
		view._process(1.0 / 60.0)
	ok = ok and absf(angle_difference(held, view._yaw)) > 0.7 and absf(view._pitch) < 0.001
	view.free()
	print("SPRAY ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
