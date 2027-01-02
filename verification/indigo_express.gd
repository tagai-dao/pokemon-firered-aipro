extends SceneTree

var game
var story

func _initialize():
	call_deferred("_run")
	create_timer(300).timeout.connect(func(): quit(1))

func _process(_delta):
	if game and game.get_hud() and game.get_hud().is_choice_open():
		game.get_hud()._dlg._choice.confirm()
	return false

func _run():
	game = root.get_node("Game")
	story = root.get_node("Story")
	root.get_node("Debug").auto_dialog = true
	await game.start_checkpoint("indigo_plateau")
	load("res://scripts/state/save_game.gd").enabled = false
	await _idle()
	game.flags.indigo_welcome_done = true
	if not game.item_count("indigo_ticket"):
		game.add_item("indigo_ticket")
	game.flags.indigo_on_platform = true
	game.get_player().global_position = Vector3(-116.4,0,-409.7)
	await story.trigger("indigo_train_board", null)
	await _idle()
	var npc = story.find_npc("Conductor")
	if not npc or game.flags.indigo_on_platform or game.get_player().global_position.distance_to(npc.global_position) > 2:
		printerr("FAIL outbound ", game.get_player().global_position, npc)
		quit(1)
		return
	var dialogue = root.get_node("Dialogue")
	game.remove_item("indigo_ticket")
	dialogue._closed_ms = -1000
	await dialogue.start(npc)
	await _idle()
	if game.flags.indigo_on_platform or not is_instance_valid(npc):
		quit(1)
		return
	game.add_item("indigo_ticket")
	dialogue._closed_ms = -1000
	await dialogue.start(npc)
	await _idle()
	var p = game.get_player()
	print("Express return ", p.global_position)
	if not game.flags.indigo_on_platform or game.item_count("indigo_ticket") != 1 or p.global_position.distance_to(Vector3(-114,0,-411.5)) > 1:
		quit(1)
		return
	await story.trigger("indigo_turnstile_out", null)
	await _idle()
	if game.flags.indigo_on_platform or not game.get_player().controls_enabled:
		quit(1)
		return
	print("PASS Indigo express round trip")
	await preload("compact.gd").settle(self)
	quit(0)

func _idle():
	for i in 15:
		await process_frame
	while game.is_busy() or story.running:
		await process_frame
