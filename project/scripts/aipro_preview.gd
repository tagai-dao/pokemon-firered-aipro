extends Node
## Shortcuts for the local browser build using the original checkpoints.

const CHECKPOINTS := {"victory": "victory_road", "indigo": "indigo_plateau", "tournament": "league", "league_final": "league_final", "plant": "power_plant", "pallet": "pallet", "oak": "pallet", "viridian": "viridian", "route1": "route1", "ride": "mount", "flight": "route1", "surf": "route19_surf", "gym": "vid_misty", "cape": "cape", "moon": "vid_mtmoon_rocket", "celadon": "celadon_game_corner", "tower": "tower_6f", "cinnabar": "cinnabar_lab", "finale": "silph_finale", "showdown": "viridian_gym", "league": "aipro_league", "evolution": "aipro_evolution", "cycling": "route17", "red": "pallet", "elaine": "pallet", "chase": "pallet"}

static func requested() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--aipro-preview="):
			var checkpoint := arg.get_slice("=", 1)
			return checkpoint if (checkpoint == "cast" or CHECKPOINTS.has(checkpoint)) else ""
	if "--aipro-route1" in OS.get_cmdline_user_args():
		return "route1"
	if not OS.has_feature("web"):
		return ""
	var preview := str(JavaScriptBridge.eval(
		"new URLSearchParams(window.location.search).get('preview') || ''", true
	))
	return preview if (preview == "cast" or CHECKPOINTS.has(preview)) else ""


static func open(root: Window, preview: String) -> void:
	var runner := new()
	root.add_child.call_deferred(runner)
	runner._run.call_deferred(preview)


func _run(preview: String) -> void:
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
	match preview:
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
