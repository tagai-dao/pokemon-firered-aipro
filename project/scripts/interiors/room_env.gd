extends WorldEnvironment





const BlobShadow: = preload("res://scripts/interiors/blob_shadow.gd")
const DEFAULT_ENV: = "res://resources/look/interior_env.tres"

var _poll: = 0.0
var _path: = ""
var _sun_scale: = -1.0
var _default_sun_scale: = 0.4
var _last_bucket: Node = null
var _graded: Node
var _graded_path := ""

func _ready() -> void :
	var sun: = get_parent().get_node_or_null("Sun")
	if sun != null: _default_sun_scale = sun.energy_scale


	for room in get_parent().get_children():
		_configure_lamps(room)
	# Streamed rooms often arrive after the environment's _ready. Apply
	# the same lamp budget before their first WebGL shadow pass.
	if OS.has_feature("web"):
		get_parent().child_entered_tree.connect(_configure_lamps)


func _configure_lamps(room: Node) -> void:
	for child in room.get_children():
		if child is OmniLight3D and String(child.name).begins_with("Lamp"):
			child.shadow_enabled = false
			if Settings.web_light_limit > 0 and child.visible:
				child.add_to_group("web_room_lamp")


# Large rooms can exceed the compact renderer's light array. Keep lights
# by the player in preference to lamps at the other end of the building.
func _nearest_lamps() -> void:
	var lamps := get_tree().get_nodes_in_group("web_room_lamp")
	var player := Game.get_player()
	if not is_instance_valid(player):
		return
	if lamps.size() > Settings.web_light_limit:
		var focus := player.global_position
		lamps.sort_custom(func(a, b):
			return a.global_position.distance_squared_to(focus) < b.global_position.distance_squared_to(focus))
	for i in lamps.size():
		var on := i < Settings.web_light_limit
		if lamps[i].visible != on:
			lamps[i].visible = on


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
	var near: Node = null
	for b in get_parent().get_children():
		var room: = b.get_node_or_null("Room") as Node3D
		if room == null:
			continue
		var size = room.get("size")
		if size == null:
			continue
		var r: = Rect2(Vector2(room.global_position.x, room.global_position.z) - size * 0.5, size)
		if r.has_point(pos):
			_last_bucket = b
			return b


		if b == _last_bucket and r.grow(3.0).has_point(pos):
			near = b
	return near



func force() -> void :
	_path = ""
	snap()





func snap() -> void :
	_poll = 0.0
	if Settings.web_light_limit > 0:
		_nearest_lamps()
	for grp in ["player", "npc", "wild"]:
		for n in get_tree().get_nodes_in_group(grp):
			if n is CharacterBody3D:
				BlobShadow.ensure(n)
	_maybe_use_flashlight()
	var path: = _env_for_player()
	var wanted_sun: = _sun_scale_for_player()
	if RenderingServer.get_current_rendering_method()=="gl_compatibility" and (_graded_path!=path or _last_bucket!=_graded):
		var post:=get_parent().get_node_or_null("PostFX")
		if post and post.has_method("set_room_curve") and post.is_node_ready():
			post.set_room_curve(preload("res://scripts/coast/room_grade.gd").for_room(_last_bucket,path))
			_graded_path=path
			_graded=_last_bucket
	if wanted_sun < 0.0: wanted_sun = _default_sun_scale
	if path == _path and wanted_sun == _sun_scale:
		return
	_path = path
	environment = load(path)
	_sun_scale = wanted_sun
	var sun: = get_parent().get_node_or_null("Sun")
	if sun != null:
		sun.energy_scale = _sun_scale


	var s: = get_node_or_null("/root/Settings")
	if s and s.has_method("apply_quality_env"):
		s.apply_quality_env(environment)




func _sun_scale_for_player() -> float:
	var b: = _room_bucket()
	return -1.0 if b == null else float(b.get_meta("sun_scale", -1.0))


func _env_for_player() -> String:
	var b: = _room_bucket()
	if b == null:
		return DEFAULT_ENV


	var lit: = String(b.get_meta("env_lit", ""))
	var flag: = String(b.get_meta("env_flag", ""))
	if lit != "" and flag != "" and Game.flags.get(flag, false):
		return lit
	return String(b.get_meta("env", DEFAULT_ENV))
