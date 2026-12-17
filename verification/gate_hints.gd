extends SceneTree
func _initialize():
	call_deferred("run")
func run():
	var game = root.get_node("Game")
	var door = load("res://scripts/door.gd").new()
	door.target_spawn = "r23_gate_out"
	var keys = door.BADGE_CITIES.keys()
	door.requires_flag = ",".join(keys)
	for locale in ["en","zh_CN"]:
		TranslationServer.set_locale(locale)
		for mask in 256:
			var count := 0
			var expected := PackedStringArray()
			for i in 8:
				game.flags[keys[i]] = bool(mask & (1<<i))
				if not game.flags[keys[i]]:
					count += 1
					var label = keys[i].replace("_"," ").to_upper() + " · " + door.BADGE_CITIES[keys[i]]
					if locale == "zh_CN":
						label = ["灰色徽章 · 深灰市","蓝色徽章 · 华蓝市","橙色徽章 · 枯叶市","彩虹徽章 · 玉虹市","粉红徽章 · 浅红市","金色徽章 · 金黄市","深红徽章 · 红莲岛","绿色徽章 · 常青市"][i]
					expected.append(label)
			var lines = door._gate_lines()
			if "\n".join(lines.slice(1)) != "\n".join(expected) or door._flags_met() != (count == 0) or lines.size() != (0 if count == 0 else 1+ceili(count/2.0)):
				printerr("FAIL ",mask," ",lines)
				quit(1)
				return
			if mask == 253: print(locale," ",lines)
	door.free()
	print("GATE PASS 512")
	quit()
