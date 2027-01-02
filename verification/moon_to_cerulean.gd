extends SceneTree

const WORLD := "res://scenes/world/overworld.tscn"
const GYM := "res://scenes/interiors/cerulean_interiors.tscn"
const MOON := "res://scenes/interiors/mt_moon_interiors.tscn"
const MILESTONES := ["FLAG_MTMOON_ROCKET_BEATEN", "FLAG_GOT_FOSSIL_FROM_MT_MOON",
	"cerulean_rival_done", "gyarados_done", "cape_ticket_given", "cascade_badge", "ss_anne_boarded", "ss_anne_hold_cleared", "vm_pokemon_freed", "mewtwo_escaped", "thunder_badge"]

var game: Node
var battle: Node
var story: Node
var transitions: Node
var frames := 0
var fallback_frames := 0


func _initialize() -> void:
	call_deferred("_run")


func _process(_delta: float) -> bool:
	if game == null:
		return false
	var hud: Node = game.get_hud()
	if is_instance_valid(hud) and hud.is_choice_open():
		hud._dlg._choice.confirm()
	if battle.in_battle and not battle._intro and not battle._ending:
		var foe = battle.wild
		var director: Variant = current_scene.get("director") if current_scene != null else null
		if is_instance_valid(director) and director._swapping:
			return false
		if is_instance_valid(foe) and foe.hp > 0 and is_instance_valid(battle.partner):
			foe.take_damage(99999, Vector3.ZERO, 0.0)
	if OS.get_cmdline_user_args().has("models"):
		var player: Node = game.get_player()
		if is_instance_valid(player):
			frames += 1
			var sprite := player.get_node("Sprite3D") as Sprite3D
			var model := sprite.get_node_or_null("AIPROModel") as Node3D
			if model == null or not model.visible or sprite.layers != 0:
				fallback_frames += 1
	return false


func _run() -> void:
	game = root.get_node("Game")
	battle = root.get_node("Battle")
	story = root.get_node("Story")
	transitions = root.get_node("Transitions")
	var debug := root.get_node("Debug")
	debug.auto_dialog = true
	debug.auto_test_party = false
	debug.no_encounters = true
	debug.no_trainers = true
	root.get_node("Settings").first_mon = true
	seed(446)
	await game.start_checkpoint("vid_mtmoon_rocket")
	load("res://scripts/state/save_game.gd").enabled = false
	battle.autopilot = true
	if not await _trigger("RocketRescueTrigger", "FLAG_MTMOON_ROCKET_BEATEN"):
		_fail("Moon rescue")
		return
	# Rescue starts a second scene. Wait for its own completion before warping.
	if not await _finish("grove_rite_done"):
		_fail("Moon grove rite")
		return
	await transitions.go_to(MOON, "mm_b1f_east_in", true)
	if not await _walk_into("ExitDoor", "r4_east_mouth"):
		_fail("Mt. Moon east exit")
		return
	await transitions.go_to(WORLD, "ce_center", true)
	if not await _trigger("CeruleanRivalTrigger", "cerulean_rival_done"):
		_fail("Cerulean rival")
		return
	await transitions.go_to(WORLD, "r25_cottage", true)
	if not await _trigger("CapeGyaradosTrigger", "gyarados_done", true):
		_fail("Cape Gyarados")
		return
	await transitions.go_to(GYM, "pw_gym_in", true)
	for encounter in [["Trainer_Luis", "trainer_swimmer_luis"], ["Trainer_Diana", "trainer_picnicker_diana"]]:
		var challenger := current_scene.find_child(encounter[0], true, false)
		if challenger == null:
			_fail(encounter[0])
			return
		challenger._battle_sequence(true)
		if not await _finish(encounter[1]):
			_fail(encounter[1])
			return
	var misty := current_scene.find_child("Trainer_Misty", true, false)
	if misty == null:
		_fail("Misty missing")
		return
	misty._battle_sequence(true)
	if not await _finish("cascade_badge"):
		_fail("Cascade Badge")
		return
	await transitions.go_to(WORLD, "vm_ss_anne", true)
	if not await _walk_into("Door_ss_anne_hatch", "ssa_1f_in", "res://scenes/interiors/ss_anne_interiors.tscn"):
		_fail("S.S. Anne gangway")
		return
	await transitions.go_to("res://scenes/interiors/ss_anne_interiors.tscn", "ssa_cargo_in", true)
	for i in range(1, 5):
		var grunt := current_scene.find_child("Trainer_ShipGrunt%d" % i, true, false)
		if grunt == null:
			_fail("S.S. Anne grunt %d" % i)
			return
		grunt._battle_sequence(true)
		if not await _finish("trainer_rocket_ship_%d" % i, i == 4):
			_fail("S.S. Anne grunt %d" % i)
			return
	if not await _finish("mewtwo_escaped"):
		_fail("S.S. Anne rescue and homecoming")
		return
	await transitions.go_to("res://scenes/interiors/vermilion_interiors.tscn", "vm_gym_in", true)
	for encounter in [["Trainer_Dwayne", "trainer_vm_gym_dwayne"], ["Trainer_Baily", "trainer_vm_gym_baily"],
			["Trainer_Tucker", "trainer_vm_gym_tucker"], ["Trainer_Surge", "thunder_badge"]]:
		var trainer := current_scene.find_child(encounter[0], true, false)
		if trainer == null:
			_fail(encounter[0])
			return
		trainer._battle_sequence(true)
		if not await _finish(encounter[1]):
			_fail(encounter[1])
			return
	var finale := OS.get_cmdline_user_args().has("finale")
	if (finale or OS.get_cmdline_user_args().has("celadon")) and not await _continue_celadon():
		return
	if finale and not await _continue_finale():
		return
	var flags: Array[String] = []
	var expected := MILESTONES.duplicate()
	if finale or OS.get_cmdline_user_args().has("celadon"):
		expected.append_array(["opened_rocket_hideout", "rh_ariana_beaten", "erika_thanked", "rainbow_badge",
			"tower_6f_done", "tower_koga_done", "rescued_mr_fuji", "got_poke_flute", "soul_badge"])
	if finale:
		expected.append_array(["blaine_lab_done", "volcano_badge", "saffron_open", "marsh_badge",
			"silph_finale_won", "viridian_final_showdown_unlocked", "earth_badge"])
	for key in expected:
		if game.flags.get(key, false):
			flags.append(key)
	print("MOON STATE ", JSON.stringify({"flags": flags, "bag": game.bag, "money": game.state.money,
		"zone": game.event_zone(game.get_player())}))
	print("MOON VISUAL ", frames, " frames, ", fallback_frames, " sprite fallback frames")
	var passed := flags.size() == expected.size() and fallback_frames == 0
	await preload("compact.gd").settle(self)
	quit(0 if passed else 1)


func _continue_celadon() -> bool:
	await transitions.go_to("res://scenes/interiors/celadon_interiors.tscn", "cl_gamecorner_in", true)
	if not await _trainer("cgc_grunt", "cgc_grunt_beaten"):
		return false
	var poster := current_scene.find_child("SignPoster", true, false)
	if poster != null:
		game.start_dialogue(poster)
	if not await _finish("opened_rocket_hideout"):
		_fail("Game Corner poster")
		return false
	await transitions.go_to("res://scenes/interiors/rocket_hideout_interiors.tscn", "rh_b2f_from_above", true)
	if not await _trainer("rh_b2_ariana", "erika_thanked") or game.item_count("silph_scope") != 1:
		_fail("Silph Scope")
		return false
	await transitions.go_to("res://scenes/interiors/celadon_gym_interiors.tscn", "cg_gym_in", true)
	if not await _trainer("erika", "rainbow_badge"):
		return false
	var tower := "res://scenes/interiors/lavender_interiors.tscn"
	await transitions.go_to(tower, "lv_tower_6f_2", true)
	story.tower_possessed_blue()
	if not await _finish("tower_6f_done"):
		_fail("Pokémon Tower 6F")
		return false
	await transitions.go_to(tower, "lv_tower_7f_1", true)
	for i in range(1, 4):
		var id := "rocket_grunt_tower_%d" % i
		if not await _trainer(id, "trainer_" + id):
			return false
	story.tower_koga()
	if not await _finish("tower_koga_done") or not game.flags.get("trainer_koga_tower", false):
		_fail("Pokémon Tower Koga")
		return false
	story.tower_fuji_rescue()
	if not await _finish("rescued_mr_fuji"):
		_fail("Mr. Fuji rescue")
		return false
	story.fuji_flute_gift()
	if not await _finish("got_poke_flute"):
		_fail("Poké Flute")
		return false
	await transitions.go_to("res://scenes/interiors/fuchsia_interiors.tscn", "fc_gym_in", true)
	return await _trainer("koga", "soul_badge")


func _continue_finale() -> bool:
	var cinnabar := "res://scenes/interiors/cinnabar_interiors.tscn"
	await transitions.go_to(cinnabar, "cn_lab_in", true)
	if not game.flags.get("blaine_lab_done", false):
		story.trigger("blaine_lab", null)
	if not await _finish("blaine_lab_done"):
		_fail("Cinnabar Lab")
		return false
	await transitions.go_to(cinnabar, "cn_gym_in", true)
	if not await _trainer("blaine", "volcano_badge"):
		return false
	await transitions.go_to(WORLD, "cn_center", true)
	story.cinnabar_green()
	if not await _finish("saffron_open"):
		_fail("Saffron gates")
		return false
	await transitions.go_to("res://scenes/interiors/saffron_interiors.tscn", "sf_gym_in", true)
	if not await _trainer("sabrina", "marsh_badge"):
		return false
	var silph := "res://scenes/interiors/silph_co_interiors.tscn"
	for floor_and_key in [[3, "red"], [5, "blue"], [9, "gold"]]:
		var floor: int = floor_and_key[0]
		var id := "silph_%df_e1" % floor
		await transitions.go_to(silph, "silph_%df_lift" % floor, true)
		if not await _trainer(id, "trainer_" + id) or game.item_count("silph_key_" + floor_and_key[1]) != 1:
			_fail("Silph security key %dF" % floor)
			return false
	await transitions.go_to(silph, "silph_10f_exec", true)
	var lift := current_scene.find_child("ExecutiveLift", true, false)
	if lift == null:
		_fail("Silph executive lift")
		return false
	if not lift.missing_keys().is_empty():
		_fail("Silph executive lift security")
		return false
	await transitions.go_to("res://scenes/interiors/saffron/SilphFinalFloor.tscn", "ElevatorArrival", true)
	var director: Variant = current_scene.get("director") if current_scene != null else null
	if not is_instance_valid(director):
		_fail("Silph final floor")
		return false
	director._auto_approach()
	if not await _finish("silph_finale_won"):
		_fail("Silph finale")
		return false
	await transitions.go_to("res://scenes/interiors/viridian_city_interiors.tscn", "vc_gym_in", true)
	return await _trainer("giovanni_gym", "earth_badge")


func _trainer(id: String, flag: String) -> bool:
	for npc in get_nodes_in_group("npc"):
		if npc.get("trainer_id") == id:
			npc._battle_sequence(true)
			if await _finish(flag):
				return true
			break
	_fail(id)
	return false


func _trigger(node_name: String, flag: String, from_west := false) -> bool:
	var area := current_scene.find_child(node_name, true, false) as Area3D
	if area == null or not area.ready_to_fire():
		return false
	var player: Node3D = game.get_player()
	var approach := Vector3(-area.size.x * 0.5 - 1.4, 0.03, 0) if from_west else Vector3(0, 0.03, area.size.z * 0.5 + 1.4)
	player.global_position = area.global_position + approach
	transitions.reset_interp(player)
	await physics_frame
	await physics_frame
	player.debug_move = Vector2.RIGHT if from_west else Vector2.UP
	for i in 220:
		await physics_frame
		if story.running or game.flags.get(flag, false):
			player.debug_move = Vector2.ZERO
			return await _finish(flag)
	player.debug_move = Vector2.ZERO
	return false


func _finish(flag: String, allow_story := false) -> bool:
	# The final floor includes three battles and a long farewell.
	for i in 60 * (300 if flag == "silph_finale_won" else 180):
		await process_frame
		if transitions.busy():
			OS.delay_msec(1)
		if game.flags.get(flag, false) and (allow_story or (not game.is_busy() and not story.running)):
			print("MOON BEAT ", flag)
			return true
	return false


func _walk_into(node_name: String, spawn: String, scene := WORLD) -> bool:
	var door: Area3D
	for node in current_scene.find_children(node_name, "Area3D", true, false):
		if node.get("target_spawn") == spawn:
			door = node
			break
	if door == null:
		return false
	var player: Node3D = game.get_player()
	player.global_position = door.global_position + Vector3(0, 0.03, 1.8)
	transitions.reset_interp(player)
	await physics_frame
	await physics_frame
	player.debug_move = Vector2(0, -1)
	for i in 1800:
		await physics_frame
		if transitions.busy():
			OS.delay_msec(1)
		if current_scene != null and current_scene.scene_file_path == scene and not transitions.busy():
			return true
	if is_instance_valid(player):
		player.debug_move = Vector2.ZERO
	return false


func _fail(step: String) -> void:
	printerr("MOON FAILED ", step, " zone=", game.event_zone(game.get_player()), " flags=", game.flags)
	quit(1)
