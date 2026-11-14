extends Node

const Dex: = preload("res://scripts/dex.gd")
const Fields: = preload("res://scripts/fields.gd")
var wet_body: Node3D
var scent: = false
var visual: Control

func cast(user: Node3D, id: String) -> void :
	var seconds: = float(Dex.move(id).get("field_seconds", 300.0))
	if id == "rain_dance":
		var weather: = _weather()
		var centre: Vector2 = Battle.arena_rect.get_center()
		weather.start_move_rain(centre, maxf(50.0, Battle.arena_rect.size.length()), seconds)
		return
	if id == "water_sport":
		if is_instance_valid(wet_body) and wet_body != user:
			Vfx.clear_wet_aura(wet_body)
		wet_body = user
		var weather: = _weather()
		weather.start_water_sport(Vector2(user.global_position.x, user.global_position.z), float(Dex.move(id).radius), seconds)
		user.set_meta("wet_until", Time.get_unix_time_from_system() + Fields.WET_DRY)
		Vfx.wet_aura(user, Time.get_unix_time_from_system() + Fields.WET_DRY)
		Vfx.defense_buff_fx(user, id)
		user.play_status_gesture(id)
	elif id == "sweet_scent":
		scent = true
		for foe in Moves.targets_of(user):
			Moves._change_stage(foe, "eva", -1, id, user)
	if scent and not is_instance_valid(visual):
		visual = load("res://scripts/vfx_battle_field.gd").new()
		visual.field = self
		visual.arena = Battle.arena_rect
		Vfx._ensure_style_a_layer()
		Vfx._sa_root.add_child(visual)

func _process(_delta: float) -> void :
	if not scent and is_instance_valid(visual):
		visual.queue_free()

func clear() -> void :
	scent = false
	if is_instance_valid(visual):
		visual.queue_free()

func _weather() -> Node:
	var weather: = get_tree().get_first_node_in_group("weather")
	if weather == null:
		weather = load("res://scripts/world/weather.gd").new()
		weather.spawn_enabled = false
		get_tree().current_scene.add_child(weather)
	return weather
