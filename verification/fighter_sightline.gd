extends SceneTree
## HOME="$(mktemp -d)" godot --headless --fixed-fps 60 --path project --script ../verification/fighter_sightline.gd
## Headless checks camera geometry and material parameters, not rasterized pixels.

var failed := false
var battle: Node


func _initialize() -> void:
	ProjectSettings.set_setting("aipro/league_online_enabled", false)
	create_timer(600.0).timeout.connect(_timeout)
	call_deferred("_run")


func _timeout() -> void:
	printerr("SIGHT timed out")
	quit(1)


func _check(ok: bool, detail: String) -> void:
	if not ok:
		printerr("SIGHT FAIL ", detail)
		failed = true


func _key(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tap(key: Key) -> void:
	_key(key, true)
	await process_frame
	_key(key, false)
	await process_frame
	await process_frame


func _move(key: Key, foe: Node3D, distance: float) -> void:
	var lead: Node3D = battle.partner
	var start := lead.global_position
	_key(key, true)
	for i in 150:
		await physics_frame
		var gap := lead.global_position.distance_to(foe.global_position)
		if (key == KEY_DOWN and gap < distance) or (key == KEY_UP and gap > distance):
			break
	_key(key, false)
	await create_timer(0.25).timeout
	_check(start.distance_to(lead.global_position) > 0.5, "movement input")
	print("SIGHT move ", start, " -> ", lead.global_position, " foe=", foe.global_position)


func _materials(rig, active: bool) -> void:
	var sight: Vector4 = rig._sightline
	print("SIGHT target=", sight, " materials=", rig._cel_mats.size())
	_check(not rig._cel_mats.is_empty(), "missing cel materials")
	_check(sight.w > 0.0 if active else sight == Vector4.ZERO, "protection state")
	for mat in rig._cel_mats:
		_check(mat.get_shader_parameter("fighter_sightline") == sight, "uniform mismatch")


func _near(foe: Node3D) -> void:
	var lead = battle.partner
	var sight: Vector4 = foe._model_visual._sightline
	_materials(foe._model_visual, true)
	_check(lead._model_visual._sightline == Vector4.ZERO, "lead should stay opaque")
	_check(lead.global_position.distance_to(foe.global_position) < 3.0, "close range")
	var center := Vector3(sight.x, sight.y, sight.z)
	var expected: Vector3 = lead.global_position + Vector3.UP * sight.w * (0.54 / 0.57)
	_check(center.distance_to(expected) < 0.05, "target follows lead")


func _overlap(foe) -> bool:
	var view := root.get_camera_3d().get_camera_transform().affine_inverse()
	var sight: Vector4 = foe._model_visual._sightline
	var target := view * Vector3(sight.x, sight.y, sight.z)
	var hits := 0
	for skeleton: Skeleton3D in foe._model_visual.find_children("*", "Skeleton3D", true, false):
		for bone in skeleton.get_bone_count():
			var point := view * skeleton.to_global(skeleton.get_bone_global_pose(bone).origin)
			if point.z <= target.z + 0.04 or point.z >= -0.01:
				continue
			var offset := point * (target.z / point.z) - target
			if offset.length() < sight.w:
				hits += 1
	print("SIGHT foreground bones=", hits, " target=", target)
	return hits > 0


func _run() -> void:
	var _world_scene := load("res://scenes/world/overworld.tscn") as PackedScene
	if DisplayServer.get_name() != "headless":
		quit(1)
		return
	seed(1718)
	var game = root.get_node("Game")
	battle = root.get_node("Battle")
	var transitions = root.get_node("Transitions")
	var debug = root.get_node("Debug")
	debug.auto_dialog = true
	debug.no_encounters = true
	load("res://scripts/state/save_game.gd").enabled = false
	game.state.reset_new_game()
	game.state.add_starter("Raichu", 5)
	await transitions.go_to("res://scenes/world/overworld.tscn", "start", true)
	var at: Vector3 = game.get_player().global_position + Vector3.RIGHT
	await load("res://scripts/pokemon_sprites.gd").prepare_species("Pidgeot")
	var foe = root.get_node("Encounters").spawn_creature({"species":"Pidgeot", "level":2}, current_scene, at)
	foe.peace_timer = 10.0
	var original = foe._model_visual
	await battle.start_battle(foe)
	await _exercise(foe)
	await _tap(KEY_ESCAPE)
	await _tap(KEY_DOWN)
	await _tap(KEY_S)
	await create_timer(2.0).timeout
	_check(not battle.in_battle and is_instance_valid(foe) and foe._model_visual == original, "same rig after fleeing")
	if is_instance_valid(original):
		_materials(original, false)
	if failed:
		quit(1)
		return
	await game.start_checkpoint("league_final")
	await transitions.go_to("res://scenes/interiors/indigo_plateau_interiors.tscn", "ip_arena_in", true)
	while not battle.in_battle or battle._intro or not is_instance_valid(battle.partner):
		await process_frame
	battle.wild.hold_attacks(20.0)
	await create_timer(0.25).timeout
	debug.auto_dialog = false
	# Party shortcuts are polled during Game._process. Start at the next frame.
	await process_frame
	await _tap(KEY_4)
	# Streaming the next fighter can outlast the recall tween on a cold cache.
	for frame in 600:
		if not battle._switching and is_instance_valid(battle.partner):
			break
		await process_frame
	_check(is_instance_valid(battle.partner) and is_instance_valid(battle.wild) and battle.partner.species == "Raichu" and battle.wild.species == "Pidgeot", "final switch")
	if not failed:
		await _exercise(battle.wild)
	print("SIGHT ", "failed" if failed else "passed")
	await preload("compact.gd").settle(self)
	quit(1 if failed else 0)


func _exercise(foe) -> void:
	# Stage one reproducible lane. Movement from here on is keyboard-driven.
	foe.mode = foe.Mode.DUMMY
	foe.combat.dummy_style = 0
	await create_timer(1.0).timeout
	var lead = battle.partner
	var toward := root.get_camera_3d().global_basis.z
	toward.y = 0.0
	toward = toward.normalized()
	var mid: Vector2 = battle.arena_rect.get_center()
	print("SIGHT arena ", battle.arena_rect, " direction ", toward)
	var origin := Vector3(mid.x, lead.global_position.y, mid.y)
	if battle.trainer_battle.is_empty():
		origin.z += 1.8
	foe.global_position = origin + toward * 1.7
	lead.global_position = origin - toward * 1.6
	await create_timer(0.5).timeout
	await _move(KEY_DOWN, foe, 1.46 if battle.trainer_battle.is_empty() else 0.8)
	_near(foe)
	var covered := _overlap(foe)
	var rig := get_first_node_in_group("camera_rig")
	if not battle.trainer_battle.is_empty():
		_check(lead.global_position.distance_to(foe.global_position) < 0.95, "held approach stays on axis")
		await create_timer(1.5).timeout
		var camera := root.get_camera_3d()
		var a := camera.unproject_position(lead.global_position)
		var b := camera.unproject_position(foe.global_position)
		var separation := absf(a.x - b.x) / root.get_visible_rect().size.y
		print("SIGHT settled yaw=", rig._yaw_off, " separation=", separation)
		_check(separation > 0.10, "stationary duel separates horizontally")
		_near(foe)
	await _move(KEY_UP, foe, 3.3)
	_check(lead.global_position.distance_to(foe.global_position) >= 3.0, "long range")
	_materials(foe._model_visual, false)
	if not battle.trainer_battle.is_empty():
		await create_timer(1.5).timeout
		_check(absf(rig._yaw_off) < 0.5, "long range camera reset")
	await _move(KEY_DOWN, foe, 2.45)
	_near(foe)
	_check(_overlap(foe) or covered, "projected overlap")
	if not battle.trainer_battle.is_empty():
		await _portrait_lane(lead, foe, origin)


func _portrait_lane(lead, foe, origin: Vector3) -> void:
	var original_size := root.size
	root.size = Vector2i(360, 800)
	lead.global_position = origin - Vector3.RIGHT * 4.2
	foe.global_position = origin + Vector3.RIGHT * 4.2
	await create_timer(2.5).timeout
	var view := root.get_visible_rect()
	var cam := root.get_camera_3d()
	print("SIGHT portrait ", view, " width=", absf(lead.global_position.x - foe.global_position.x))
	_check(view.size.x / view.size.y < 0.5, "portrait viewport active")
	_check(absf(lead.global_position.x - foe.global_position.x) > 7.8, "wide lane active")
	for actor in [lead, foe]:
		var point: Vector3 = actor.global_position + Vector3.UP * 0.75
		var edge := cam.unproject_position(point + Vector3.RIGHT * signf(point.x - origin.x) * 0.55)
		print("SIGHT portrait edge ", edge)
		_check(view.has_point(edge), "portrait fighter in frame")
	root.size = original_size
