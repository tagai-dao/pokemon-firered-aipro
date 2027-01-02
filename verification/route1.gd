extends SceneTree

var events: Array[String] = []
var failed := false

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("CHECK FAILED: ", message)
		failed = true

func shot(name: String) -> void:
	if not OS.get_cmdline_user_args().has("screenshot"):
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("/tmp/pba-3d-" + name + ".png")

func check_web_roaming(w: Node3D) -> void:
	var creatures := root.get_node("Creatures")
	var old: bool = creatures._web_roam
	creatures._web_roam = true
	# Move only the test camera and target. The actual encounter remains
	# at its original coordinates and immediately takes part in the battle.
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	root.add_child(vp)
	var cam := Camera3D.new()
	var target := Node3D.new()
	vp.add_child(cam)
	vp.add_child(target)
	target.global_position = w.global_position + Vector3.BACK * 7.0
	cam.global_position = w.global_position + Vector3.FORWARD * 24.0
	check(creatures._tier_for(w, cam, target) == 0, "nearby encounter active even behind camera")
	target.global_position = w.global_position + Vector3.BACK * 24.0
	check(creatures._tier_for(w, cam, target) == 4, "distant unseen wanderer sleeps")
	cam.global_position = target.global_position
	check(creatures._tier_for(w, cam, target) == 2, "distant visible wanderer resumes")
	target.global_position = w.global_position + Vector3.BACK * 11.0
	check(creatures._tier_for(w, cam, target) == 1, "nearby wanderer animates")
	var plate: Control = w.get("_wild_nameplate")
	if plate != null:
		var requested: bool = plate.requested
		plate.requested = true
		var box := vp.get_visible_rect()
		var lv: int = root.get_node("Game").state.breeder_level()
		check(plate._evaluate(cam, box, lv).is_empty(), "distant nameplate culled")
		cam.global_position = w.model_nameplate_anchor() + Vector3.BACK * 5.0
		check(not plate._evaluate(cam, box, lv).is_empty(), "near nameplate restored")
		plate.requested = requested
	else:
		check(false, "wild encounter has a nameplate")
	creatures._web_roam = old
	vp.free()

func run() -> void:
	# Hold scene dependencies before threaded transitions on headless Godot.
	var _scene_overworld = load("res://scenes/world/overworld.tscn")
	var g = root.get_node("Game")
	var b = root.get_node("Battle")
	var e = root.get_node("Encounters")
	var moves = root.get_node("Moves")
	var saves = load("res://scripts/state/save_game.gd")
	var use_models := OS.get_cmdline_user_args().has("models")
	root.get_node("Debug").fps_on = false
	seed(129)
	await g.start_checkpoint("route1")
	var p = g.get_player()
	check(p != null and g.event_zone(p) == "route_1", "original Route 1 loaded")
	if p == null:
		quit(1)
		return
	root.get_node("Clock").set_time(0, 12, 0)
	await create_timer(0.6).timeout
	var r = g.get_camera_rig()
	check(not use_models or (r._trail_shot > 0.75 and p.sprite.layers == 0), "3D trainer and follow camera active")
	var starting_position: Vector3 = p.global_position
	p.debug_move = Vector2(0, -1)
	await create_timer(0.3).timeout
	p.debug_move = Vector2.ZERO
	check(p.global_position.distance_to(starting_position) > 0.25, "original player movement")
	var entry: Dictionary = {}
	for candidate in e.load_table("res://data/encounters/route_1.json"):
		if candidate.species == "Pidgey":
			entry = candidate.duplicate()
			break
	check(not entry.is_empty(), "Pidgey originates from original encounter table")
	entry.level = 3
	seed(1834)
	await load("res://scripts/pokemon_sprites.gd").prepare_species("Pidgey")
	var w = e.spawn_creature(entry, p.get_parent(), p.global_position + Vector3(0.9, 0, -3.2))
	w.peace_timer = 10.0
	await create_timer(0.25).timeout
	check_web_roaming(w)
	check(not use_models or w.sprite.layers == 0, "3D Pidgey visible in original encounter")
	var follower = null
	if use_models and OS.get_cmdline_user_args().has("follower"):
		follower = await g.send_out(0, p.global_position + Vector3(-1.6, 0, -0.8))
		check(is_instance_valid(follower) and follower.sprite.layers == 0, "3D follower before battle")
	await shot("route1")
	b.start_battle(w)
	var checked_release_frames := 0
	var used_pixel_sprite := false
	for i in range(1400):
		await process_frame
		if use_models:
			var bodies: Array = [w]
			bodies.append_array(g.companions.values())
			for body in bodies:
				if not is_instance_valid(body):
					continue
				var rig := body.sprite.get_node_or_null("AIPROModel") as Node3D
				used_pixel_sprite = used_pixel_sprite or rig == null or not rig.visible or body.sprite.layers != 0
				if body != w:
					checked_release_frames += 1
		if b.in_battle and not b._intro and is_instance_valid(b.partner):
			break
	check(not use_models or (checked_release_frames > 1 and not used_pixel_sprite), "every deploy frame stays 3D")
	var ally = b.partner
	check(follower == null or ally == follower, "battle reuses the original follower")
	check(b.in_battle and not b._intro and is_instance_valid(ally), "original real-time battle starts")
	if not is_instance_valid(ally):
		quit(1)
		return
	check(not use_models or (ally.sprite.layers == 0 and w.sprite.layers == 0), "3D Bulbasaur and Pidgey in original battle")
	if use_models:
		var visual := load("res://scripts/aipro_model_visual.gd")
		var rig: Node = ally.sprite.get_node("AIPROModel")
		var old_height: float = visual.pokemon_height(ally.species, ally.look_height())
		check(is_equal_approx(rig.display_height, old_height), "party Bulbasaur uses its original height")
		var wild_rig: Node = w.sprite.get_node("AIPROModel")
		check(is_equal_approx(wild_rig.display_height, visual.pokemon_height(w.species, w.look_height())), "wild scale is independent")
		ally.sprite.modulate.a = 0.5
		ally._update_model_visual(1.0 / 60.0, false)
		check(rig.visible and ally.sprite.layers == 0, "sprite alpha does not switch the active model")
		ally.sprite.modulate.a = 1.0
		print("PARTY VISUAL frames=", checked_release_frames, " Bulbasaur=", old_height, " -> ", rig.display_height)

	check(not use_models or r._trail_shot < 0.25, "original battle camera resumes")
	if OS.get_cmdline_user_args().has("screenshot"):
		await create_timer(0.8).timeout
	await shot("battle")
	w.mode = 0
	w.ai_uses_moves = false
	for body in [ally, w]:
		body.mon.ivs = {}
		body.mon.nature = "hardy"
		body.mon.recalc()
		body.mon.heal_full()
		body.sync_from_mon()
	ally.global_position = w.global_position + Vector3(0, 0, 1.7)
	ally.facing = Vector3(0, 0, -1)
	ally.opponent = w
	var before_hp: int = w.hp
	var before_pp: float = ally.pp_max
	moves.move_used.connect(func(user, mv):
		if user == ally and mv.id == "tackle": events.append("use"))
	moves.move_released.connect(func(user, mv):
		if user == ally and mv.id == "tackle": events.append("release"))
	moves.hit_landed.connect(func(user, target, _info):
		if user == ally and target == w: events.append("hit"))
	seed(415)
	check(moves.use(ally, "tackle"), "original Tackle can start")
	var prep_started: bool = ally.combat.prepare_t > 0.0
	for i in range(110):
		await physics_frame
		seed(415)
		if w.hp < before_hp:
			break
	check(events == ["use", "release", "hit"] and prep_started, "original windup/release/hit ordering")
	check(w.hp < before_hp and before_pp > ally.pp_max, "Tackle changes HP and PP")
	var damage: int = before_hp - w.hp
	var pp: float = before_pp - ally.pp_max
	g.state.add_item("poke_ball", 1)
	var count_before: int = g.state.item_count("poke_ball")
	var capture = load("res://scripts/stats/capture.gd")
	var roll_seed := 0
	for attempt in range(1, 1500):
		seed(attempt)
		if capture.throw_ball(w.max_hp, w.hp, w.mon.catch_rate(), "poke_ball", w.status, w.level).caught:
			roll_seed = attempt
			break
	check(roll_seed > 0, "found deterministic capture seed")
	seed(roll_seed)
	root.get_node("Progression").throw_capture("poke_ball")
	for i in range(1500):
		await process_frame
		if not b.in_battle:
			break
	var caught: bool = g.party.size() == 3 and g.party.back().species == "Pidgey"
	check(not b.in_battle and caught and g.state.item_count("poke_ball") == count_before - 1, "original capture and inventory update")
	var old_path: String = saves.path
	saves.path = "user://aipro-3d-parity-test.json"
	var wrote: bool = saves.save_now()
	var read: Dictionary = saves.peek()
	var same_party: bool = not read.is_empty() and read.state.party.size() == g.party.size()
	if wrote and same_party:
		var restored: bool = await saves.restore()
		check(restored and g.party.size() == 3 and g.party.back().species == "Pidgey", "save restores original scene and party")
		saves.enabled = false
		p = g.get_player()
	check(wrote and same_party and read.state.party.back().species == "Pidgey", "original save round trip")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(saves.path))
	saves.path = old_path
	print("PARITY zone=", g.event_zone(p), " events=", events, " damage=", damage, " pp=", pp, " caught=", caught, " save=", same_party)
	await preload("compact.gd").settle(self)
	quit(1 if failed else 0)
