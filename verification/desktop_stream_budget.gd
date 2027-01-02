extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var Builder = load("res://scripts/world/world_builder.gd")
	var first = Builder.new()
	var second = Builder.new()
	Builder._slice_usec = 2000
	Builder._pace_usec = 10000
	for builder in [first, second]:
		builder._limit_usec = 4000
		builder._desktop_web = true
		builder._work_usec = 10000
		assert(builder._slice() == 4000)
		builder.terrain_complete = true
		assert(builder._slice() == 2000)
	second._work_usec += 900
	assert(second._slice() == 1100)
	second._work_usec += 3000
	assert(second._slice() == Builder.SLICE_MIN)
	second.urgent = true
	assert(second._slice() == 4000)
	second.urgent = false
	second.boosted = true
	assert(second._slice() == 4000)
	second.boosted = false
	second._desktop_web = false
	assert(second._slice() == 4000)
	second._paced = true
	assert(second._slice() == 2000)
	first.free()
	second.free()
	print("PASS desktop decoration pacing, collision priority and unchanged mobile budget")
	quit()
