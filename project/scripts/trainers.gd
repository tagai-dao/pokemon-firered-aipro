extends RefCounted

const NpcVisuals := preload("res://scripts/npc.gd")
const ClassModels := preload("res://scripts/trainer_class_models.gd")






static var _defs: = {}
static var _loaded: = false
static var _portraits: = {}
static var _named: = {}


static func _ensure() -> void :
	if _loaded:
		return
	_loaded = true
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/trainers.json"))
	if d is Dictionary:
		_defs = d
		_defs.erase("_doc")


static func get_def(id: String) -> Dictionary:
	_ensure()
	var d: Dictionary = _defs.get(id, {})
	return _with_variant(d) if d.has("variants") else d





static func _with_variant(d: Dictionary) -> Dictionary:
	var g = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Game")
	var flags: Dictionary = g.flags if g != null else {}
	for v in d.get("variants", []):
		var ok: = true
		for f in v.get("if", []):
			ok = ok and bool(flags.get(String(f), false))
		for f in v.get("not", []):
			ok = ok and not bool(flags.get(String(f), false))
		if ok:
			var merged: = d.duplicate()
			merged.erase("variants")
			for k in v:
				if k != "if" and k != "not":
					merged[k] = v[k]
			return merged
	return d



static func display_name(id: String) -> String:
	var d: = get_def(id)
	if d.is_empty():
		return id
	var cls: = String(d.get("class", "")).replace("_", " ").to_upper()
	var nm: = String(d.get("name", "")).to_upper()
	return (cls + " " + nm).strip_edges()




static func _versus_model(id: String, def: Dictionary) -> String:
	if id.begins_with("rival_"):
		return "field_blue"
	if id == "koga_tower":
		return "field_koga"
	if id in NpcVisuals.GYM_LEADERS:
		return "field_" + id
	var sheet := String(def.get("sprite", "")).get_file().get_basename()
	var model := ClassModels.for_trainer(def, sheet)
	if model.is_empty():
		model = ClassModels.for_sheet(sheet)
	return String(NpcVisuals.FIELD_MODELS.get(sheet, "")) if model.is_empty() else model


static func versus_opts(id: String) -> Dictionary:
	var pl: = _player()
	if _portraits.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/trainer_portraits.json"))
		_portraits = d.get("classes", {}) if d is Dictionary else {"": {}}
		_named = d.get("named", {}) if d is Dictionary else {}
	var def: = get_def(id)
	var named: Dictionary = _named.get(id, {})
	var foe_model := _versus_model(id, def)
	if not named.is_empty():
		return {"trainer_id": id, "hero": "res://assets/ui/portraits/%s_battle.png" % pl.gender,
			"hero_name": pl.name, "hero_theme": pl.gender, "foe_model": foe_model, 
			"foe": String(named.path) if named.has("path") else "res://assets/ui/portraits/trainers/%s.png" % String(named.file), 
			"foe_class": String(named.label), 
			"foe_name": String(pl.rival if named.get("rival", false) else def.get("name", "")).to_upper(), 
			"foe_tint": String(named.tint)}
	var cls: = String(def.get("class", ""))

	var sprite: = String(def.get("sprite", "")).get_file().get_basename()
	var entry: Dictionary = _portraits.get(cls + ":" + sprite, _portraits.get(cls, {}))
	if entry.is_empty() and not foe_model.begins_with("lets_go_") \
			and not preload("res://scripts/aipro_model_visual.gd").LETS_GO_CAST.has(foe_model):
		return {}
	var files: Array = entry.get("files", [])
	var foe := "" if files.is_empty() else "res://assets/ui/portraits/trainers/%s.png" % String(files[absi(id.hash()) % files.size()])
	return {"trainer_id": id, "light": true,
		"hero": "res://assets/ui/portraits/%s_battle.png" % pl.gender, 
		"hero_name": pl.name, "hero_theme": pl.gender, "foe_model": foe_model, 
		"foe": foe, 
		"foe_class": String(entry.get("label", cls.replace("_", " "))).to_upper(), "foe_name": String(def.get("name", "")).to_upper(), 
		"foe_tint": String(entry.get("tint", "#5a7a9a"))}




static func _player() -> Dictionary:
	var g = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Game")
	return {"gender": g.state.player_gender, "name": g.state.player_name, "rival": g.state.rival_name} if g != null\
	else {"gender": "red", "name": "RED", "rival": "BLUE"}
