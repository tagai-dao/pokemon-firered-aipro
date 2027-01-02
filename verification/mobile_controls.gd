extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	# Hold the world scene while checkpoint dependencies load in headless mode.
	var _world_scene = load("res://scenes/world/overworld.tscn")
	var game = root.get_node("Game")
	var touch = root.get_node("Touch")
	var debug = root.get_node("Debug")
	debug.auto_dialog = true
	debug.no_encounters = true
	root.get_node("Settings").mobile_web = true
	game.state.reset_new_game()
	var mon = game.state.add_starter("Charmander", 20)
	mon.moves = ["scratch", "ember", "growl", "leer"]
	await root.get_node("Transitions").go_to("res://scenes/world/overworld.tscn", "start", true)
	TranslationServer.set_locale("zh_CN")
	var font = load("res://assets/fonts/AiproNotoSansSC.ttf")
	# Player names on the League board aren't restricted to the translation catalog.
	for glyph in "葵晓岚雨神风さくらアオイ":
		if not font.has_char(String(glyph).unicode_at(0)):
			printerr("Missing public name glyph: ", glyph)
			quit(1)
			return
	for file in ["zh_CN.json", "zh_CN_dialogue.json", "zh_CN_draft.json", "zh_CN_upstream_072.json"]:
		var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/i18n/" + file))
		for translation in catalog.values():
			for letter in String(translation):
				var code := String(letter).unicode_at(0)
				if (code >= 0x3400 and code <= 0x9fff and not font.has_char(code)) or (code >= 0xe000 and code <= 0xf8ff) or code in [0xfffd, 0x25a1, 0x2047]:
					printerr("Missing or damaged glyph in ", file, ": ", translation)
					quit(1)
					return
	var event := InputEventScreenTouch.new()
	event.pressed = true
	touch._input(event)
	touch._end(0)
	var hud = game.get_hud()
	var at: Vector3 = game.get_player().global_position + Vector3(1, 0, 0)
	var ball = load("res://scripts/world/starter_ball.gd").new()
	current_scene.add_child(ball)
	ball.global_position = at
	var wild = root.get_node("Encounters").spawn_creature({"species":"Pidgey", "level":2}, current_scene, at)
	for pair in [[ball, "查看"], [wild, "战斗"]]:
		hud.show_interact_prompt(pair[0])
		var bar = hud._prompt
		if not hud.interact_available() or bar.get_child_count() != 1 or not bar.get_child(0).text.begins_with(pair[1]):
			printerr("Missing touch prompt: ", pair[1])
			quit(1)
			return
		var rect: Rect2 = hud.interact_prompt_rect()
		touch._begin(5, rect.get_center())
		if not Input.is_action_pressed("interact"):
			printerr("Tap missed the overhead prompt")
			quit(1)
			return
		touch._end(5)
	var battle = root.get_node("Battle")
	var sizes := [Vector2i(844, 390), Vector2i(667, 290), Vector2i(390, 844), Vector2i(1024, 768)]
	var pause = hud.pause_menu
	pause.open()
	for window_size in sizes:
		root.size = window_size
		for frame in 10:
			await process_frame
		var bounds := root.get_visible_rect()
		var menu: Rect2 = pause._win.get_global_rect()
		var partner: Rect2 = pause._showcase.get_global_rect()
		var clear: bool = touch.visible and not pause._footer_pill.visible and pause._showcase.visible
		clear = clear and bounds.encloses(menu) and bounds.encloses(partner) and not menu.intersects(partner)
		for pad in [touch.dpad_rect(0), touch.dpad_rect(1), touch.dpad_rect(2), touch.dpad_rect(3), touch.a_rect(), touch.b_rect()]:
			clear = clear and not pad.intersects(menu) and not pad.intersects(partner)
		print("Pause layout ", window_size, " ", bounds, " ", menu, " ", partner)
		if not clear:
			printerr("Pause menu overlaps touch controls at ", window_size)
			quit(1)
			return
	pause.close()
	await battle.start_battle(wild)
	for window_size in sizes:
		root.size = window_size
		await process_frame
		await process_frame
		var bounds := root.get_visible_rect()
		if not bounds.encloses(touch.dpad_rect(1)) or touch.dpad_action_at(touch.dpad_rect(1).get_center()) != "pk_down":
			printerr("Down button out of bounds at ", window_size)
			quit(1)
			return
		for index in 4:
			var rect: Rect2 = hud.battle_hud.move_rect(index)
			if not rect.has_area() or not bounds.encloses(rect) or not touch._battle_hit(5, rect.get_center()):
				printerr("Battle move hit test failed at ", window_size, " slot ", index, " rect ", rect)
				quit(1)
				return
			touch._process(touch.MOVE_WAIT_SECS + 0.01)
			if not Input.is_action_pressed("move_%d" % (index + 1)):
				printerr("Delayed skill press did not fire")
				quit(1)
				return
			touch._end(5)
	await battle.end_battle("fled")
	print("Chinese glyph coverage, touch prompts, down button and all four skill hit targets passed.")
	await preload("audio_shutdown.gd").drain(self)
	quit()
