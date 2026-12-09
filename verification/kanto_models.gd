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
	var props = load("res://scripts/world/props.gd")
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
			var bounds: AABB = props.bounds(model)
			check(absf(bounds.size.y - target) < 0.01, name + " matches the configured display height")
			check(absf(bounds.position.y) < 0.01, name + " rests at the visual ground anchor")
			var center := bounds.get_center()
			check(Vector2(center.x, center.z).length() < 0.01, name + " is centered on its world position")
			model.set_enabled(true)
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
