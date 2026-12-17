extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var failed := false
	for path in ["front/main_menu", "front/save_slots_menu", "ui/pause_menu"]:
		var menu = load("res://scripts/" + path + ".gd").new()
		root.add_child(menu)
		menu.set_anchors_preset(Control.PRESET_TOP_LEFT)
		if path == "front/main_menu":
			menu.open({}, true)
		elif path.begins_with("front"):
			menu.open([])
		else:
			menu.open()
		for dims in [Vector2(1280, 2770), Vector2(1280, 1400), Vector2(1280, 720)]:
			menu.size = dims
			for frame in 30:
				await process_frame
			var a: Rect2 = menu._win.get_global_rect()
			var other = menu.card if path == "front/main_menu" else menu._side_win if path.begins_with("front") else menu._footer_pill
			var b: Rect2 = other.get_global_rect()
			if not other.visible:
				b = Rect2(Vector2.ZERO, Vector2.ONE)
			var ok := Rect2(Vector2.ZERO, dims).encloses(a) and Rect2(Vector2.ZERO, dims).encloses(b) and not a.intersects(b)
			if dims.y > 2000:
				ok = ok and a.size.x > dims.x * 0.6
			print("PASS " if ok else "FAIL ", path, dims, a, b)
			failed = failed or not ok
		if menu.has_method("close"):
			menu.close()
		menu.queue_free()
		await process_frame
	quit(1 if failed else 0)
