extends SceneTree

const STOPS := [
	"pallet", "route1", "viridian", "pewter", "mtmoon", "vid_misty", "vermilion",
	"lavender_tower", "celadon_city", "rocket_hideout_b1f", "saffron_city",
	"silph_finale", "fuchsia", "route19_surf", "cinnabar_lab", "viridian_gym",
	"battle_tower",
]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var game = root.get_node("Game")
	var debug = root.get_node("Debug")
	debug.fps_on = false
	debug.no_encounters = true
	debug.no_trainers = true
	for checkpoint in STOPS:
		# Checkpoints grant their own progression flags and inventory. Reset
		# the prior checkpoint so carryover cannot make the comparison pass.
		game.state.reset_new_game()
		seed(hash(checkpoint))
		await game.start_checkpoint(checkpoint)
		var player: Node3D = game.get_player()
		if not is_instance_valid(player):
			printerr("CHECKPOINT FAILED ", checkpoint)
			quit(1)
			return
		var members: Array[String] = []
		for mon in game.party:
			members.append("%s:%d" % [mon.species, mon.level])
		var flags: Array = game.flags.keys()
		flags.sort()
		print("REPLAY ", JSON.stringify({
			"id": checkpoint, "scene": current_scene.scene_file_path,
			"zone": game.event_zone(player), "x": snappedf(player.global_position.x, 0.01),
			"z": snappedf(player.global_position.z, 0.01), "party": members,
			"flags": flags, "money": game.state.money, "bag": game.bag,
		}))
	quit()
