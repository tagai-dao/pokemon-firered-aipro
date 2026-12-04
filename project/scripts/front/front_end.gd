extends Control







const Splash: = preload("res://scripts/front/splash.gd")
const TitleScreen: = preload("res://scripts/front/title_screen.gd")
const MainMenu: = preload("res://scripts/front/main_menu.gd")
const SaveSlotsMenu: = preload("res://scripts/front/save_slots_menu.gd")
const OakWelcome: = preload("res://scripts/front/oak_welcome.gd")
const NameEntry: = preload("res://scripts/ui/kit/pk_name_entry.gd")
const GiftFlow: = preload("res://scripts/gift/gift_flow.gd")
const GenderPick: = preload("res://scripts/ui/kit/pk_gender_pick.gd")

const PkLoadingScript: = preload("res://scripts/ui/kit/pk_loading.gd")
const AiproPreview := preload("res://scripts/aipro_preview.gd")



const NEW_GAME_SCENE: = "res://scenes/world/overworld.tscn"
const NEW_GAME_SPAWN: = "start"
const IDLE_TO_SPLASH: = 60.0

enum S{SPLASH, TITLE, MENU, BUSY, INTRO}

static var boot_to_menu: = false

var state: = S.SPLASH
var _splash: ColorRect
var _title: Control
var _gate: Control
var _menu: Control
var _options: OptionsScreen
var _loading: Control
var _prewarm: Node
var _dialog: PkDialogBox
var _hints: PkHintBar
var _idle: = 0.0
var _oak: Control
var _name_entry: Control
var _gender_pick: Control
var _intro_skipped: = false
var _hosted := false
var _has_game_session := false
var _login_failed: JavaScriptObject


func _ready() -> void :
	add_to_group("front_end")
	theme = UiKit.theme()
	UiKit.setup_input()
	SaveGame.enabled = false
	_hosted = OS.has_feature("web") and str(JavaScriptBridge.eval("location.hostname")) == "pokemon.tagai.fun"
	if _hosted:
		var account := str(JavaScriptBridge.eval("window.aiproPlayer || ''"))
		_has_game_session = RegEx.create_from_string("^[0-9a-f]{64}$").search(account) != null
		if _has_game_session:
			SaveGame.path = "user://pokemon-" + account + ".json"
			SaveGame.web_recovery = bool(JavaScriptBridge.eval("!!window.aiproRecoveryEnabled"))
			if SaveGame.web_recovery:
				Game.bind_web_checkpoint()
				SaveGame.recover_web_checkpoint()
				if bool(JavaScriptBridge.eval("!!window.aiproAutoResume && window.aiproLaunchAction !== 'cloud'")) and SaveGame.exists():
					JavaScriptBridge.eval("delete window.aiproLaunchAction")
					state = S.BUSY
					await _wait_for_web_world()
					if await SaveGame.restore():
						return
	var preview := "" if _hosted else AiproPreview.requested()
	if not preview.is_empty():
		await _wait_for_web_world()
		AiproPreview.open(get_tree().root, preview)
		return
	if Debug.checkpoint != "":
		return
	_title = TitleScreen.new()
	add_child(_title)
	_menu = SaveSlotsMenu.new()
	_menu.picked.connect(_on_menu)
	add_child(_menu)
	if _hosted and not _has_game_session:
		_gate = MainMenu.new()
		_gate.chosen.connect(_on_menu)
		add_child(_gate)
	_hints = PkHintBar.new()
	_hints.position = Vector2(80, 552)
	_hints.set_hints([["pk_ok", "Continue"], ["pk_alt", "New Game"], [["pk_left", "pk_right"], "Panel"]])
	_hints.visible = false
	add_child(_hints)
	_dialog = PkDialogBox.new()
	_dialog.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_dialog.offset_left = 120
	_dialog.offset_right = -120
	_dialog.offset_top = -190
	_dialog.offset_bottom = -30
	add_child(_dialog)

	if Analytics.needs_notice():
		_title.visible = false
		await _dialog.say("", ["This game collects anonymized data to improve the experience.\nYou can change this at any time in the OPTIONS screen."])
		Analytics.notice_acknowledged()
		_title.visible = true
	Analytics.app_opened()
	_options = OptionsScreen.new()
	_options.closed.connect( func():
		state = S.MENU
		_menu.slots.active = _menu.pane == 0
		_menu.side.active = _menu.pane == 1
		if _gate != null:
			_gate.list.active = true)
	add_child(_options)

	if Prewarm.wanted() and not _staged_web():
		_loading = PkLoadingScript.new()
		_loading.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_loading.z_index = 100
		add_child(_loading)
		_loading.begin()
		_prewarm = Prewarm.new()
		_prewarm.name = "Prewarm"
		add_child(_prewarm)
		_prewarm.progressed.connect(_loading.stage)
		_prewarm.finished.connect( func():
			_loading.end()
			_prewarm.queue_free())
		_prewarm.start()
	Audio.set_area_music("music/title", 1.0)
	if _hosted:
		state = S.TITLE
		_title.show_instant()
		_title.show_press_start(true)
		if _has_game_session:
			var action := str(JavaScriptBridge.eval("window.aiproLaunchAction || ''"))
			JavaScriptBridge.eval("delete window.aiproLaunchAction")
			if action == "cloud":
				_open_cloud_picker()
			elif action in ["new_game", "continue"]:
				_open_menu()
				_on_menu(action, SaveGame.slot)
		return
	if boot_to_menu:
		boot_to_menu = false
		_title.show_instant()
		_open_menu()
		return
	_splash = Splash.new()
	add_child(_splash)
	state = S.SPLASH
	await _splash.play()
	_splash.queue_free()
	_splash = null
	state = S.TITLE
	_title.play_intro()


func _input(e: InputEvent) -> void :



	if state == S.INTRO and _name_entry == null and _gender_pick == null and e.is_action_pressed("pk_back"):
		_skip_intro()
		get_viewport().set_input_as_handled()


func _unhandled_input(e: InputEvent) -> void :
	if e is InputEventKey and e.pressed:
		_idle = 0.0
	match state:
		S.SPLASH:
			if _splash and (e is InputEventKey or e is InputEventAction) and e.is_pressed():
				_splash.skip()
				get_viewport().set_input_as_handled()
		S.TITLE:
			if e.is_action_pressed("pk_ok"):
				UiKit.sfx("confirm")
				_open_menu()
				get_viewport().set_input_as_handled()


func _process(delta: float) -> void :
	if state == S.TITLE:
		_idle += delta
		if _idle > IDLE_TO_SPLASH:
			get_tree().reload_current_scene()



func is_title() -> bool:
	return state == S.TITLE


func is_intro_dialogue() -> bool:
	return state == S.INTRO and _name_entry == null and _gender_pick == null


func _open_menu() -> void :
	state = S.MENU
	_title.show_press_start(false)
	_title.show_menu_brand()
	_hints.set_hints([["pk_ok", "Select"], [["pk_up", "pk_down"], "Move"]])
	_hints.visible = true
	if _gate != null:
		_gate.open({}, true)
	else:
		_hints.set_hints([["pk_ok", "Continue"], ["pk_alt", "New Game"], [["pk_left", "pk_right"], "Panel"]])
		_menu.open(SaveGame.peek_all())


func _open_options() -> void :
	if _gate != null:
		_gate.list.active = false
	state = S.BUSY
	_menu.slots.active = false
	_menu.side.active = false
	_options.open()



func _open_gift() -> void :
	state = S.BUSY
	_menu.slots.active = false
	_menu.side.active = false
	_hints.visible = false
	var flow: = GiftFlow.new()
	flow.dialog = _dialog
	add_child(flow)
	await flow.run()
	flow.queue_free()
	_hints.visible = true
	_open_menu()


func _on_menu(id: String, slot: int = 0) -> void :
	if _hosted and not _has_game_session and id in ["new_game", "continue"]:
		state = S.BUSY
		_gate.list.active = false
		_login_failed = JavaScriptBridge.create_callback(_on_login_failed)
		JavaScriptBridge.get_interface("window").aiproLogin(id, _login_failed)
		return
	Analytics.track("title_choice", {"choice": id, "slot": slot, 
		"has_save": slot >= 0 and not SaveGame.peek_slot(slot).is_empty()})
	match id:
		"close":
			_menu.close()
			_hints.hide()
			_title.show_press_start(true)
			state = S.TITLE
			_idle = 0.0
		"continue":
			continue_game(slot)
		"new_game":
			new_game(slot)
		"language":
			LocalLanguage.toggle_language()
			_title._refresh_press()
			_open_menu()
		"trial":
			_official_trial()
		"cloud":
			_cloud_slot(slot)
		"options":
			_open_options()
		"gift":
			_open_gift()
		"quit":
			Analytics.quit_game()


func _official_trial() -> void:
	state = S.BUSY
	_menu.close()
	_hints.hide()
	await _dialog.say("", ["Cerulean practice duel: rental Bulbasaur vs Squirtle. Win within 12 turns for a practice stamp.",
		"Strike deals 8 damage. Guard takes 1 damage and builds a charge. At 2 charges, Burst deals 18 damage."])
	var reply: Dictionary = await Net.api.call(HTTPClient.METHOD_POST, "/api/official", {"action":"start"})
	while reply.code == 200:
		var run: Dictionary = reply.body
		if run.outcome != "active":
			var ending := "Victory! Practice stamp earned. Score %d." % int(run.score) if run.outcome == "win" else "The practice duel ended in defeat."
			await _dialog.say("", [ending])
			break
		var options := [{"id":"strike","label":"STRIKE"},{"id":"guard","label":"GUARD"},
			{"id":"burst","label":"BURST","disabled":int(run.energy) < 2},{"id":"pause","label":"PAUSE"}]
		var command: String = await _dialog.ask_choice("", "Turn %d/12. HP %d / Foe %d. Charge %d/2. Incoming damage %d." %
			[int(run.turn)+1, int(run.hp), int(run.foe), int(run.energy), int(run.incoming)], options)
		if command in ["pause", ""]:
			break
		reply = await Net.api.call(HTTPClient.METHOD_POST, "/api/official", {"action":"move","id":run.id,"turn":run.turn,"move":command})
		if reply.code != 200:
			reply = await Net.api.call(HTTPClient.METHOD_POST, "/api/official", {"action":"status","id":run.id})
	if reply.code != 200:
		await _dialog.say("", ["Connection interrupted. Reopen Official Trial to resume."])
	_open_menu()


func _cloud_digest(snapshot: Dictionary) -> String:
	var content := snapshot.duplicate()
	for key in ["saved_at", "saved_at_ms", "game_version", "aipro_slot", "save_schema"]:
		content.erase(key)
	return JSON.stringify(content).sha256_text()


func _cloud_summary(snapshot: Dictionary) -> String:
	if snapshot.is_empty():
		return "Empty"
	var st: Dictionary = snapshot.get("state", {})
	return "%s / %s / %d badges / %s / %s UTC" % [st.get("player_name", "?"), snapshot.get("location", "?"),
		st.get("badges", []).size(), GameState.format_time(float(st.get("play_time", 0))),
		Time.get_datetime_string_from_unix_time(int(snapshot.get("saved_at", 0)), true)]


func _open_cloud_picker() -> void:
	state = S.BUSY
	_title.show_press_start(false)
	_menu.close()
	_hints.hide()
	var options := []
	for slot in SaveGame.SLOTS:
		var snapshot := SaveGame.peek_slot(slot)
		var label := "%d  %s" % [slot + 1, LocalLanguage.text("EMPTY")] if snapshot.is_empty() else SaveSlotsMenu._row_label(slot, snapshot)
		options.append({"id": str(slot), "label": label})
	options.append({"id": "cancel", "label": "CANCEL"})
	var choice: String = await _dialog.ask_choice("", "Choose a cloud save slot.", options)
	if choice.is_valid_int():
		await _cloud_slot(int(choice))
	else:
		_open_menu()


func _cloud_slot(slot: int) -> void:
	state = S.BUSY
	_menu.close()
	_hints.hide()
	var url := "/api/saves?slot=" + str(slot)
	var reply: Dictionary = await Net.api.call(HTTPClient.METHOD_GET, url, {})
	if reply.code != 200:
		await _dialog.say("", ["Cloud save unavailable. Please sign in and try again."])
		_open_menu()
		return
	var local := SaveGame.peek_slot(slot)
	var remote: Dictionary = reply.body.get("snapshot", {})
	var revision := int(reply.body.revision)
	var previous := int(reply.body.get("previous_revision", 0))
	var meta := ConfigFile.new()
	var meta_path := SaveGame.slot_path(slot) + ".sync.cfg"
	meta.load(meta_path)
	var base := int(meta.get_value("cloud", "revision", -1))
	var changed := _cloud_digest(local) != str(meta.get_value("cloud", "digest", ""))
	var info := "Slot %d" % (slot+1)
	if revision > 0 and revision != base:
		if base < 0:
			info += ": No sync history on this device."
		elif changed:
			info += ": Both devices changed this save."
		else:
			info += ": A newer cloud save is available."
	await _dialog.say("", [info, "Local: " + _cloud_summary(local), "Cloud: " + _cloud_summary(remote)])
	var options := [{"id":"cancel","label":"KEEP BOTH / CLOSE"}]
	if not local.is_empty():
		options.append({"id":"upload","label":"BACK UP LOCAL SAVE"})
	if not remote.is_empty():
		options.append({"id":"restore","label":"RESTORE CLOUD SAVE"})
	if previous > 0:
		options.append({"id":"undo","label":"UNDO LAST CLOUD CHANGE"})
	var action: String = await _dialog.ask_choice("", "Choose an action.", options)
	if action == "cancel" or action == "":
		_open_menu()
		return
	var prompts := {"upload":"Replace cloud revision %d with this local save?" % revision,
		"restore":"Replace this local slot with the displayed cloud save?", "undo":"Restore cloud revision %d as a new revision? Your local slot will stay as it is." % previous}
	var yes: String = await _dialog.ask_choice("", prompts[action], [{"id":"no","label":"CANCEL"},{"id":"yes","label":"CONFIRM"}])
	if yes != "yes":
		_open_menu()
		return
	var status := ""
	var synced := -1
	if action == "restore":
		SaveGame.set_slot(slot)
		if SaveGame.compatible(remote) and ResourceLoader.exists(str(remote.get("scene",""))) and SaveGame.write(remote):
			synced = revision
			status = "Restored."
		else:
			status = "Could not restore this save."
	else:
		var payload := {"revision":revision}
		if action == "undo":
			payload.merge({"restore_previous":true,"previous_revision":previous})
		else:
			local["save_schema"] = SaveGame.Compat.SCHEMA_VERSION
			local["aipro_slot"] = slot
			payload["snapshot"] = local
		var sent: Dictionary = await Net.api.call(HTTPClient.METHOD_POST, url, payload)
		if sent.code == 200:
			if action == "upload":
				synced = int(sent.body.revision)
			status = "Backup complete." if action == "upload" else "Previous cloud save restored."
		else:
			status = "Cloud changed. Reopen to compare again." if sent.code == 409 else "Cloud update failed."
	if synced >= 0:
		meta.set_value("cloud", "revision", synced)
		meta.set_value("cloud", "digest", _cloud_digest(SaveGame.peek_slot(slot)))
		if meta.save(meta_path) != OK:
			status += " Could not record sync history on this device."
	await _dialog.say("", [status])
	_open_menu()


func _on_login_failed(_args: Array) -> void:
	await _dialog.say("", [LocalLanguage.text("Could not open TagAI login. Please try again.")])
	_open_menu()
	_login_failed = null


func new_game(slot: = 0) -> void :
	state = S.BUSY
	_menu.slots.active = false
	_menu.side.active = false
	SaveGame.set_slot(slot)
	if SaveGame.has_file_slot(slot):
		_hints.visible = false
		var yes: = await _confirm_erase(slot)
		if not yes:
			state = S.MENU
			_menu.slots.active = true
			_hints.visible = true
			return
	if SaveGame.web_recovery:
		JavaScriptBridge.eval("window.aiproClearCheckpoint()")
	Game.state.reset_new_game()
	Game.start_night_prologue()
	_menu.visible = false
	_hints.visible = false
	Audio.set_area_music("music/oak", 0.5)
	await _run_intro()
	await _wait_for_web_world()
	SaveGame.enabled = true

	Transitions.go_to(NEW_GAME_SCENE, NEW_GAME_SPAWN, true)





func _confirm_erase(slot: = 0) -> bool:
	var what: = "a saved game"
	var d: = SaveGame.peek_slot(slot)
	if not d.is_empty():
		var rows: = SaveGame.summary_rows(d)
		what = "%s's saved game (%s played)" % [rows[0][1], rows[1][1]]
	var id: String = await _dialog.ask_choice("", "WARNING! There is already %s.\nStarting a new game ERASES it for good. Erase it and start over?" % what, 
		[{"id": "no", "label": "NO, KEEP MY GAME"}, {"id": "yes", "label": "YES, ERASE IT"}])
	return id == "yes"




func _run_intro() -> void :
	state = S.INTRO
	_intro_skipped = false
	_oak = OakWelcome.new()
	add_child(_oak)
	await _oak.play_intro()
	if not _intro_skipped:
		await _oak.stage("side")
		Game.state.player_gender = await _ask_gender()
	if not _intro_skipped:
		Game.state.player_name = await _ask_name("YOUR NAME?", Game.state.player_name)
	Analytics.track("trainer_created", {"gender": _character(Game.state.player_gender), 
		"default_name": Game.state.player_name == GameState.DEFAULT_PLAYER_NAME})
	await _oak.play_after_player(Game.state.player_name)
	if not _intro_skipped:
		Game.state.rival_name = await _ask_name("RIVAL'S NAME?", Game.state.rival_name)
	await _oak.play_finale()
	_oak = null
	AnalyticsBeats.beat("intro_done")
	Analytics.track("intro_completed", {"skipped": _intro_skipped, 
		"default_names": Game.state.player_name == GameState.DEFAULT_PLAYER_NAME
			and Game.state.rival_name == GameState.DEFAULT_RIVAL_NAME})



func _ask_gender() -> String:
	var pick: = GenderPick.new()

	pick.position = Vector2(40, 280)
	add_child(pick)
	_gender_pick = pick
	var g: String = await pick.ask(Game.state.player_gender)
	_gender_pick = null
	pick.queue_free()
	Analytics.track("character_chosen", {"character": _character(g)})
	return g



static func _character(gender: String) -> String:
	return "leaf" if gender == "green" else "red"


func _ask_name(title_text: String, default_name: String) -> String:
	var entry: = NameEntry.new()

	entry.position = Vector2(40, 380)
	add_child(entry)
	_name_entry = entry
	var n: String = await entry.ask(title_text, default_name)
	_name_entry = null
	entry.queue_free()
	return n


func _skip_intro() -> void :
	if _intro_skipped:
		return
	_intro_skipped = true
	if _oak:
		_oak.skip()


func continue_game(slot: = 0) -> void :
	state = S.BUSY
	SaveGame.set_slot(slot)
	_menu.slots.active = false
	_menu.side.active = false
	if SaveGame.peek().is_empty():
		_hints.visible = false
		await _dialog.say("", ["This save is from an older version and can't be loaded. Start a new game." if SaveGame.too_old() else LocalLanguage.text("No save found for this account.") if _hosted and not SaveGame.has_file() else "The save file could not be loaded."])
		_hints.visible = true
		_open_menu()
		return
	await _wait_for_web_world()
	SaveGame.restore()


static func _staged_web() -> bool:
	return OS.has_feature("web") and bool(JavaScriptBridge.eval("!!window.aiproStagedWorld"))


func _wait_for_web_world() -> void:
	if not _staged_web() or OS.get_meta(&"aipro_world_loaded", false):
		return
	state = S.BUSY
	JavaScriptBridge.eval("window.aiproRequireWorld()")
	while not bool(JavaScriptBridge.eval("window.aiproWorldReady === true")):
		await get_tree().process_frame
	if ProjectSettings.load_resource_pack("/index-world.pck", false):
		OS.set_meta(&"aipro_world_loaded", true)
		JavaScriptBridge.eval("window.aiproWorldMounted()")
	else:
		JavaScriptBridge.eval("window.aiproWorldMountFailed()")
		# Keep the transition paused while the player retries with the full pack.
		while is_inside_tree():
			await get_tree().process_frame
