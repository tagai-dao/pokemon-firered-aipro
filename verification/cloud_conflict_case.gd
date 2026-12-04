extends Node

class Menu:
	extends Control
	func close() -> void:
		pass

class Dialog:
	extends PkDialogBox
	var choices := []
	var messages := []
	func say(_speaker: String, lines: Array, _face := "") -> void:
		messages.append_array(lines)
	func ask_choice(_speaker: String, _question: String, _items: Array) -> String:
		return choices.pop_front()

class Front:
	extends "res://scripts/front/front_end.gd"
	func _open_menu() -> void:
		pass

var rev := 0
var remote := {}
var race := false

func api(method, _url, b):
	if method == HTTPClient.METHOD_GET:
		return {"code":200,"body":{"revision":rev,"snapshot":remote.duplicate(true)}}
	if race:
		rev += 1
		race = false
	if b.revision != rev:
		return {"code":409,"body":{}}
	rev += 1
	remote = b.snapshot.duplicate(true)
	return {"code":200,"body":{"revision":rev}}

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var saves = load("res://scripts/state/save_game.gd")
	var game = get_tree().root.get_node("Game")
	var front = Front.new()
	var dialog = Dialog.new()
	front._menu = Menu.new()
	front._dialog = dialog
	front._hints = PkHintBar.new()
	get_tree().root.get_node("Net").api = api
	var directory := OS.get_temp_dir().path_join("aipro-cloud-" + str(Time.get_ticks_usec()))
	DirAccess.make_dir_recursive_absolute(directory)
	var pc := directory.path_join("pc.json")
	var phone := directory.path_join("phone.json")
	game.state.reset_new_game()
	var snapshot := {"scene":"res://scenes/world/overworld.tscn","state":game.state.to_dict(),"world_layout":1,"location":"Pallet"}
	saves.path = pc
	saves.write(snapshot)
	dialog.choices = ["upload","yes"]
	await front._cloud_slot(0)
	saves.path = phone
	dialog.choices = ["restore","yes"]
	await front._cloud_slot(0)
	saves.path = pc
	snapshot.location = "Indigo"
	saves.write(snapshot)
	dialog.choices = ["upload","yes"]
	await front._cloud_slot(0)
	saves.path = phone
	snapshot.location = "Pewter"
	saves.write(snapshot)
	dialog.messages.clear()
	dialog.choices = ["cancel"]
	await front._cloud_slot(0)
	var ok: bool = rev == 2 and remote.location=="Indigo" and saves.peek_slot(0).location=="Pewter" and "Both devices changed" in str(dialog.messages)
	race = true
	dialog.choices = ["upload","yes"]
	await front._cloud_slot(0)
	ok = ok and remote.location=="Indigo" and "Cloud changed." in str(dialog.messages)
	print("Cloud device baselines, cancel, second race: ",ok)
	front._menu.free()
	front._hints.free()
	dialog.free()
	front.free()
	get_tree().quit(0 if ok else 1)
