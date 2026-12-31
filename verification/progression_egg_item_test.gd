extends SceneTree

const Mon = preload("res://scripts/stats/mon.gd")
var failures := 0
var checks := 0

func check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("PASS: " + label)
	else:
		print("FAIL: " + label)
		failures += 1

func _initialize() -> void:
	call_deferred("run_test")

func run_test() -> void:
	var game = root.get_node("Game")
	var progression = root.get_node("Progression")
	var egg = Mon.create_egg("Growlithe", 100)
	game.state.party = [egg]
	game.state.companions = {}
	game.state.bag["rare_candy"] = 1
	game.state.bag["fire_stone"] = 1
	var initial_level: int = egg.level
	var initial_xp: int = egg.xp
	var candy: Dictionary = progression.use_item("rare_candy", 0)
	check(not candy.get("ok", false), "rare candy rejected for egg")
	check(game.state.item_count("rare_candy") == 1, "rare candy retained")
	check(egg.level == initial_level and egg.xp == initial_xp, "egg level and XP unchanged")
	var stone: Dictionary = progression.use_item("fire_stone", 0)
	check(not stone.get("ok", false), "fire stone rejected for egg")
	check(game.state.item_count("fire_stone") == 1, "fire stone retained")
	check(egg.species == "Growlithe" and egg.egg, "egg species and egg state unchanged")
	print("RESULT: %s (%d checks, %d failure(s))" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(1 if failures else 0)
