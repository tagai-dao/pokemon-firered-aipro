extends Node
## Shortcuts for the local browser build using the original checkpoints.

const CHECKPOINTS := {"coast": "pallet", "duel": "league_final", "battle": "league_final", "victory": "victory_road", "indigo": "indigo_plateau", "tournament": "league", "league_final": "league_final", "plant": "power_plant", "pallet": "pallet", "oak": "pallet", "viridian": "viridian", "route1": "route1", "ride": "mount", "flight": "route1", "surf": "route19_surf", "gym": "vid_misty", "cape": "cape", "moon": "vid_mtmoon_rocket", "celadon": "celadon_game_corner", "tower": "tower_6f", "cinnabar": "cinnabar_lab", "finale": "silph_finale", "showdown": "viridian_gym", "league": "aipro_league", "evolution": "aipro_evolution", "cycling": "route17", "red": "pallet", "elaine": "pallet", "chase": "pallet"}

# Returning to the native title after a save slot or a game over must
# not re-apply the preview argument from the original process invocation.
static var title_requested:=false

static func _story() -> Error:
	title_requested=true
	# A normal story session keeps the player's chosen language. Set only
	# the initial locale for this launcher, without writing language.cfg.
	var preferences:=ConfigFile.new()
	if preferences.load(LocalLanguage.SAVE_PATH)!=OK or not preferences.has_section_key("language","locale"):
		TranslationServer.set_locale("zh_CN")
	Debug.fps_on=false
	var tree:=Engine.get_main_loop() as SceneTree
	var result:=tree.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	if result!=OK:title_requested=false
	return result

static func requested() -> String:
	if title_requested:return ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--aipro-preview="):
			var checkpoint := arg.get_slice("=", 1)
			return checkpoint if (checkpoint in ["cast", "score", "score_offline", "ranking"] or CHECKPOINTS.has(checkpoint)) else ""
	if "--aipro-route1" in OS.get_cmdline_user_args():
		return "route1"
	if not OS.has_feature("web"):
		return ""
	var preview := str(JavaScriptBridge.get_interface("window").aiproPreviewParam("preview"))
	if preview == "duel" and not JavaScriptBridge.get_interface("window").aiproLocalPreview:
		return ""
	return preview if (preview in ["cast", "score", "score_offline", "ranking"] or CHECKPOINTS.has(preview)) else ""


static func open(root: Window, preview: String) -> void:
	var runner := new()
	root.add_child.call_deferred(runner)
	runner._run.call_deferred(preview)


func _run(preview: String) -> void:
	if preview == "ranking":
		var ranking := preload("res://scripts/ui/league_ranking.gd").new()
		var entries := []
		for rival in ["Avery", "Robin", "葵", "Terry", "Leroy", "Northwind", "Mia", "Grace", "Lee", "Yuki"]:
			entries.append({"name": rival, "rank": entries.size() + 1, "score": 2250 - entries.size() * 75, "time_ms": 125000 + entries.size() * 7300})
		ranking._cache = {"offline": {"_status": 200, "entries": entries}, "online": {"_status": 200, "entries": []}}
		get_tree().current_scene.add_child(ranking)
		await ranking.closed
		ranking.queue_free()
		await Game.start_checkpoint("indigo_plateau")
		queue_free()
		return
	if preview in ["score", "score_offline"]:
		var board := preload("res://scripts/ui/league_score.gd").new()
		get_tree().current_scene.add_child(board)
		var sample := {"_status": 200, "ranked": true, "rank": 12, "score": 1648.5, "points": [147.5, 312.0, 461.0, 728.0]}
		await board.show_score(sample if preview == "score" else {}, ["Terry", "Avery", "Robin", "Leroy"], false)
		board.queue_free()
		await Game.start_checkpoint("indigo_plateau")
		queue_free()
		return
	if preview == "cast":
		var gallery := preload("res://scripts/ui/trainer_gallery.gd").new()
		get_tree().current_scene.add_child(gallery)
		queue_free()
		return
	if preview == "oak":
		await _open_oak_gate()
		queue_free()
		return
	if preview in ["red", "elaine", "chase"]:
		Game.state.player_gender = "green" if preview == "elaine" else "red"
		if preview == "chase":
			Game.flags["aipro_preview_trainer"] = "chase"
	if preview=="coast" and OS.get_cmdline_user_args().has("--coast-book"):
		# An unopened book is also a route to the regular title. Keep the
		# live game and its Debug defaults untouched until a journey starts.
		var tour:=preload("res://scripts/coast/itinerary.gd")
		var hero:=tour.selected_avatar()
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--coast-avatar="):
				var pick:int=tour.AVATARS.find(arg.get_slice("=",1))
				if pick>=0:hero=pick
		SaveGame.enabled=false
		var handover:=Callable() if OS.has_feature("web") else _story
		preload("res://scripts/coast/travel_book.gd").mount(get_tree(),0,hero,0,true,handover)
		queue_free()
		return
	if preview == "coast":
		for option in OS.get_cmdline_user_args():
			if option.begins_with("--coast-avatar="):
				var avatar := option.get_slice("=",1)
				if avatar in ["chase","red","green","elaine"]:
					Game.state.player_gender = "green" if avatar in ["elaine","green"] else "red"
					Game.flags["aipro_preview_trainer"] = "lets_go_green" if avatar == "green" else avatar
		TranslationServer.set_locale("zh_CN")
		Debug.no_trainers = true
		Debug.fps_on = false
		SaveGame.enabled = false
	await Game.start_checkpoint(CHECKPOINTS[preview])
	Clock.set_time(0, 12, 0)
	var player := Game.get_player()
	# Local movement checks use the same field actors and controls as a normal send-out.
	if preview == "red" and OS.has_feature("web"):
		var sample := str(JavaScriptBridge.get_interface("window").aiproPreviewParam("gait"))
		if sample in ["Squirtle", "Wartortle", "Charmander", "Charmeleon", "Psyduck", "Pikachu"]:
			SaveGame.enabled = false
			Game.party[0] = preload("res://scripts/stats/mon.gd").create(sample, 5)
			Game.party[0].owner = "player"
			await Game.send_out(0, player.global_position + Vector3.LEFT)
	match preview:
		"coast":
			SaveGame.enabled = false
			preload("res://scripts/coast/itinerary.gd").prepare_party()
			var to_bay:=OS.get_cmdline_user_args().has("--coast-cape")
			player.global_position = Vector3(14.17,.036,-2.) if to_bay else Vector3(-.82, .02, 5.35)
			player.row = 2 if to_bay else 3
			if to_bay:
				Game.get_camera_rig()._user_yaw=-90.
			Transitions.reset_interp(player)
			Game.get_camera_rig().snap()
			if not Game.is_out(0):
				await Game.send_out(0, player.global_position + Vector3.LEFT * 1.18)
			if to_bay and Game.is_out(0):
				var follower:Node3D=Game.companions[0]
				follower.global_position=player.global_position+Vector3(-1.04,.05,-.846)
				Transitions.reset_interp(follower)
			var relay := OS.get_cmdline_user_args().has("--coast-relay")
			var actor := preload("res://scripts/coast/itinerary.gd").selected_avatar()
			preload("res://scripts/coast/travel_book.gd").mount(get_tree(),3 if relay else (1 if to_bay else 0),actor,0,false)
			if relay:
				await _start_coast_relay()
		"duel":
			SaveGame.enabled = false
			Debug.auto_dialog = true
			await Transitions.go_to("res://scenes/interiors/indigo_plateau_interiors.tscn", "ip_arena_in", true)
			await _duel_lane()
		"battle":
			await Transitions.go_to("res://scenes/interiors/indigo_plateau_interiors.tscn", "ip_arena_in", true)
		"route1":
			Game.state.add_item("poke_ball", 5)
			Game.set_registered_item("poke_ball")
		"evolution":
			var creature := await Game.send_out(0)
			if is_instance_valid(creature):
				var evolution := preload("res://scripts/evolution.gd")
				evolution.begin(get_tree().current_scene, creature, "Ivysaur")
		"ride":
			player.mount_up(1)
		"flight":
			SaveGame.enabled = false
			Game.flags["volcano_badge"] = true
			Game.party[0] = preload("res://scripts/stats/mon.gd").create("Dragonite", 55)
			player.global_position = Vector3(-4, 3, -28)
			Transitions.reset_interp(player)
			player.mount_up(0)
		"surf":
			SaveGame.enabled = false
			# The route checkpoint is on the beach. Mount in the open channel
			# between the swimmers, at the active water body's surface height.
			var channel := Vector2(367, 191)
			for water: Rect2 in Game.water_rects():
				if water.has_point(channel):
					player.global_position = Vector3(channel.x, Game.water_level_of(water), channel.y)
					Transitions.reset_interp(player)
					break
			player.mount_up(0)
	queue_free()


func _open_oak_gate() -> void:
	Game.state.reset_new_game()
	Game.flags["night_prologue_done"] = true
	SaveGame.enabled = false
	Clock.set_time(0, 12, 0)
	await Transitions.go_to("res://scenes/world/overworld.tscn", "start", true)
	var player := Game.get_player()
	var gate := get_tree().current_scene.find_child("OakStopTrigger", true, false) as Area3D
	if not is_instance_valid(player) or not is_instance_valid(gate):
		return
	player.global_position = gate.global_position + Vector3(0, 0.05, 2.5)
	Transitions.reset_interp(player)


# Local replay of verification/fighter_sightline.gd. Only stage the initial
# alignment. The player drives subsequent separation and re-entry.
func _duel_lane() -> void:
	var start := Time.get_ticks_msec()
	while not Battle.in_battle or Battle._intro or not is_instance_valid(Battle.partner):
		if Time.get_ticks_msec() - start > 60000:
			Debug.auto_dialog = false
			return
		await get_tree().process_frame
	Debug.auto_dialog = false
	var foe = Battle.wild
	foe.mode = foe.Mode.DUMMY
	foe.combat.dummy_style = 0
	await Battle._switch_fighter(3)
	if not is_instance_valid(foe) or not is_instance_valid(Battle.partner):
		return
	var toward := get_viewport().get_camera_3d().global_basis.z
	toward.y = 0
	toward = toward.normalized()
	var mid: Vector2 = Battle.arena_rect.get_center()
	var origin := Vector3(mid.x, Battle.partner.global_position.y, mid.y)
	foe.global_position = origin + toward * 0.4
	Battle.partner.global_position = origin - toward * 0.4
	Transitions.reset_interp(foe)
	Transitions.reset_interp(Battle.partner)
	print("[duel] ready")


func _start_coast_relay() -> void:
	for frame in 600:
		await get_tree().process_frame
		var watch := get_tree().get_first_node_in_group("wrist_launcher")
		if watch and watch._available():
			watch.play_relay()
			return
