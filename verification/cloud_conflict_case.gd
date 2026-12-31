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
	var played := -1
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _open_menu() -> void:
		Cloud.viewing = false
	func continue_game(slot := 0) -> void:
		SaveGame.set_slot(slot)
		played = slot

const Cloud := preload("res://scripts/state/cloud_saves.gd")
var rev := 0
var remote := {}
var race := false
var incomplete := false
var disconnected := false
var lose_response := false
var last_id := ""

func api(method, url, body):
	if incomplete:
		return {"code":200,"body":{}}
	if disconnected:
		return {"code":0,"body":{}}
	if url.contains("action=list"):
		var rows := []
		if rev > 0:
			rows.append({"slot":2,"revision":rev,"trainer":"Red","location":remote.location,"badges":0,"play_time":10})
		return {"code":200,"body":{"slots":rows}}
	if not url.contains("slot=2"):
		return {"code":400,"body":{}}
	if method == HTTPClient.METHOD_GET:
		return {"code":200,"body":{"revision":rev,"snapshot":remote.duplicate(true)}}
	if race:
		rev += 1
		race = false
	if last_id == body.request_id and body.revision + 1 == rev:
		return {"code":200,"body":{"revision":rev}}
	if body.revision != rev:
		return {"code":409,"body":{}}
	rev += 1
	last_id = body.request_id
	remote = body.snapshot.duplicate(true)
	if lose_response:
		lose_response = false
		return {"code":0,"body":{}}
	return {"code":200,"body":{"revision":rev}}

func _ready() -> void:
	call_deferred("_run")

func choose(panel: Control, id: String) -> bool:
	for i in panel.list.items.size():
		if panel.list.items[i].id == id:
			panel.list.index = i
			panel.list.confirm()
			return true
	return false

func _run() -> void:
	var saves = load("res://scripts/state/save_game.gd")
	var game = get_tree().root.get_node("Game")
	var front := Front.new()
	add_child(front)
	var dialog := Dialog.new()
	front._title = load("res://scripts/front/title_screen.gd").new()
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
	saves.set_slot(2)
	saves.write(snapshot)
	front._cloud_slot(2)
	dialog.choices = ["yes"]
	var ok := choose(front.get_child(-1), "upload")
	remote.game_version = "0.2.7"
	saves.path = phone
	saves.set_slot(0)
	var blank := [{},{},{}]
	var menu = load("res://scripts/front/save_slots_menu.gd").new()
	add_child(menu)
	menu.open(Cloud.menu_slots(blank, {"code":-1}))
	var listing := Cloud.menu_slots(blank, api(HTTPClient.METHOD_GET,"action=list",{}))
	menu.update_cloud_slots(listing)
	var picked := []
	menu.picked.connect(func(action, index): picked.append([action, index]))
	menu._on_slot_chosen("2")
	ok = ok and picked == [["continue",2]] and blank[2].is_empty() and listing[0].is_empty()
	ok = ok and Cloud.menu_slots(blank, {"code":503})[2].cloud_status == "retry"
	menu.queue_free()
	await front._quick_continue()
	ok = ok and saves.peek_slot(2).get("location") == "Pallet" and saves.peek_slot(0).is_empty() and front.played == 2

	saves.path = pc
	snapshot.location = "Indigo"
	saves.write(snapshot)
	Cloud.enqueue(2,saves.peek_slot(2))
	disconnected = true
	var offline := await Cloud.flush(2)
	disconnected = false
	incomplete = true
	var invalid := await Cloud.flush(2)
	ok = ok and invalid == 0 and Cloud.busy.is_empty() and Cloud.read(Cloud.meta_path(2)).has_section("queue")
	incomplete = false
	lose_response = true
	var lost := await Cloud.flush(2)
	var retried := await Cloud.flush(2)
	ok = ok and offline == 0 and lost == 0 and retried == 200 and rev == 2
	saves.path = phone
	snapshot.location = "Pewter"
	saves.write(snapshot)
	Cloud.enqueue(2,saves.peek_slot(2))
	var conflict := await Cloud.flush(2)
	ok = ok and conflict == 409 and remote.location == "Indigo" and saves.peek_slot(2).location == "Pewter"

	front._cloud_slot(2)
	choose(front.get_child(-1),"cancel")
	front._cloud_slot(2)
	dialog.choices = ["yes","back"]
	choose(front.get_child(-1),"copy")
	ok = ok and saves.peek_slot(0).location == "Indigo" and saves.peek_slot(2).location == "Pewter"
	front._cloud_slot(2)
	dialog.choices = ["yes","back"]
	choose(front.get_child(-1),"restore")
	ok = ok and saves.peek_slot(2).location == "Indigo"
	front._cloud_slot(2)
	dialog.choices = ["yes","back"]
	choose(front.get_child(-1),"recover")
	ok = ok and saves.peek_slot(2).location == "Pewter"
	front._cloud_slot(2)
	race = true
	dialog.choices = ["yes"]
	choose(front.get_child(-1),"upload")
	ok = ok and remote.location == "Indigo" and Cloud.error_text(409) in dialog.messages
	disconnected = true
	front._device_backup(2)
	dialog.choices = ["yes"]
	ok = choose(front.get_child(-1),"create") and ok
	snapshot.location = "Lavender"
	saves.write(snapshot)
	Cloud.enqueue(2,saves.peek_slot(2))
	front._device_backup(2)
	dialog.choices = ["yes"]
	ok = choose(front.get_child(-1),"restore") and ok
	ok = ok and saves.peek_slot(2).location == "Pewter" and not Cloud.read(Cloud.meta_path(2)).has_section("queue")
	front._device_backup(2)
	dialog.choices = ["yes"]
	ok = choose(front.get_child(-1),"undo") and ok
	ok = ok and saves.peek_slot(2).location == "Lavender" and remote.location == "Indigo"
	# A fresh device keeps the source slot. Legacy saves with no common history
	# require a choice even when a cloud save has a later timestamp.
	disconnected = false
	saves.path = directory.path_join("fresh.json")
	await front._quick_continue()
	ok = ok and front.played == 2 and saves.peek_slot(2).get("location") == remote.location
	saves.path = directory.path_join("legacy.json")
	saves.set_slot(2)
	snapshot.location = "Legacy"
	saves.write(snapshot)
	front.played = -1
	front._quick_continue()
	ok = choose(front.get_child(-1), "cancel") and ok
	ok = ok and front.played == -1 and saves.peek_slot(2).location == "Legacy" and remote.location == "Indigo"
	saves.write(remote.duplicate(true))
	await front._quick_continue()
	ok = ok and front.played == 2 and Cloud.read(Cloud.meta_path(2)).get_value("cloud","revision") == rev
	saves.set_slot(0)
	snapshot.location = "Second adventure"
	saves.write(snapshot)
	front.played = -1
	front._quick_continue()
	ok = ok and front._picker != null and front.played == -1
	choose(front._picker, "cancel")
	Cloud.set_option("last_slot", 2)
	await front._quick_continue()
	ok = ok and front.played == 2
	disconnected = true
	front.played = -1
	await front._quick_continue()
	ok = ok and front.played == 2 and Cloud.automatic()
	Cloud.set_option("automatic", false)
	ok = ok and not Cloud.automatic()
	print("Cloud third-slot discovery, resume, queue retry, conflicts and local recovery: ",ok)
	front._menu.free()
	front._title.free()
	front._hints.free()
	dialog._face.free()
	dialog.free()
	front.queue_free()
	# The last picker confirmation runs in the autoload audio pool. Drain
	# its playback before exit even when rendering is disabled.
	await get_tree().process_frame
	for player in get_tree().root.get_node("Audio")._sfx:
		if player.bus == "UI":
			player.stop()
			player.stream = null
	await preload("compact.gd").settle(get_tree())
	get_tree().quit(0 if ok else 1)
