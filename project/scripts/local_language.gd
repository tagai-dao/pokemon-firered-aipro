extends Node

const SAVE_PATH := "user://language.cfg"
const CATALOG_DIR := "res://data/i18n/"
const CACHE_LIMIT := 1024

var _formats: Array[Dictionary] = []
var _formatted := {}
var _dialogue_keys := {}
var _whitespace := RegEx.create_from_string("\\s+")


func _ready() -> void:
	var chinese := Translation.new()
	chinese.locale = "zh_CN"
	for file in ["zh_CN_draft.json", "zh_CN_dialogue.json", "zh_CN_upstream_072.json", "zh_CN.json", "zh_CN_coast.json"]:
		var messages = JSON.parse_string(FileAccess.get_file_as_string(CATALOG_DIR + file))
		if messages is Dictionary:
			for key in messages:
				chinese.add_message(key, messages[key])
				if not String(key).is_empty():
					var ck := _compact(key).to_lower()
					_dialogue_keys[ck] = messages[key]
					var ascii_ck := ck.replace("é", "e")
					if ascii_ck != ck:
						_dialogue_keys[ascii_ck] = messages[key]
	chinese.add_message("Pokémon", "宝可梦")
	chinese.add_message("POKéMON", "宝可梦")
	chinese.add_message("MENU", "菜单")
	chinese.add_message("Wave to partner","向伙伴挥手")
	chinese.add_message("Wristwatch / relay","腕表与接力赛")
	chinese.add_message("Field camera","合影")
	_dialogue_keys["pokémon"] = "宝可梦"
	_dialogue_keys["pokemon"] = "宝可梦"
	_dialogue_keys["menu"] = "菜单"
	TranslationServer.add_translation(chinese)
	var formats = JSON.parse_string(FileAccess.get_file_as_string(CATALOG_DIR + "zh_CN_formats.json"))
	if formats is Array:
		for row in formats:
			var pattern := RegEx.create_from_string(row[2])
			if pattern.is_valid():
				_formats.append({"prefix": row[0], "suffix": row[1], "pattern": pattern, "parts": row[3]})

	var config := ConfigFile.new()
	config.load(SAVE_PATH)
	var locale: String = config.get_value("language", "locale", "en")
	TranslationServer.set_locale("zh_CN" if locale == "zh_CN" else "en")


func text(source: String) -> String:
	if source.is_empty() or TranslationServer.get_locale() != "zh_CN":
		return source
	if source == "WINDWARD CAPE": return "听澜岬"
	var normalized := source.replace("\\n", "\n").replace("\\l", "\n").strip_edges()
	var exact := String(TranslationServer.translate(source))
	if exact != source:
		return exact
	exact = String(TranslationServer.translate(normalized))
	if exact != normalized:
		return exact
	if _formatted.has(source):
		return _formatted[source]
	var result := source
	var compact := _compact(normalized)
	var canonical := compact.to_lower()
	if _dialogue_keys.has(canonical):
		return _dialogue_keys[canonical]
	var ascii_canonical := canonical.replace("é", "e")
	if ascii_canonical != canonical and _dialogue_keys.has(ascii_canonical):
		return _dialogue_keys[ascii_canonical]
	for format in _formats:
		if not compact.begins_with(format.prefix) or not compact.ends_with(format.suffix):
			continue
		var matched: RegExMatch = format.pattern.search(compact)
		if matched == null:
			continue
		var parts: Array = format.parts
		result = parts[0]
		for i in range(1, parts.size()):
			result += String(_dialogue_keys.get(_compact(matched.get_string(i)).to_lower(), TranslationServer.translate(matched.get_string(i)))) + parts[i]
		break
	if _formatted.size() >= CACHE_LIMIT:
		_formatted.clear()
	_formatted[source] = result
	return result


func _compact(source: String) -> String:
	return _whitespace.sub(source.replace("\\n", " ").replace("\\l", " ").replace("\\p", " ").replace("’", "'").replace("‘", "'"), " ", true).strip_edges()


func dialogue(source: String) -> String:
	if TranslationServer.get_locale() != "zh_CN":
		return source
	var whole := text(source)
	if whole != source:
		return whole.replace("\\p", "\n").replace("\\n", "\n").replace("\\l", "\n")
	var pages := source.split("\\p")
	for i in pages.size():
		var page := pages[i].replace("\\n", "\n").replace("\\l", "\n").strip_edges()
		var localized := text(page)
		if localized == page:
			var lines := page.split("\n")
			for j in lines.size():
				lines[j] = text(lines[j])
			localized = "\n".join(lines)
		pages[i] = localized
	return "\n".join(pages)


func toggle_language() -> void:
	var locale := "en" if TranslationServer.get_locale() == "zh_CN" else "zh_CN"
	TranslationServer.set_locale(locale)
	var config := ConfigFile.new()
	config.set_value("language", "locale", locale)
	config.save(SAVE_PATH)
