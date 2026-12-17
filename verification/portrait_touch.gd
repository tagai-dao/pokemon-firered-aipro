extends SceneTree

var studio
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func _touch(index: int, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.pressed = down
	studio._gui_input(event)

func _move(index: int, x: float) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.relative = Vector2(x, 0)
	studio._gui_input(event)

func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label, " angle=", studio.preview._turn)
	failed = failed or not ok

func _run() -> void:
	studio = load("res://scripts/ui/portrait_studio.gd").new()
	root.add_child(studio)
	_touch(0, true)
	_move(0, 100)
	studio._process(4.0)
	_check(is_equal_approx(studio.preview._turn, 1.5), "hold four seconds")
	_touch(1, true)
	_move(1, -70)
	_touch(1, false)
	studio._process(3.0)
	_check(is_equal_approx(studio.preview._turn, 1.5) and studio._finger == 0, "ignore second finger")
	_touch(0, false)
	studio._process(2.5)
	_check(is_equal_approx(studio.preview._turn, 1.5), "hold after release")
	for tick in 120:
		studio._process(1.0/60.0)
	_check(absf(studio.preview._turn) < 0.16, "return to idle")
	_touch(0, true)
	_move(0, 120)
	studio.hide()
	studio.show()
	_check(studio._finger == -1 and studio._hold_angle == 0.0, "reset on hide")
	var angle: float = studio.preview._turn
	_touch(1, true)
	_move(1, -50)
	_check(is_equal_approx(studio.preview._turn, angle - 0.75), "new gesture after reopen")
	_touch(1, false)
	studio.preview._species = "Squirtle"
	studio.preview._turn = 0.0
	_touch(0, true)
	_move(0, -150)
	_touch(0, false)
	studio._process(2.5)
	_check(is_equal_approx(studio.preview._turn, -2.25), "Squirtle drag and hold")
	var low := INF
	var high := -INF
	for tick in 600:
		studio._process(1.0/60.0)
		if tick >= 180:
			low = minf(low, studio.preview._turn)
			high = maxf(high, studio.preview._turn)
	print("Squirtle idle range from 3s to 10s after hold = ", low, " to ", high)
	_check(low >= -0.083 and high <= -0.029 and high - low > 0.035, "Squirtle returns to idle arc")
	studio.free()
	quit(1 if failed else 0)
