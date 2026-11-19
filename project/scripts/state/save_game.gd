class_name SaveGame
extends RefCounted





const DEFAULT_PATH: = "user://save.json"

static var path: = DEFAULT_PATH

static var enabled: = false
static var web_recovery := false



const Compat: = preload("res://scripts/state/save_compat.gd")
const OLD_SUFFIX: = ".pre-0.4.0"


static func compatible(d: Dictionary) -> bool:
	return Compat.compatible(d)



static func too_old() -> bool:
	if not FileAccess.file_exists(path):
		return false
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d is Dictionary and d.get("state") is Dictionary and not compatible(d)



static func peek() -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (d is Dictionary and d.get("state") is Dictionary):
		push_warning("[save] %s is not a valid save" % path)
		return {}
	if not compatible(d):
		push_warning("[save] %s has an incompatible save format" % path)
		return {}
	if not ResourceLoader.exists(String(d.get("scene", ""))):
		push_warning("[save] %s points at a missing scene: %s" % [path, d.get("scene")])
		return {}
	return migrate_layout(d)


static func migrate_layout(d: Dictionary) -> Dictionary:


	if int(d.get("world_layout", 0)) >= 1 or d.get("scene") != "res://scenes/world/overworld.tscn":
		return d
	var pos: Variant = d.get("pos")
	if pos is Array and pos.size() == 3 and float(pos[0]) >= 7.0 and float(pos[0]) < 30.0\
	and float(pos[2]) <= -213.0 and float(pos[2]) >= -253.5:
		var flags: Dictionary = d.get("state", {}).get("flags", {})
		d["spawn"] = "r2_cave" if d.get("spawn") == "r2_cave" and flags.get("thunder_badge", false) else "r2_works"
		d["pos"] = null
	d["world_layout"] = 1
	return d


static func exists() -> bool:
	return not peek().is_empty()




static func has_file() -> bool:
	return FileAccess.file_exists(path)



static func summary_rows(d: Dictionary) -> Array:
	var st: Dictionary = d.get("state", {})
	var party = st.get("party", [])
	return [
		["PLAYER", str(st.get("player_name", GameState.DEFAULT_PLAYER_NAME))], 
		["TIME", GameState.format_time(float(st.get("play_time", 0.0)))], 
		["POKéMON", str(party.size() if party is Array else 0)], 
		["LOCATION", str(d.get("location", "?"))], 
	]



static func snapshot() -> Dictionary:
	var tower: = Game.get_tree().root.get_node_or_null("BattleTower")
	if tower != null and tower.story_state != null:
		var safe: Dictionary = tower.entry_snapshot.duplicate(true)
		safe["state"] = tower.story_state.to_dict()
		return safe
	var tree: = Game.get_tree()
	var scene: = tree.current_scene
	var d: = {"state": Game.state.to_dict(), "scene": scene.scene_file_path if scene else "", 
		"spawn": "", "pos": null, "row": 0, "location": location_name(), 
		"saved_at": int(Time.get_unix_time_from_system()), "world_layout": 1}
	var p: = Game.get_player()
	if p:
		d.spawn = nearest_spawn(p.global_position)
		d.pos = [p.global_position.x, p.global_position.y, p.global_position.z]
		d.row = int(p.row)
	return d


static func _stamp(d: Dictionary) -> void:
	var now := Time.get_unix_time_from_system()
	d["saved_at"] = int(now)
	d["saved_at_ms"] = int(now * 1000.0)
	d["game_version"] = Compat.game_version()
	d["save_schema"] = Compat.SCHEMA_VERSION


static func _record_web_checkpoint(serialized: String) -> void:
	JavaScriptBridge.get_interface("window").aiproRecordCheckpoint(serialized)


static func checkpoint_web(arrived := false) -> bool:
	if not web_recovery or not can_autosave(arrived):
		return false
	var player := Game.get_player()
	# Position is already set by the transition, even before the next physics tick.
	if not arrived and not (player.controls_enabled and player.is_on_floor()):
		return false
	var d := snapshot()
	_stamp(d)
	_record_web_checkpoint(JSON.stringify(d))
	return true


# Defeat has already been settled. A WebKit restart during dialogue or scene loading
# must resume at the heal point without charging the player a second time.
static func checkpoint_whiteout(point: Dictionary) -> void:
	if not web_recovery or not enabled:
		return
	var scene := str(point.get("scene", ""))
	var pos: Variant = point.get("pos")
	if not ResourceLoader.exists(scene) or not pos is Array or pos.size() != 3:
		return
	var d := snapshot()
	# Battle Tower snapshots deliberately restore the state from before the challenge.
	if Game.get_tree().root.get_node("BattleTower").story_state != null:
		return
	d.merge({"scene": scene, "spawn": "", "pos": pos, "row": int(point.get("facing", 0)),
		"location": scene.get_file().get_basename().trim_suffix("_interiors").capitalize(),
		"heal_return": true}, true)
	_stamp(d)
	_record_web_checkpoint(JSON.stringify(d))


static func write(d: Dictionary, recovering := false) -> bool:
	if not recovering:
		_stamp(d)
	if too_old():
		DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(path + OLD_SUFFIX))
	var tmp: = path + ".tmp"
	var f: = FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("[save] cannot write %s (%s)" % [tmp, error_string(FileAccess.get_open_error())])
		return false
	var serialized := JSON.stringify(d, "\t")
	f.store_string(serialized)
	f.close()
	var err: = DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path))
	if err != OK:
		push_warning("[save] rename failed: %s" % error_string(err))
	elif web_recovery and not recovering:
		_record_web_checkpoint(serialized)
	return err == OK


static func recover_web_checkpoint() -> void:
	if not web_recovery:
		return
	var raw := str(JavaScriptBridge.eval("window.aiproReadCheckpoint()"))
	if raw.is_empty():
		return
	var recovered: Variant = JSON.parse_string(raw)
	if not recovered is Dictionary or not recovered.get("state") is Dictionary:
		return
	if not compatible(recovered) or not ResourceLoader.exists(str(recovered.get("scene", ""))):
		return
	if _saved_at_ms(recovered) > _saved_at_ms(peek()):
		write(recovered, true)


static func _saved_at_ms(d: Dictionary) -> int:
	return int(d.get("saved_at_ms", int(d.get("saved_at", 0)) * 1000))


static func save_now() -> bool:
	var ok: = write(snapshot())
	Debug.log("[save] %s -> %s" % [path, "ok" if ok else "FAILED"])
	return ok


static func can_autosave(arrived := false) -> bool:
	return enabled and Game.get_player() != null and not Battle.in_battle and not Battle._ambush\
	and not Game.cutscene and not Game.talking and (arrived or not Transitions.busy())



static func autosave() -> void :
	if not can_autosave():
		return
	if save_now():
		var h: = Game.get_hud()
		if h and h.has_method("show_saving"):
			h.show_saving()



static func restore() -> bool:
	var d: = peek()
	if d.is_empty():
		return false
	Game.state.from_dict(d.state)
	var pos: Variant = d.get("pos")
	if d.get("heal_return", false) and pos is Array and pos.size() == 3:
		await Transitions.go_to_at(String(d.scene), Vector3(pos[0], pos[1], pos[2]), int(d.get("row", 0)))
	else:
		await Transitions.go_to(String(d.scene), String(d.get("spawn", "")), true)
		await _place_saved(d)
	enabled = true
	return true


static func _place_saved(d: Dictionary) -> void :
	var p: = Game.get_player()
	var pos = d.get("pos")
	if p == null or not (pos is Array and pos.size() == 3):
		return
	var v: = Vector3(float(pos[0]), float(pos[1]), float(pos[2]))
	p.global_position = v
	Transitions.reset_interp(p)
	p.row = clampi(int(d.get("row", 0)), 0, 3)
	p.sprite.frame = p.row * 3


	Transitions.snap_arrival_hooks()
	var cam: = Game.get_camera_rig()
	if cam:
		cam.snap()
	for _i in 3:
		await Game.get_tree().physics_frame
	if p.global_position.y < v.y - 2.0:
		push_warning("[save] saved position %s has no floor; using spawn %s" % [v, d.get("spawn")])
		Transitions.pending_spawn = String(d.get("spawn", ""))
		Transitions.place_player(p)



static func location_name() -> String:
	var tree: = Game.get_tree()
	var streamer: = tree.get_first_node_in_group("zone_streamer")
	if streamer and streamer.zones.has(streamer.active):
		return String(streamer.zones[streamer.active].name)
	var scene: = tree.current_scene
	if scene == null:
		return ""
	return scene.scene_file_path.get_file().get_basename().trim_suffix("_interiors").capitalize()



static func nearest_spawn(pos: Vector3) -> String:
	var tree: = Game.get_tree()
	var allowed: = {}
	var streamer: = tree.get_first_node_in_group("zone_streamer")
	if streamer and streamer.zones.has(streamer.active):
		for s in streamer.zones[streamer.active].spawns:
			allowed[String(s)] = true
	var best: = ""
	var best_d: = INF
	for sp in tree.get_nodes_in_group("spawn_point"):
		if not allowed.is_empty() and not allowed.has(String(sp.name)):
			continue
		var dist: float = pos.distance_squared_to(sp.global_position)
		if dist < best_d:
			best_d = dist
			best = String(sp.name)
	return best
