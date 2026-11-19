extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var language = root.get_node("LocalLanguage")
	var samples := {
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
	print("Dialogue tests passed for zh_CN and en")
	quit()
