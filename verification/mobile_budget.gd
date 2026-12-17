extends SceneTree
func _initialize():
	call_deferred("run")

func run():
	var settings = root.get_node("Settings")
	settings.mobile_web = true
	assert(settings.mobile_physics())
	var base: float = settings.render_scale(390)
	settings._process(2.0)
	assert(settings.render_scale(390) == base)
	for i in 100: settings._process(0.078)
	assert(is_equal_approx(settings.render_scale(390),base*0.76))
	for i in 300: settings._process(1.0/30)
	assert(is_equal_approx(settings.render_scale(390),base*0.76))
	for i in 500: settings._process(1.0/30)
	assert(is_equal_approx(settings.render_scale(390),base))
	print("PASS mobile sustained load and recovery")
	quit()
