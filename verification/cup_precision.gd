extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var league = load("res://scripts/league/league.gd")
	var entrants := []
	for i in 15:
		entrants.append({"id":"test%d" % i, "bst":379.5 if i == 2 else 379.0 + 1.0 / 3.0})
	if not league.start_cup({"entrants":entrants}):
		quit(1)
		return
	var rng := RandomNumberGenerator.new()
	var ok: bool = league._sim("test1","test2",rng) == "test2" and league._sim("test1","test3",rng) == "test1"
	print("CUP_PRECISION ",ok)
	quit(0 if ok else 1)
