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
		if path == "ui/pause_menu":
			var touch = root.get_node("Touch")
			touch.visible = true
			menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			for dims in [Vector2i(844, 390), Vector2i(390, 844), Vector2i(1280, 720)]:
				root.size = dims
				for frame in 4:
					await process_frame
				var rect: Rect2 = menu._win.get_global_rect()
				var clear := root.get_visible_rect().encloses(rect) and not rect.intersects(touch.b_rect())
				clear = clear and not rect.intersects(touch.a_rect()) and not menu._footer_pill.visible
				for i in 4:
					clear = clear and not rect.intersects(touch.dpad_rect(i))
				print("PASS " if clear else "FAIL ", "touch menu ", dims, rect)
				failed = failed or not clear
			touch.visible = false
			await process_frame
			await process_frame
			var restored: bool = menu._footer_pill.visible and menu._win.scale.is_equal_approx(Vector2.ONE)
			restored = restored and is_equal_approx(menu._win.get_global_rect().end.x, 1256.0)
			print("PASS " if restored else "FAIL ", "keyboard restored after touch")
			failed = failed or not restored
		if menu.has_method("close"):
			menu.close()
		menu.queue_free()
		await process_frame
	await preload("audio_shutdown.gd").drain(self)
	quit(1 if failed else 0)
