extends Node
## Shortcuts for the local browser build using the original checkpoints.

const CHECKPOINTS := {"duel": "league_final", "battle": "league_final", "victory": "victory_road", "indigo": "indigo_plateau", "tournament": "league", "league_final": "league_final", "plant": "power_plant", "pallet": "pallet", "oak": "pallet", "viridian": "viridian", "route1": "route1", "ride": "mount", "flight": "route1", "surf": "route19_surf", "gym": "vid_misty", "cape": "cape", "moon": "vid_mtmoon_rocket", "celadon": "celadon_game_corner", "tower": "tower_6f", "cinnabar": "cinnabar_lab", "finale": "silph_finale", "showdown": "viridian_gym", "league": "aipro_league", "evolution": "aipro_evolution", "cycling": "route17", "red": "pallet", "elaine": "pallet", "chase": "pallet"}

static func requested() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--aipro-preview="):
			var checkpoint := arg.get_slice("=", 1)
			return checkpoint if (checkpoint in ["cast", "score", "score_offline", "ranking"] or CHECKPOINTS.has(checkpoint)) else ""
	if "--aipro-route1" in OS.get_cmdline_user_args():
		return "route1"
	if not OS.has_feature("web"):
		return ""
	var preview := str(JavaScriptBridge.eval(
		"new URLSearchParams(window.location.search).get('preview') || ''", true
	))
	if preview == "duel" and not JavaScriptBridge.eval("['localhost','127.0.0.1','[::1]'].includes(location.hostname)", true):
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
	await Game.start_checkpoint(CHECKPOINTS[preview])
	Clock.set_time(0, 12, 0)
	var player := Game.get_player()
	# Local movement checks use the same field actors and controls as a normal send-out.
	if preview == "red" and OS.has_feature("web"):
		var sample := str(JavaScriptBridge.eval(
			"['localhost','127.0.0.1','[::1]'].includes(location.hostname) && new URLSearchParams(location.search).get('gait') || ''", true))
		if sample in ["Squirtle", "Wartortle", "Charmander", "Charmeleon", "Psyduck", "Pikachu"]:
			SaveGame.enabled = false
			Game.party[0] = preload("res://scripts/stats/mon.gd").create(sample, 5)
			Game.party[0].owner = "player"
			await Game.send_out(0, player.global_position + Vector3.LEFT)
	match preview:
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
