extends Control
## The field keys never take over an open menu, battle, cutscene, picnic or ride.
var dial: Control
var slot := 0
var _touch_on := false
var _saddle:=false
const TOUR:=preload("res://scripts/coast/itinerary.gd")
var _reopen := false
var _party_page:Control
var _chapter:=0
var _field: Node

func _ready() -> void:
	name = "WristLauncher"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_field = get_parent()
	add_to_group("wrist_launcher")


func _available(travel:=false) -> bool:
	if get_tree().has_group("field_camera") or get_tree().has_group("coast_race") or get_tree().has_group("coast_garden") or Game.daily_build or Game.is_busy() or _field._ow_hud_hidden or _field._dlg_hidden or not _field.pause_menu.can_open():
		return false
	var p := Game.get_player()
	return p != null and p.controls_enabled and p.pilot == null and (travel or (p.riding_slot() < 0 and not Game.biking)) and not get_tree().has_group("picnic")


func _kit() -> Node:
	var p := Game.get_player()
	return p.get_node_or_null("FieldKit") if p else null


func _process(_delta: float) -> void:
	if _reopen and not _field.pause_menu.is_open:
		_reopen = false
		if is_instance_valid(_party_page):
			slot=_party_page.sel
		_party_page=null
		if _available():
			open()
	var touch:=Controls.is_touch() and not Debug.recording
	var saddle:=touch and _ride_portrait()
	var show_buttons:=touch and (_available() or saddle)
	if show_buttons!=_touch_on or _saddle!=saddle:
		_saddle=saddle
		_touch_on = show_buttons
		queue_redraw()


func _ride_portrait()->bool:
	var person:=Game.get_player()
	return person!=null and person.riding_slot()>=0 and person.mount and person.mount.uses_model() and is_instance_valid(person._model_visual) and _available(true)


func _input(e: InputEvent) -> void:
	if is_instance_valid(dial):
		return
	var raise := e.is_action_pressed("wrist")
	var greet := e.is_action_pressed("greet")
	var photo:=e.is_action_pressed("photo") or (raise and _ride_portrait())
	if _touch_on and e is InputEventScreenTouch and e.pressed:
		raise = not _saddle and e.position.distance_to(Vector2(55,64)) < 34.
		greet = not _saddle and e.position.distance_to(Vector2(133,64)) < 34.
		photo = _saddle and e.position.distance_to(Vector2(55,64)) < 34.
		if e.position.distance_to(Vector2(133 if _saddle else 211,64)) < 34. and _available(_saddle):
			var book := get_tree().get_first_node_in_group("travel_book")
			if is_instance_valid(book):
				get_viewport().set_input_as_handled()
				book._open()
				return
	if not (raise or greet or photo) or not (_available() or (photo and _ride_portrait())):
		return
	get_viewport().set_input_as_handled()
	if photo:
		Game.get_player().controls_enabled=false
		Game.menu_open=true
		_field.set_overworld_hud_visible(false)
		_open_photo(false)
	elif raise:
		open()
	elif _kit() != null:
		_kit().wave()


func _draw() -> void:
	if not _touch_on:
		return
	var zh := TranslationServer.get_locale().begins_with("zh")
	var show_book:=get_tree().has_group("travel_book")
	if _saddle and show_book:show_book=get_tree().get_first_node_in_group("travel_book").here>=TOUR.FIELD_START
	for i in (1 if _saddle else 2)+int(show_book):
		var at := Vector2(55+i*78,64)
		draw_circle(at,32.,Color("0a323cd4"))
		draw_arc(at,31.,0.,TAU,48,Color("eac780"),1.7,true)
		var label: String = (["腕表","挥手","旅行"] if zh else ["Watch","Wave","Book"])[i]
		if _saddle:label=(["合影","旅行"] if zh else ["Photo","Book"])[i]
		draw_string(UiKit.header_font(),at+Vector2(-32,6),label,HORIZONTAL_ALIGNMENT_CENTER,64,16,Color("fff8e4"))


func open() -> void:
	if is_instance_valid(dial) or not _available():
		return
	var p := Game.get_player()
	var kit := _kit()
	p.controls_enabled = false
	Game.menu_open = true
	_field.set_overworld_hud_visible(false)
	if kit != null:
		kit.raised = true
	dial = preload("res://scripts/coast/tide_dial.gd").new()
	dial.selected = clampi(slot,0,maxi(Game.party.size()-1,0))
	dial.closed.connect(_on_close,CONNECT_ONE_SHOT)
	_field.add_child(dial)
	UiKit.sfx("menu_open")


func _on_close(page: String) -> void:
	if not is_instance_valid(dial):
		return
	slot = dial.selected
	dial.hide()
	dial.remove_from_group("raised_watch")
	dial.queue_free()
	dial = null
	if _kit() != null:
		_kit().raised = false
	if page == "journal" and not Game.flags.has("aipro_preview_trainer"):
		get_tree().call_group("place_name_card","hide")
		var journal:=preload("res://scripts/coast/field_journal.gd").new()
		journal.chapter=_chapter
		journal.slot=slot
		journal.leave.connect(_journal_exit,CONNECT_ONE_SHOT)
		_field.add_child(journal)
		return
	if page == "wardrobe" and not Game.flags.has("aipro_preview_trainer"):
		get_tree().call_group("place_name_card","hide")
		var shop:=preload("res://scripts/coast/wardrobe.gd").new()
		shop.leave.connect(_on_style_exit,CONNECT_ONE_SHOT)
		_field.add_child(shop)
		return
	if page == "garden":
		_open_garden()
		return
	if page == "photo":
		_open_photo(true)
		return
	if page == "race":
		_open_race()
		return
	_restore_input()
	if page == "":
		UiKit.sfx("menu_close")
	elif _field.pause_menu.can_open():
		_reopen = page != "save"
		_field.pause_menu.open_from_watch(page)
		if page=="pokemon":
			_party_page=_field.sub_panel("pokemon")
			if is_instance_valid(_party_page) and _party_page.visible:
				_party_page.focus_slot(slot)


func _journal_exit(chapter:int,chapter_page:String)->void:
	_chapter=chapter
	# The same gates and return paths as the watch itself.
	match chapter_page:
		"photo":_open_photo(true)
		"race":_open_race()
		"garden":
			if slot<Game.party.size() and not Game.party[slot].egg and Game.party[slot].hp>0:_open_garden()
			else:
				_restore_input()
				_reopen=true
		_:
			_restore_input()
			_reopen=true


func _on_style_exit(applied:bool)->void:
	_restore_input()
	_reopen=not applied


func _open_garden()->void:
	get_tree().call_group("place_name_card","hide")
	var court:=preload("res://scripts/coast/play_garden.gd").new()
	court.slot=slot
	court.leave.connect(_on_garden_close,CONNECT_ONE_SHOT)
	_field.add_child(court)


func _on_garden_close(index:int)->void:
	slot=index
	_restore_input()
	_reopen=true


func play_relay(return_to_watch:=true) -> void:
	if not _available(): return
	Game.get_player().controls_enabled = false
	Game.menu_open = true
	_field.set_overworld_hud_visible(false)
	_open_race(return_to_watch)


func _open_photo(return_to_watch:bool)->void:
	if return_to_watch:
		# Let the wrist settle before freezing the pose. Keep the outdoor
		# camera active throughout this short transition.
		add_to_group("raised_watch")
		await get_tree().create_timer(.272).timeout
		if not is_inside_tree():return
		remove_from_group("raised_watch")
	get_tree().call_group("place_name_card","hide")
	var album:=CanvasLayer.new()
	album.name="AlbumOverlay"
	album.layer=108
	var shot:=preload("res://scripts/coast/field_camera.gd").new()
	shot.leave.connect(_on_photo_close.bind(return_to_watch),CONNECT_ONE_SHOT)
	_field.get_parent().add_child(album)
	album.add_child(shot)


func _on_photo_close(return_to_watch:bool)->void:
	_restore_input()
	_reopen=return_to_watch


func _open_race(return_to_watch:=true) -> void:
	# PlaceNameCard normally hides on the next menu frame. A direct launch
	# pauses the map before that frame and would leave the title on the timer.
	get_tree().call_group("place_name_card","hide")
	var relay := preload("res://scripts/coast/regatta_console.gd").new()
	relay.leave.connect(_on_race_close.bind(return_to_watch),CONNECT_ONE_SHOT)
	_field.add_child(relay)


func _on_race_close(return_to_watch: bool) -> void:
	_restore_input()
	_reopen = return_to_watch


func _restore_input() -> void:
	_field.set_overworld_hud_visible(true)
	Game.menu_open = false
	var p := Game.get_player()
	if p and not Game.cutscene and not Battle.in_battle:
		p.controls_enabled = true
