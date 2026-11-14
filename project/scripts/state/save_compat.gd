extends RefCounted



const SCHEMA_VERSION := 1
const MIN_VERSION: = [0, 4, 0]


static func game_version() -> String:
	return String(ProjectSettings.get_setting("application/config/version", "0.0.0"))


static func _parse(v: String) -> Array:
	var out: Array = []
	for part in v.split("."):
		out.append(int(part))
	while out.size() < 3:
		out.append(0)
	return out




static func compatible(d: Dictionary) -> bool:
	# The AIPRO release number has its own sequence. Use the explicit schema
	# for new saves and retain the original version check for legacy saves.
	if d.has("save_schema"):
		return int(d["save_schema"]) == SCHEMA_VERSION
	var v = d.get("game_version")
	if v == null:
		var st = d.get("state", {})
		return st is Dictionary and st.has("daycare")
	var have: = _parse(String(v))
	for i in 3:
		if have[i] != MIN_VERSION[i]:
			return have[i] > MIN_VERSION[i]
	return true
