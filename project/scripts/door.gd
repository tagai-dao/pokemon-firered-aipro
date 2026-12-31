extends Area3D


@export_file("*.tscn") var target_scene: = ""
@export var target_spawn: = ""


@export var requires_flag: = ""


@export var locked_lines: PackedStringArray = PackedStringArray()


@export var requires_item: = ""
@export var item_locked_lines: PackedStringArray = PackedStringArray()

@export var pass_flag: = ""

var _refusing: = false


func _ready() -> void :
	body_entered.connect(_on_body_entered)



func _refuse(lines: PackedStringArray) -> void :
	var h: = Game.get_hud()
	if h == null:
		return
	_refusing = true
	var p: = Dialogue.player()
	if p != null:
		p.controls_enabled = false
	h.open_dialog("", lines)
	await h.dialog_closed
	if p != null and is_instance_valid(p) and not Game.cutscene:
		p.controls_enabled = true
	_refusing = false



const BADGE_CITIES := {
	"boulder_badge":"PEWTER CITY", "cascade_badge":"CERULEAN CITY",
	"thunder_badge":"VERMILION CITY", "rainbow_badge":"CELADON CITY",
	"soul_badge":"FUCHSIA CITY", "marsh_badge":"SAFFRON CITY",
	"volcano_badge":"CINNABAR ISLAND", "earth_badge":"VIRIDIAN CITY"
}


func _gate_lines() -> PackedStringArray:
	if target_spawn != "r23_gate_out":
		return locked_lines
	var missing := PackedStringArray()
	for flag in requires_flag.split(",", false):
		var key := flag.strip_edges()
		if BADGE_CITIES.has(key) and not Game.flags.get(key, false):
			missing.append(LocalLanguage.text(key.replace("_"," ").to_upper()) + " · " + LocalLanguage.text(BADGE_CITIES[key]))
	if missing.is_empty():
		return locked_lines
	var lines := PackedStringArray([LocalLanguage.text("Badges still needed: %d") % missing.size()])
	for i in range(0,missing.size(),2):
		lines.append("\n".join(missing.slice(i,i+2)))
	return lines


func _flags_met() -> bool:
	for f in requires_flag.split(",", false):
		if not Game.flags.get(f.strip_edges(), false):
			return false
	return true


func item_met() -> bool:
	return requires_item == "" or Game.flags.get(pass_flag,false) or Game.item_count(requires_item)>0


## Exteriors can preview the same conditions as this Area3D without consuming a pass.
func can_open() -> bool:
	return target_scene != "" and _flags_met() and item_met()


func _on_body_entered(body: Node) -> void :
	if not body.is_in_group("player") or target_scene == "":
		return
	if not _flags_met():
		if locked_lines.is_empty() or _refusing or Game.is_busy():
			return
		await _refuse(_gate_lines())
		return
	if not item_met():
		if item_locked_lines.is_empty() or _refusing or Game.is_busy():
			return
		await _refuse(item_locked_lines)
		return
	if pass_flag != "":
		Game.flags[pass_flag] = true
	Audio.play("sfx/world/door")
	Transitions.go_to(target_scene, target_spawn, false, 0.15)
