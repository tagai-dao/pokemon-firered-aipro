extends RefCounted
## Override only the field outfit. Story identity, pronouns and
## the save's player_gender keep using their original values.
const FLAG := "coast_field_style"
const KEYS := ["red","green","chase","elaine"]
const MODEL := ["red","lets_go_green","chase","green"]
const FILES := ["lets_go_red","lets_go_green","lets_go_chase","lets_go_elaine"]
const NAMES := ["赤红","小绿","小驱","小步"]
const ENGLISH := ["Red","Green","Chase","Elaine"]
const TONES := ["bc4b37","467368","ca8a26","378298"]


static func original() -> int:
	return 3 if Game.state.is_green() else 0


static func current() -> int:
	var preview := String(Game.flags.get("aipro_preview_trainer",""))
	if preview=="chase":return 2
	if preview=="lets_go_green":return 1
	if not preview.is_empty():return original()
	var i:=KEYS.find(str(Game.flags.get(FLAG,"")))
	return i if i>=0 else original()


static func apply(index:int) -> bool:
	if index<0 or index>=KEYS.size() or Game.flags.has("aipro_preview_trainer"):return false
	var player:=Game.get_player()
	if not is_instance_valid(player) or not player.has_method("change_field_model"):return false
	if current()!=index and not player.change_field_model(MODEL[index]):return false
	if index==original():Game.flags.erase(FLAG)
	else:Game.flags[FLAG]=KEYS[index]
	return true

# Only decorate a private copy of the local versus card. Its story theme,
# gender, names and static fallback art still come from the trainer data.
static func duel_card(spec:Dictionary) -> Dictionary:
	if spec.is_empty():return spec
	var card:=spec.duplicate()
	var look:=current()
	card.hero_model=MODEL[look]
	card.hero_cast=FILES[look]
	var self_face:="res://assets/coast/style/%s.webp"%KEYS[look]
	if ResourceLoader.exists(self_face):card.hero_face=self_face
	var foe:=str(card.get("foe_model",""))
	var file:=foe.trim_prefix("lets_go_") if foe.begins_with("lets_go_") else str(preload("res://scripts/aipro_model_visual.gd").LETS_GO_CAST.get(foe,""))
	if not file.is_empty():
		card.foe_cast="lets_go_"+file
		var face:="res://assets/coast/style/%s.webp"%file
		if ResourceLoader.exists(face):card.foe_face=face
	return card
