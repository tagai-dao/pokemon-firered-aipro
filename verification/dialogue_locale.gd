extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var language = root.get_node("LocalLanguage")
	var samples := {
		"Rapidash ignores you!": "烈焰马不听你的指挥！",
		"Stomp": "踩踏",
		"Your party is fully healed!": "你队伍里的宝可梦都恢复健康了！",
		"Your party is full!": "你的队伍已经满了！",
		"Welcome to our Pokémon Center!": "欢迎来到宝可梦中心！",
		"The cruise ship's party should be\nover by now.": "游轮的聚会应该已经结束了",
		"Wild Rattata appeared!": "野生的小拉达出现了！",
		"Go, Pikachu!": "上吧，皮卡丘！",
		"{PLAYER}, this is your first battle.\nLet me show you how it's done.": "{PLAYER}，这是你的第一场对战。我来教你怎么打。",
		"Come back, Tango!": "回来吧，Tango！",
		"Only 3 Pokémon may fight here!": "这里只允许派出3只宝可梦！",
		"That Pokémon isn't in your battle team.": "这只宝可梦不在你的出战队伍中。",
		"A good matchup helps, but an attack still needs to connect!": "属性占优也得打中对手才行！",
		"A little more practice, then we will try the GYM again.\\lA narrow trail branches south just west of here.": "再练一会儿，我们就去挑战道馆。\n从这里稍往西，有条向南的小路。",
		"CERULEAN CITY POKéMON GYM\\lLEADER: MISTY\\pThe Tomboyish Mermaid!": "华蓝市宝可梦道馆\n馆主：小霞\n活泼俏皮的美人鱼！",
		"Do you need some game COINS?\nWould you like to buy some?\n(You have ₽381.)": "想买游戏代币吗？（你有₽381。）",
		"Are you off to ROCK TUNNEL, too?\\pHa?": "你也要去岩山隧道吗？\n啊？",
		"Welcome to SAFFRON POKéMON GYM!": "欢迎来到金黄市宝可梦道馆！",
		"PEWTER CITY POKé MART": "深灰市友好商店",
	}
	for locale in ["zh_CN", "en"]:
		TranslationServer.set_locale(locale)
		for message in samples:
			var actual: String = language.dialogue(message)
			var expected: String = samples[message] if locale == "zh_CN" else message
			if actual != expected:
				printerr(locale, " ", message, " -> ", actual)
				quit(1)
				return
	# The battle callout uses a custom face. Require a bundled CJK fallback
	# even on desktop systems that could silently supply their own font.
	var popup = load("res://scripts/ui/fx_popups.gd")
	var face: FontVariation = popup.Pop.heavy_font()
	for ch in "野生的小拉达出现了！你队伍里的宝可梦都恢复健康了！":
		var covered := false
		for fallback in face.fallbacks:
			if fallback.has_char(ch.unicode_at(0)):
				covered = true
				break
		if not covered:
			printerr("Missing battle glyph: ", ch)
			quit(1)
			return
	print("Dialogue tests passed for zh_CN and en")
	quit()
