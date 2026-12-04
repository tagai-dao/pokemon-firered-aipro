extends Node3D








const FLOORS: = [["5f", "5F"], ["4f", "4F"], ["3f", "3F"], ["2f", "2F"], ["1f", "1F"]]
const ORDER: = ["1f", "2f", "3f", "4f", "5f"]
const SECS_PER_FLOOR: = 0.9

var npc_name: = "Floor panel"
static var _riding: = false
var _display: Label3D


func _ready() -> void :
	add_to_group("npc")

	var room: = get_parent()
	_display = room.get_node_or_null("LiftDisplay") as Label3D
	if _display == null:
		_display = Label3D.new()
		_display.name = "LiftDisplay"
		_display.font_size = 64
		_display.pixel_size = 0.004
		_display.modulate = Color(1.0, 0.55, 0.2)
		_display.outline_size = 0
		_display.position = Vector3(0, 1.95, -1.42)
		room.add_child.call_deferred(_display)
	_show.call_deferred(preload("res://scripts/world/dept_lift.gd").origin)


func _show(f: String) -> void :
	if is_instance_valid(_display):
		_display.text = f.to_upper()


func prompt_verb() -> String:
	return "Use"


func prompt_anchor() -> Vector3:
	return global_position + Vector3(0, 1.6, 0)



func interact(_player: Node3D) -> void :
	if _riding:
		return
	var hud: = Game.get_hud()
	if hud == null:
		return
	var items: Array = []
	for f in FLOORS:
		items.append({"id": f[0], "label": f[1]})
	items.append({"id": "cancel", "label": "CANCEL"})
	var id: String = await hud.ask_choice("", "Which floor do you want?", items)
	if id == "" or id == "cancel":
		return
	var lift: = preload("res://scripts/world/dept_lift.gd")
	await _ride(String(lift.origin), id)
	lift.origin = id


func _ride(from: String, to: String) -> void :
	var a: = ORDER.find(from)
	var b: = ORDER.find(to)
	if a < 0 or b < 0 or a == b:
		_show(to)
		Audio.play("sfx/ui/confirm")
		return
	_riding = true
	var player: = Game.get_player()
	if player and "controls_enabled" in player:
		player.controls_enabled = false
	var rig = Game.get_camera_rig()
	Audio.play("sfx/world/door")
	await get_tree().create_timer(0.35).timeout
	var step: = 1 if b > a else -1
	var i: = a
	while i != b:
		if rig and rig.has_method("shake"):
			rig.shake(0.05, SECS_PER_FLOOR)
		await get_tree().create_timer(SECS_PER_FLOOR).timeout
		i += step
		_show(ORDER[i])
		Audio.play("sfx/ui/cursor", -4.0, 1.0 + 0.06 * i)
	await get_tree().create_timer(0.25).timeout
	Audio.play("sfx/ui/confirm", 0.0, 1.35)
	if rig and rig.has_method("shake"):
		rig.shake(0.03, 0.2)
	await get_tree().create_timer(0.4).timeout
	if player and is_instance_valid(player) and "controls_enabled" in player:
		player.controls_enabled = true
	_riding = false
