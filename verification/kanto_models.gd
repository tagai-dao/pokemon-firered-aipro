extends SceneTree

var failed := false

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("CHECK FAILED: ", label)
		failed = true

func save_picture(label: String) -> void:
	if not OS.get_cmdline_user_args().has("screenshot"):
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("/tmp/pba-kanto-%s.png" % label)

func run() -> void:
	var model_visual = load("res://scripts/aipro_model_visual.gd")
	var sprites = load("res://scripts/pokemon_sprites.gd")
	var species: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/species.json"))
	var count := 0
	for name in species:
		var record: Variant = species[name]
		if not record is Dictionary or int(record.get("dex_no", 0)) not in range(1, 152):
			continue
		var sprite := Sprite3D.new()
		root.add_child(sprite)
		var target: float = model_visual.pokemon_height(name, sprites.spec(name).visible_m)
		var model: Node3D = model_visual.attach(sprite, name, target)
		check(is_instance_valid(model), "load model for " + name)
		if is_instance_valid(model):
			var meshes := model.find_children("*", "MeshInstance3D", true, false)
			check(not meshes.is_empty() and meshes[0].mesh != null, name + " has renderable geometry")
			if name == "Charizard":
				var layers := meshes.filter(func(m): return m.has_meta("tail_fire"))
				check(layers.size() == 2, "tail uses two luminous layers")
				for layer in layers:
					var mat: ShaderMaterial = layer.get_active_material(0)
					check(mat.get_shader_parameter("title_flame") == true, "animated fire material")
					var arrays: Array = layer.mesh.surface_get_arrays(0)
					check(arrays[Mesh.ARRAY_TEX_UV2].size() == arrays[Mesh.ARRAY_VERTEX].size(), "each flame vertex has rest height")
					check(arrays[Mesh.ARRAY_BONES] != null, "fire keeps skin")
			var bounds: AABB = rendered_bounds(model.get_node("Motion"))
			check(absf(bounds.size.y - target) < 0.01, name + " matches the configured display height")
			check(absf(bounds.position.y) < 0.01, name + " rests at the visual ground anchor")
			model.set_enabled(true)
			if name == "Raichu":
				check_raichu_stance(model, target)
			else:
				var center := bounds.get_center()
				check(Vector2(center.x, center.z).length() < 0.01, name + " is centered on its world position")
			for pose in [&"Idle", &"Walk", &"Run", &"Fly", &"Attack", &"Swipe", &"Cast", &"Lunge", &"Hurt"]:
				model.pose(Vector3.FORWARD, pose, 0.016, 0.5 if pose in [&"Attack", &"Swipe", &"Cast", &"Lunge", &"Hurt"] else -1.0)
			check(sprite.layers == 0 and model.visible, name + " activates model")
			model.set_enabled(false)
			check(sprite.layers == 1 and not model.visible, name + " can restore sprite")
			count += 1
		sprite.free()
	check(count == 151, "all 151 Kanto species resolved")
	print("KANTO_MODELS ", count)
	var game = root.get_node("Game")
	var debug = root.get_node("Debug")
	debug.fps_on = false
	debug.no_encounters = true
	debug.no_trainers = true
	await game.start_checkpoint("mount")
	root.get_node("Clock").set_time(0, 12, 0)
	var p = game.get_player()
	check(p.mount_up(1), "original Arcanine mount starts")
	p.debug_move = Vector2(0, -1)
	await create_timer(0.45).timeout
	p.debug_move = Vector2.ZERO
	check(p.mount != null and p.mount.uses_model() and p.mount.sprite.layers == 0, "Arcanine mount model active")
	check(p.sprite.layers == 0 and p.sprite.get_node("AIPROModel")._clip == &"Ride", "trainer Ride clip active")
	await save_picture("arcanine")
	p.dismount(true)
	await create_timer(0.22).timeout
	check(p.mount == null and p.sprite.get_node("AIPROModel")._clip == &"Idle", "original dismount restores standing pose")
	# Start the independent surf fixture without carrying a Route 1 cutscene into it.
	game.state.reset_new_game()
	await game.start_checkpoint("route19_surf")
	root.get_node("Clock").set_time(0, 12, 0)
	p = game.get_player()
	check(p.mount_up(0), "original Lapras mount starts with Soul Badge")
	p.debug_move = Vector2(0, 1)
	for i in range(32):
		if p.mount != null and p.mount.water_contact():
			break
		await create_timer(0.1).timeout
	p.debug_move = Vector2.ZERO
	check(p.mount != null and p.mount.uses_model() and p.mount.water_contact(), "Lapras model reaches water through original collision and Surf rules")
	await save_picture("lapras")
	print("KANTO_RIDES ", not failed)
	quit(1 if failed else 0)

func check_raichu_stance(model: Node3D, target: float) -> void:
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	check(not skeletons.is_empty(), "Raichu skeleton")
	if skeletons.is_empty():
		return
	var skeleton := skeletons[0] as Skeleton3D
	var left := skeleton.find_bone("LFoot")
	var right := skeleton.find_bone("RFoot")
	var tail := skeleton.find_bone("Tail9")
	check(mini(left, mini(right, tail)) >= 0, "Raichu feet and tail")
	if mini(left, mini(right, tail)) < 0:
		return
	for k in [1.0, 0.6]:
		model.set_cast_multiplier(k)
		for direction in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			model.pose(direction, &"Idle", 1.0)
			var feet := (skeleton.to_global(skeleton.get_bone_global_pose(left).origin)
					+ skeleton.to_global(skeleton.get_bone_global_pose(right).origin)) * 0.5
			var delta := feet - model.global_position
			check(Vector2(delta.x, delta.z).length() < 0.02, "Raichu stands on its marker")
			check(absf(delta.y) < target * k * 0.12, "Raichu feet near ground")
			var behind := skeleton.to_global(skeleton.get_bone_global_pose(tail).origin) - feet
			check(behind.dot(direction) < -target * k * 0.5, "Raichu tail trails its facing")
	model.set_cast_multiplier(1.0)


# Inspect actual rest-pose vertices independently of the runtime fitting code.
# Raw mesh AABBs omit joint transforms and can mask incorrect bind scales.
func rendered_bounds(motion: Node3D) -> AABB:
	var bounds := AABB()
	var first := true
	for mesh: MeshInstance3D in motion.find_children("*", "MeshInstance3D", true, false):
		if not mesh.mesh or not mesh.visible:
			continue
		var binds: Array[Transform3D] = []
		var skeleton := mesh.get_node_or_null(mesh.skeleton) as Skeleton3D
		if mesh.skin != null and skeleton != null:
			for i in mesh.skin.get_bind_count():
				var bone := mesh.skin.get_bind_bone(i)
				if bone < 0:
					bone = skeleton.find_bone(mesh.skin.get_bind_name(i))
				check(bone >= 0, "skin references a valid bone")
				if bone < 0:
					return AABB()
				binds.append(skeleton.get_bone_global_rest(bone) * mesh.skin.get_bind_pose(i))
		for surface in mesh.mesh.get_surface_count():
			var arrays := mesh.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones = arrays[Mesh.ARRAY_BONES]
			var weights = arrays[Mesh.ARRAY_WEIGHTS]
			var stride := 0 if bones == null or binds.is_empty() else int(bones.size() / vertices.size())
			for i in vertices.size():
				var point := Vector3.ZERO if stride else vertices[i]
				for j in stride:
					var index := i * stride + j
					if weights[index] > 0:
						point += (binds[bones[index]] * vertices[i]) * weights[index]
				point = mesh.to_global(point)
				bounds = AABB(point, Vector3.ZERO) if first else bounds.expand(point)
				first = false
	return bounds
