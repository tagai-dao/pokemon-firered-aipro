extends SceneTree
## In a fresh local test profile, enter the tower before any portrait is cached.

func _initialize() -> void:
	ProjectSettings.set_setting("aipro/league_online_enabled", false)
	call_deferred("_run")


func _switch_and_exit(room: Node, game: Node) -> bool:
	room.open()
	var before: String = room.mode
	var event := InputEventAction.new()
	event.action = "pk_right"
	event.pressed = true
	room._input(event)
	var switched: bool = room.panel.visible and room.mode != before
	event.action = "pk_back"
	room._unhandled_input(event)
	return switched and not room.panel.visible and not game.menu_open and game.get_player().controls_enabled


func _run() -> void:
	var game = root.get_node("Game")
	var tower = root.get_node("BattleTower")
	var offline := "--offline-media" in OS.get_cmdline_user_args()
	if offline:
		# Observe the loader calls made by the room. Polling region status
		# ourselves would start requests for any portraits the room missed.
		JavaScriptBridge.eval("""
		(() => {
			const status = window.aiproRegionStatus;
			const failed = new Set();
			window.aiproRegionStatus = (key, optional) => {
				const state = status(key, optional);
				if (optional && key.startsWith("portrait-") && state === "failed") failed.add(key);
				return state;
			};
			window.qaTower = {failed, status};
		})()
		""")
	game.state.reset_new_game()
	await game.start_checkpoint("battle_tower")
	var room = get_first_node_in_group("battle_tower_room")
	if room == null or room.challenge_buttons.is_empty():
		printerr("FAIL tower room unavailable")
		quit(1)
		return
	if not _switch_and_exit(room, game):
		printerr("FAIL tower controls locked")
		quit(1)
		return
	var total := 0
	var loaded := 0
	var failed := 0
	var deadline := Time.get_ticks_msec() + (30000 if offline else 10000)
	while true:
		total = 0
		loaded = 0
		for button in room.challenge_buttons:
			if tower.is_rental(button.definition):
				total += 1
				if button.portrait != null:
					loaded += 1
		if offline:
			failed = int(JavaScriptBridge.eval("window.qaTower.failed.size"))
		if loaded + failed == total or Time.get_ticks_msec() >= deadline:
			break
		await process_frame
	if offline:
		JavaScriptBridge.eval("window.aiproRegionStatus = window.qaTower.status; delete window.qaTower")
	if total == 0 or loaded != (0 if offline else total) or loaded + failed != total:
		printerr("FAIL tower portraits ", loaded, "/", total, " failed=", failed)
		quit(1)
		return
	if not _switch_and_exit(room, game):
		printerr("FAIL tower controls locked after portrait requests")
		quit(1)
		return
	print("TOWER_CONTROLS_OK portraits=", loaded, "/", total, " failed=", failed, " reopened=true")
	await preload("audio_shutdown.gd").drain(self)
	quit()
