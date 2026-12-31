extends SceneTree
## Offline UI verification. Does not contact the leaderboard or start a save.
var failed := false

func _initialize() -> void:
	ProjectSettings.set_setting("aipro/league_online_enabled", false)
	call_deferred("_run")

func _check(ok: bool, reason: String) -> void:
	if not ok:
		failed = true
		printerr("LEAGUE UI FAILED ", reason)

func _tap(at: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = at
		event.pressed = down
		root.push_input(event, true)
		await process_frame

func _find(parent: Node, phrase: String) -> Label:
	for label in parent.find_children("*", "Label", true, false):
		if label.visible and phrase in label.text:
			return label
	return null

func _run() -> void:
	var game := root.get_node("Game")
	game.state.reset_new_game()
	game.state.player_name = "GREEN"
	game.flags["league_titles"] = 2
	for layout in [Vector2i(844, 390), Vector2i(960, 600), Vector2i(390, 844)]:
		root.size = layout
		await process_frame
		for locale in ["zh_CN", "en"]:
			TranslationServer.set_locale(locale)
			await process_frame
			var score = load("res://scripts/ui/league_score.gd").new()
			root.add_child(score)
			score.show_score({}, ["Terry", "Avery", "葵", "Leroy"], false)
			for i in 100:
				await process_frame
				if score._waiting:
					break
			_check(score._waiting, "continue unavailable")
			for text in ["GREEN", "Terry", "Avery", "葵", "Leroy", "第 2 次夺冠" if locale == "zh_CN" else "TITLE  #2"]:
				var label := _find(score, text)
				_check(label != null and root.get_visible_rect().encloses(label.get_global_rect()), text)
			await _tap(root.get_visible_rect().get_center())
			_check(score._waiting, "tap outside continue dismissed score")
			await _tap(root.get_visible_rect().size * Vector2(0.5, 0.91))
			_check(not score._waiting, "touch did not advance")
			score.queue_free()
			await process_frame
			var ranking = load("res://scripts/ui/league_ranking.gd").new()
			ranking._cache = {"offline": {"_status": 200, "entries": [{"name": "葵", "rank": 1, "score": 17.0}]}, "online": {"_status": 200, "entries": []}}
			root.add_child(ranking)
			await process_frame
			var name_label := _find(ranking, "葵")
			_check(name_label != null and name_label.get_theme_font("font").has_char("葵".unicode_at(0)), "name glyph")
			await _tap(ranking._origin + ranking.TABS[1].get_center() * ranking._scale)
			_check(ranking._tab == 1 and _find(ranking, "本周还没有冠军" if locale == "zh_CN" else "No titles") != null, "empty ranking")
			if DisplayServer.get_name() == "headless":
				ranking._cache.erase("offline")
				await _tap(ranking._origin + ranking.TABS[0].get_center() * ranking._scale)
				_check(ranking._tab == 0 and not ranking._cache.has("offline"), "offline failure cached")
			ranking.focus = {"rank": 1, "name": "葵", "score": 17, "time_ms": 400}
			_check(not ranking._is_other(ranking.focus.duplicate()), "anonymous result duplicated")
			_check(ranking._is_other({"name": "葵"}), "partial result hidden")
			_check(ranking._is_other(ranking.focus.merged({"rank": 2}, true)), "anonymous rival hidden")
			ranking.focus["player_id"] = "self"
			_check(ranking._is_other(ranking.focus.merged({"player_id": "other"}, true)), "same score rival hidden")
			_check(not ranking._is_other({"player_id": "self"}), "self duplicated")
			await _tap(ranking._origin + ranking.BACK_RECT.get_center() * ranking._scale)
			_check(not is_instance_valid(ranking), "touch back did not close")
			print("LEAGUE UI ", layout, " ", locale)
	print("LEAGUE UI ", "FAILED" if failed else "passed")
	await preload("compact.gd").settle(self)
	quit(1 if failed else 0)
