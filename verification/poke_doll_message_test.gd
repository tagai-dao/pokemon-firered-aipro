extends SceneTree

var checks := 0
var failures := 0

func check(condition: bool, label: String) -> void:
	checks += 1
	print(("PASS: " if condition else "FAIL: ") + label)
	if not condition:
		failures += 1

func _initialize() -> void:
	call_deferred("run_test")

func run_test() -> void:
	var game = root.get_node("Game")
	var battle = root.get_node("Battle")
	var progression = root.get_node("Progression")
	var trainer_message := "There's no running from a trainer battle!"
	game.state.bag["poke_doll"] = 1
	battle.in_battle = false
	battle.trainer_battle = {}
	var outside: Dictionary = progression.use_item("poke_doll", -1)
	check(not outside.get("ok", false), "outside battle: rejected")
	check(outside.get("text", "") != trainer_message, "outside battle: no trainer battle message (actual: %s)" % outside.get("text", ""))
	check(game.state.item_count("poke_doll") == 1, "outside battle: doll retained")
	battle.in_battle = true
	battle.trainer_battle = {"name": "Trainer"}
	var trainer: Dictionary = progression.use_item("poke_doll", -1)
	check(not trainer.get("ok", false), "trainer battle: rejected")
	check(trainer.get("text", "") == trainer_message, "trainer battle: original message retained")
	check(game.state.item_count("poke_doll") == 1, "trainer battle: doll retained")
	print("RESULT: %s (%d checks, %d failure(s))" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(1 if failures else 0)
