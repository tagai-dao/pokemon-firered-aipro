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
		played = slot

const Cloud := preload("res://scripts/state/cloud_saves.gd")
var rev := 0
var remote := {}
var race := false
var disconnected := false
var lose_response := false
var last_id := ""

func api(method, url, body):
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
	saves.path = phone
	saves.set_slot(0)
	front._open_cloud_picker(true)
	ok = ok and front._picker.list.items[2].label.contains("Pallet")
	if OS.get_cmdline_user_args().has("capture"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_temp_dir().path_join("aipro-sync-picker.png"))
	choose(front._picker,"2")
	dialog.choices = ["yes"]
	choose(front.get_child(-1),"restore")
	ok = ok and saves.peek_slot(2).get("location") == "Pallet" and saves.peek_slot(0).is_empty() and front.played == 2

	saves.path = pc
	snapshot.location = "Indigo"
	saves.write(snapshot)
	Cloud.enqueue(2,saves.peek_slot(2))
	disconnected = true
	var offline := await Cloud.flush(2)
	disconnected = false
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
	# From an independent device, continue the newest backup into the first empty slot.
	disconnected = false
	saves.path = directory.path_join("fresh.json")
	front._open_cloud_picker(true)
	ok = choose(front._picker, "latest") and ok
	ok = ok and front.played == 0 and saves.peek_slot(0).get("location") == remote.location
	# Fill the device and make the middle slot the oldest, independent of slot order.
	for i in 3:
		var existing: Dictionary = remote.duplicate(true)
		existing.location = "local-" + str(i)
		existing.saved_at_ms = [300, 100, 200][i]
		saves.set_slot(i)
		ok = saves.write(existing, true) and ok
	front._open_cloud_picker(true)
	ok = choose(front._picker, "latest") and ok
	ok = ok and front.played == 1 and saves.peek_slot(1).get("location") == remote.location
	ok = ok and saves.peek_slot(0).get("location") == "local-0" and saves.peek_slot(2).get("location") == "local-2"
	print("Cloud third-slot discovery, resume, queue retry, conflicts and local recovery: ",ok)
	front._menu.free()
	front._title.free()
	front._hints.free()
	dialog._face.free()
	dialog.free()
	front.queue_free()
	await get_tree().create_timer(0.6).timeout
	get_tree().quit(0 if ok else 1)
