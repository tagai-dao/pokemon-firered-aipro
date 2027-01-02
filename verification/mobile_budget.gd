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
	settings.mobile_web = false
	settings.resolution = 0
	var desktop: float = settings.render_scale(900)
	for i in 30: settings._update_scene_budget(0.04)
	assert(is_equal_approx(settings.render_scale(900), desktop))
	for i in 150: settings._update_scene_budget(0.04)
	assert(is_equal_approx(settings.render_scale(900), desktop * 0.76))
	settings.resolution = 1
	assert(is_equal_approx(settings.render_scale(900), 0.8))
	settings.resolution = 0
	for i in 1600: settings._update_scene_budget(1.0 / 60)
	assert(is_equal_approx(settings.render_scale(900), desktop))
	print("PASS desktop sustained load, explicit preset and recovery")
	settings.compact_web = true
	assert(settings.default_quality(false) == 0 and settings.mobile_physics())
	settings.quality = 1
	settings.resolution = 1
	assert(settings.is_high() and not settings.mobile_web)
	assert(is_equal_approx(settings.render_scale(900), 0.8))
	_test_approach(settings)
	settings.compact_web = false
	assert(settings.default_quality(false) == 1)
	print("PASS reduced desktop defaults preserve controls and explicit presets")
	settings.software_web = true
	assert(settings.default_quality(false) == 0)
	settings.quality = 0
	assert(is_equal_approx(settings.render_scale(900), 0.8))
	settings.resolution = 0
	assert(is_equal_approx(settings.render_scale(900), 0.3))
	assert(is_equal_approx(settings.render_scale(1800), 0.15))
	settings.quality = 1
	assert(is_equal_approx(settings.render_scale(900), desktop))
	settings.software_web = false
	print("PASS software rendering reduces only automatic low-quality scenes")
	_test_room_lights(settings)
	quit()


func _test_approach(settings: Node) -> void:
	var stream = load("res://scripts/world/zone_streamer.gd").new()
	stream.neighbor_range = 44.0
	stream.zones = {"city": {"rect": [-44, -195, 88, 90]}}
	var player := CharacterBody3D.new()
	root.add_child(player)
	player.global_position = Vector3(0, 0, -52)
	var distance: float = stream._rect_dist("city", player.global_position)
	assert(distance == 53.0)
	for motion in [Vector3.ZERO, Vector3.FORWARD * 4.0, Vector3.RIGHT * 7.0, Vector3.BACK * 7.0]:
		player.velocity = motion
		assert(not stream._near_enough("city", distance, stream._approach_point(player)))
	player.velocity = Vector3.FORWARD * 7.0
	assert(stream._near_enough("city", distance, stream._approach_point(player)))
	assert(stream._in_range("city", player.global_position))
	stream.zones.city.stream_radius = 17.0
	assert(not stream._near_enough("city", distance, stream._approach_point(player)))
	stream.zones.city.erase("stream_radius")
	settings.compact_web = false
	assert(not stream._near_enough("city", distance, stream._approach_point(player)))
	assert(stream._near_enough("city", 44.0, stream._approach_point(player)))
	assert(not stream._in_range("city", player.global_position))
	player.free()
	stream.free()
	settings.compact_web = true
	print("PASS look ahead only when running towards a map, preserve explicit limits")


func _test_room_lights(settings: Node) -> void:
	settings.web_light_limit = 2
	var house := Node3D.new()
	root.add_child(house)
	var player := Node3D.new()
	house.add_child(player)
	player.add_to_group("player")
	var env = load("res://scripts/interiors/room_env.gd").new()
	house.add_child(env)
	var room := Node3D.new()
	for i in 5:
		var lamp := OmniLight3D.new()
		lamp.name = "Lamp%d" % i
		lamp.position.x = i * 3.0
		lamp.shadow_enabled = true
		lamp.visible = i != 2
		room.add_child(lamp)
	house.add_child(room)
	# Native runs have no web renderer to connect the late-room signal.
	if not OS.has_feature("web"):
		env._configure_lamps(room)
	env._nearest_lamps()
	for i in 5:
		assert(room.get_child(i).visible == (i < 2))
		assert(not room.get_child(i).shadow_enabled)
	player.position.x = 12.0
	env._nearest_lamps()
	for i in 5:
		assert(room.get_child(i).visible == (i > 2))
	house.free()
	settings.web_light_limit = 0
	assert(get_nodes_in_group("web_room_lamp").is_empty())
	print("PASS streamed indoor lights follow the player and preserve hidden lamps")
