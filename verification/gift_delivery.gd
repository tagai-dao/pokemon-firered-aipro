extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var saves = load("res://scripts/state/save_game.gd")
	var writer = load("res://scripts/gift/gift_writer.gd")
	var game = root.get_node("Game")
	var dir := OS.get_temp_dir().path_join("aipro-gift-" + str(Time.get_ticks_usec()))
	DirAccess.make_dir_recursive_absolute(dir)
	saves.path = dir.path_join("save.json")
	game.state.reset_new_game()
	game.state.add_starter("Charmander", 5)
	var snapshot := {"scene":"res://scenes/world/overworld.tscn","state":game.state.to_dict(),"world_layout":1}
	if not saves.write(snapshot):
		quit(1)
		return
	var trainer: String = writer.trainer_key(snapshot)
	var receipt := "f0eceff1-f3c6-4ef6-b270-3e00ea94ab82"
	# An occupied temp-file path reproduces failure before the atomic rename.
	DirAccess.make_dir_absolute(saves.path + ".tmp")
	var failed: Dictionary = writer.add(0,"Squirtle",receipt,trainer)
	DirAccess.remove_absolute(saves.path + ".tmp")
	var wrong: Dictionary = writer.add(0,"Squirtle",receipt,"00000:1")
	var first: Dictionary = writer.add(0,"Squirtle",receipt,trainer)
	var again: Dictionary = writer.add(0,"Squirtle",receipt,trainer)
	var state: Dictionary = saves.peek_slot(0).state
	var ok: bool = not failed.ok and not wrong.ok and first.ok and again.ok and state.party.size()==2 and state.flags.gift_receipts==[receipt]
	print("Gift write failure, wrong trainer, retry and restart-from-disk deduplication: ",ok)
	quit(0 if ok else 1)
