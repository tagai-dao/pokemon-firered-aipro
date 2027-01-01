extends SceneTree
## Exercise the real bag in an isolated, unsaved session.
## godot --headless --fixed-fps 60 --path project --script ../verification/bag_catalog.gd
## Omit --headless for pixel checks. Pass -- <existing-directory> to keep sample screenshots.

const Items := preload("res://scripts/items.gd")

var bag
var view
var failures := 0
var rendered := 0
var checked_models := {}


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		print("FAIL BAG ", detail)


func _visible_meshes() -> Array:
	return view._pivot.find_children("*", "MeshInstance3D", true, false).filter(
		func(node): return node.is_visible_in_tree())


func _check_framing(id: String, node: MeshInstance3D) -> void:
	if checked_models.has(node):
		return
	checked_models[node] = true
	var camera := view._camera as Camera3D
	var to_pivot: Transform3D = view._pivot.global_transform.affine_inverse() * node.global_transform
	var vertices := PackedVector3Array()
	for surface in node.mesh.get_surface_count():
		vertices.append_array(node.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
	_check(not vertices.is_empty() and camera.is_current(), id + " invalid stage")
	# Sample full-size items at both drag limits, independently of the entrance animation.
	for pitch in [-0.45, 0.0, 0.45]:
		for step in 8:
			var turn := Basis.from_euler(Vector3(pitch, step * TAU / 8.0, 0))
			var transform := Transform3D(turn, Vector3.ZERO) * to_pivot
			for point in vertices:
				if not camera.is_position_in_frustum(transform * point):
					_check(false, id + " clipped at pitch=%s step=%d" % [pitch, step])
					return


func _check_item(id: String) -> void:
	_check(bag._list.selected_id() == id and view._current_id == id, id + " selection")
	_check(view._preview.is_visible_in_tree() and view._shadow.visible, id + " stage")
	var visible := _visible_meshes()
	_check(not visible.is_empty(), id + " no visible model")
	for node in visible:
		_check(node.mesh != null and node.mesh.get_surface_count() > 0, id + " empty mesh")
		if node.mesh != null:
			_check_framing(id, node)
	if id == "pokedex":
		_check(view._pokedex_node != null and view._active_node == view._pokedex_node, id + " scene")
		for node in visible:
			_check(view._pokedex_node.is_ancestor_of(node), id + " retained " + str(node.name))
		return

	var meta := Items.item(id)
	var style: Dictionary = meta.get("icon", view.INGREDIENT_STYLES.get(id, {}))
	var shape: String = style.get("shape", "")
	var tint: String = style.get("color", "")
	var prefix := "tint_mat"
	if meta.category == "balls":
		shape = id
		tint = meta.top
		prefix = "top_mat"
	elif meta.category == "tm":
		shape = "tm"
	var model := view._meshes.get(shape) as MeshInstance3D
	_check(model != null and model == view._active_node and visible == [model], id + " expected " + shape)
	if model == null or model.mesh == null:
		return
	var found := false
	for i in model.mesh.get_surface_count():
		var source := model.mesh.surface_get_material(i)
		if source == null or not source.resource_name.to_lower().begins_with(prefix):
			continue
		found = true
		var mat := model.get_active_material(i)
		var actual: Color = mat.get_shader_parameter("tint") if mat is ShaderMaterial else mat.albedo_color
		_check(actual.is_equal_approx(Color(tint)), id + " stale tint " + str(actual))
	_check(found, id + " missing color surface")


func _check_render(id: String, sample: bool) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = view._stage.get_texture().get_image()
	if image == null or image.is_empty():
		_check(false, id + " no rendered image")
		return
	# A contact shadow alone cannot pass this check (opacity is at most 0.42).
	var solid := 0
	for y in range(0, image.get_height(), 8):
		for x in range(0, image.get_width(), 8):
			if image.get_pixel(x, y).a > 0.8:
				solid += 1
	_check(solid > 30, id + " missing rendered model")
	rendered += 1
	var args := OS.get_cmdline_user_args()
	if sample and not args.is_empty():
		var path := args[0].path_join(id + ".png")
		_check(root.get_texture().get_image().save_png(path) == OK, "capture " + id)


func _run() -> void:
	load("res://scripts/state/save_game.gd").enabled = false
	root.get_node("Debug").fps_on = false
	root.size = Vector2i(1280, 720)
	var game = root.get_node("Game")
	game.state.reset_new_game()
	game.state.bag.clear()
	var ids := Items.all_ids()
	for id in ids:
		game.state.bag[id] = 1
	bag = load("res://scripts/ui/bag_panel.gd").new()
	root.add_child(bag)
	bag.open()
	game.menu_open = true
	view = bag._item_preview
	for frame in 12:
		await process_frame

	var visited := {}
	var graphics := DisplayServer.get_name() != "headless"
	for p in Items.POCKETS.size():
		var pocket: String = Items.POCKETS[p][0]
		var tab := InputEventMouseButton.new()
		tab.button_index = MOUSE_BUTTON_LEFT
		tab.position = bag._tabs.get_global_transform_with_canvas() * bag._tabs.tab_rects()[p].get_center()
		tab.global_position = tab.position
		tab.pressed = true
		root.push_input(tab, true)
		await process_frame
		tab.pressed = false
		root.push_input(tab, true)
		var expected := ids.filter(func(id): return Items.pocket_of(id) == pocket)
		_check(bag.pocket == p and not expected.is_empty(), pocket + " tab")
		if bag.pocket != p:
			bag.set_pocket(p)
		for i in expected.size():
			if i > 0:
				bag.step_item(1)
			await process_frame
			_check_item(expected[i])
			if graphics:
				var sample: bool = i == 0 or expected[i] in ["pokedex", "nugget", "ether", "great_ball"]
				if sample:
					for frame in 10:
						await process_frame
				await _check_render(expected[i], sample)
			visited[view._current_id] = true
		print("BAG ", pocket, " items=", expected.size())
	_check(visited.size() == ids.size() and visited.has_all(ids), "incomplete catalog")
	_check(not graphics or rendered == ids.size(), "incomplete render pass")

	# Change categories during a drag, then send a late event from the old finger.
	var touch := InputEventScreenTouch.new()
	touch.index = 2
	touch.pressed = true
	touch.position = view.get_global_transform_with_canvas() * Vector2(-12, 20)
	root.push_input(touch, true)
	_check(view._touch_index == -1, "captured touch outside the preview")
	touch.pressed = false
	root.push_input(touch, true)
	touch.position = view.get_global_transform_with_canvas() * (view.size * 0.5)
	bag._dialog.show()
	touch.pressed = true
	root.push_input(touch, true)
	_check(view._touch_index == -1, "captured touch behind modal")
	touch.pressed = false
	root.push_input(touch, true)
	bag._dialog.hide()
	touch.pressed = true
	var drag := InputEventScreenDrag.new()
	drag.index = touch.index
	drag.relative = Vector2(110, 38)
	drag.position = touch.position + drag.relative
	root.push_input(touch, true)
	await process_frame
	root.push_input(drag, true)
	await process_frame
	_check(view._touch_index == touch.index and view._pitch > 0.3, "drag did not reach preview")
	bag.set_pocket(0)
	root.push_input(drag, true)
	touch.pressed = false
	root.push_input(touch, true)
	await process_frame
	_check(view._touch_index == -1 and is_zero_approx(view._pivot.rotation.x), "stale drag after switch")
	_check_item("potion")
	bag._on_search_changed("__no_match__")
	_check(view._active_node == null and _visible_meshes().is_empty(), "model retained on empty search")
	_check(not view._preview.visible and not view._shadow.visible, "stage retained on empty search")
	bag._on_search_changed("")
	_check_item("potion")
	touch.pressed = true
	root.push_input(touch, true)
	_check(view._touch_index == touch.index, "new gesture after clearing search")
	bag.hide()
	game.menu_open = false
	touch.pressed = false
	root.push_input(touch, true)
	_check(view._touch_index == -1 and not view.is_processing_input(), "closed preview retained touch")
	_check(not view.is_processing() and view._stage.render_target_update_mode == SubViewport.UPDATE_DISABLED,
		"closed preview still running")
	bag.open()
	_check(view.is_processing_input() and view.is_processing() and view._stage.render_target_update_mode != SubViewport.UPDATE_DISABLED,
		"preview did not restart")
	_check_item("potion")
	bag.hide()
	bag.queue_free()
	for frame in 16:
		await process_frame
	print("BAG CATALOG ", "PASS" if failures == 0 else "FAIL", " items=", visited.size(),
		" pockets=", Items.POCKETS.size(), " models=", checked_models.size(), " rendered=", rendered,
		" errors=", failures)
	await preload("audio_shutdown.gd").drain(self)
	quit(0 if failures == 0 else 1)
