extends WorldEnvironment





const DEFAULT_ENV: = "res://resources/look/interior_env.tres"

var _poll: = 0.0
var _path: = ""
var _sun_scale: = -1.0


func _process(delta: float) -> void :
	_poll += delta
	if _poll < 0.25:
		return
	snap()






func _maybe_use_flashlight() -> void :
	var b: = _room_bucket()
	if b == null:
		return
	var flag: = String(b.get_meta("env_flag", ""))
	if flag == "" or Game.flags.get(flag, false):
		return
	if Game.item_count("flashlight") <= 0 or Battle.in_battle or Game.cutscene:
		return
	Game.flags[flag] = true
	environment = load(String(b.get_meta("env_lit", "")))
	var story: = get_node_or_null("/root/Story")
	if story != null and story.has_method("say"):
		story.say("", ["%s used the FLASHLIGHT!" % Game.state.player_name])



func _room_bucket() -> Node:
	var p: = get_tree().get_first_node_in_group("player") as Node3D
	if p == null:
		return null
	var pos: = Vector2(p.global_position.x, p.global_position.z)
	for b in get_parent().get_children():
		var room: = b.get_node_or_null("Room") as Node3D
		if room == null:
			continue
		var size = room.get("size")
		if size == null:
			continue
		if Rect2(Vector2(room.global_position.x, room.global_position.z) - size * 0.5, size).has_point(pos):
			return b
	return null



func force() -> void :
	_path = ""
	snap()





func snap() -> void :
	_poll = 0.0
	_maybe_use_flashlight()
	var path: = _env_for_player()
	if path == _path:
		return
	_path = path
	environment = load(path)
	_sun_scale = _sun_scale_for_player()
	var sun: = get_tree().get_first_node_in_group("sun")
	if sun and _sun_scale >= 0.0:
		sun.energy_scale = _sun_scale


	var s: = get_node_or_null("/root/Settings")
	if s and s.has_method("apply_quality_env"):
		s.apply_quality_env(environment)




func _sun_scale_for_player() -> float:
	var p: = get_tree().get_first_node_in_group("player") as Node3D
	if p == null:
		return -1.0
	var pos: = Vector2(p.global_position.x, p.global_position.z)
	for b in get_parent().get_children():
		var room: = b.get_node_or_null("Room") as Node3D
		if room == null:
			continue
		var size = room.get("size")
		if size == null:
			continue
		if Rect2(Vector2(room.global_position.x, room.global_position.z) - size * 0.5, size).has_point(pos):
			return float(b.get_meta("sun_scale", -1.0))
	return -1.0


func _env_for_player() -> String:
	var p: = get_tree().get_first_node_in_group("player") as Node3D
	if p == null:
		return DEFAULT_ENV
	var pos: = Vector2(p.global_position.x, p.global_position.z)
	for b in get_parent().get_children():
		var room: = b.get_node_or_null("Room") as Node3D
		if room == null:
			continue
		var size = room.get("size")
		if size == null:
			continue
		if Rect2(Vector2(room.global_position.x, room.global_position.z) - size * 0.5, size).has_point(pos):


			var lit: = String(b.get_meta("env_lit", ""))
			var flag: = String(b.get_meta("env_flag", ""))
			if lit != "" and flag != "" and Game.flags.get(flag, false):
				return lit
			return String(b.get_meta("env", DEFAULT_ENV))
	return DEFAULT_ENV
