extends Control







const Cloud := preload("res://scripts/state/cloud_saves.gd")
const CloudPanel := preload("res://scripts/front/cloud_panel.gd")
var _picker: CloudPanel
var _summaries := {}
var _list_code := -1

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
var _footer_bar: Control
var _hints: PkHintBar
var _idle: = 0.0
var _oak: Control
var _name_entry: Control
var _gender_pick: Control
var _intro_skipped: = false
var _hosted := false
var _has_game_session := false
var _menu_generation := 0
var _login_failed: JavaScriptObject


func _ready() -> void :
	Game.moments_playing(false)
	add_to_group("front_end")
	theme = UiKit.theme()
	UiKit.setup_input()
	SaveGame.enabled = false
	_hosted = OS.has_feature("web") and (JavaScriptBridge.get_interface("window").location.hostname == "pokemon.tagai.fun" or JavaScriptBridge.get_interface("window").aiproNative == true)
	if _hosted:
		var account := str(JavaScriptBridge.get_interface("window").aiproPlayer if JavaScriptBridge.get_interface("window").aiproPlayer != null else "")
		_has_game_session = RegEx.create_from_string("^[0-9a-f]{64}$").search(account) != null
		if _has_game_session:
			SaveGame.path = "user://pokemon-" + account + ".json"
			Cloud.bind(account)
			SaveGame.set_slot(int(Cloud.option("last_slot", 0)))
			SaveGame.web_recovery = (JavaScriptBridge.get_interface("window").aiproRecoveryEnabled == true)
			if SaveGame.web_recovery:
				Game.bind_web_checkpoint()
				SaveGame.recover_web_checkpoint()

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
	_menu.focus_changed.connect(_slot_hints)
	add_child(_menu)
	if _hosted and not _has_game_session:
		_gate = MainMenu.new()
		_gate.chosen.connect(_on_menu)
		add_child(_gate)
	_footer_bar = Control.new()
	_footer_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_footer_bar.offset_top = -46.0
	_footer_bar.offset_bottom = 0.0
	_footer_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_footer_bar.visible = false
	_footer_bar.draw.connect(_draw_footer_bar)
	add_child(_footer_bar)
	_hints = PkHintBar.new()
	_hints.show_background = false
	_hints.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_hints.offset_left = 48.0
	_hints.offset_top = -37.0
	_hints.offset_bottom = -9.0
	_hints.set_hints([["pk_ok", "Select"], ["pk_alt", "New Game"], [["pk_left", "pk_right"], "Panel"], ["pk_back", "Back"]])
	_hints.visible = false
	_hints.visibility_changed.connect(func():
		if _footer_bar != null:
			_footer_bar.visible = _hints.visible)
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

	if Prewarm.wanted() and not OS.has_feature("web"):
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
			var action := str(JavaScriptBridge.get_interface("window").aiproLaunchAction if JavaScriptBridge.get_interface("window").aiproLaunchAction != null else "")
			JavaScriptBridge.get_interface("window").aiproLaunchAction = ""
			if action == "trainer":
				var target := int(JavaScriptBridge.get_interface("window").aiproTrainerSlot)
				if target >= 0 and target < SaveGame.SLOTS:
					_title.show_press_start(false)
					await _cloud_slot(target, true)
					return
			if action in ["continue", "cloud", "collection"]:
				await _wait_for_web_world()
				if SaveGame.web_recovery:
					SaveGame.recover_web_checkpoint()
			if action == "continue":
				_quick_continue()
			elif action == "collection":
				_collection()
			elif action == "cloud":
				_open_cloud_picker(true)
			elif action == "pvp":
				get_tree().change_scene_to_file.call_deferred("res://scenes/pvp_reward.tscn")
			elif action == "trial":
				_official_trial()
			elif action == "new_game":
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


func _draw_footer_bar() -> void :
	if _footer_bar == null:
		return
	var w := _footer_bar.size.x
	var h := _footer_bar.size.y
	if w <= 0.0 or h <= 0.0:
		return
	_footer_bar.draw_polygon(
		PackedVector2Array([Vector2(0.0, 0.0), Vector2(w, 0.0), Vector2(w, h), Vector2(0.0, h)]),
		PackedColorArray([
			Color(0.06, 0.04, 0.11, 0.80),
			Color(0.06, 0.04, 0.11, 0.80),
			Color(0.03, 0.02, 0.07, 0.94),
			Color(0.03, 0.02, 0.07, 0.94),
		])
	)
	_footer_bar.draw_line(Vector2(0.0, 0.5), Vector2(w, 0.5), Color(0.92, 0.76, 0.48, 0.24), 1.0)



func is_title() -> bool:
	return state == S.TITLE


func is_intro_dialogue() -> bool:
	return state == S.INTRO and _name_entry == null and _gender_pick == null


func _slot_hints(can_start: bool) -> void:
	if _hints == null or _gate != null:
		return
	var actions := [["pk_ok", "Select"], [["pk_left", "pk_right"], "Panel"], ["pk_back", "Back"]]
	if can_start:
		actions.insert(1, ["pk_alt", "New Game"])
	_hints.set_hints(actions)


func _open_menu() -> void :
	Cloud.viewing = false
	state = S.MENU
	_title.show_press_start(false)
	_title.show_menu_brand()
	_hints.set_hints([["pk_ok", "Select"], [["pk_up", "pk_down"], "Move"]])
	_hints.visible = true
	if _gate != null:
		_gate.open({}, true)
	else:
		_hints.set_hints([["pk_ok", "Select"], ["pk_alt", "New Game"], [["pk_left", "pk_right"], "Panel"], ["pk_back", "Back"]])
		_menu_generation += 1
		var generation := _menu_generation
		var slots := SaveGame.peek_all()
		if not _has_game_session:
			_menu.open(slots)
			return
		_menu.open(Cloud.menu_slots(slots, {"code":-1}))
		var reply: Dictionary = await Net.api.call(HTTPClient.METHOD_GET, Cloud.url("action=list"), {})
		if generation == _menu_generation and is_instance_valid(_menu) and _menu.visible:
			_menu.update_cloud_slots(Cloud.menu_slots(SaveGame.peek_all(), reply))


func _open_options() -> void :
	if _gate != null:
		_gate.list.active = false
	state = S.BUSY
	_menu.slots.active = false
	_menu.side.active = false
	_options.open()


func _open_nft_shop() -> void :
	if _gate != null:
		_gate.list.active = false
	state = S.BUSY
	_menu.slots.active = false
	_menu.side.active = false
	var opened: bool = preload("res://scripts/front/nft_purchase.gd").open()
	if not opened:
		await _dialog.say("", [LocalLanguage.text("Could not open the NFT Shop window. Please allow popups and try again.")])
	state = S.MENU
	_menu.slots.active = _menu.pane == 0
	_menu.side.active = _menu.pane == 1
	if _gate != null:
		_gate.list.active = true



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
			if _has_game_session:
				_cloud_slot(slot, true)
			else:
				continue_game(slot)
		"new_game":
			new_game(slot)
		"language":
			LocalLanguage.toggle_language()
			_title._refresh_press()
			_open_menu()
		"pvp":
			get_tree().change_scene_to_file.call_deferred("res://scenes/pvp_reward.tscn")
		"trial":
			_official_trial()
		"local_backup":
			_device_backup(slot)
		"cloud":
			_open_cloud_picker(true)
		"options":
			_open_options()
		"nft_shop":
			_open_nft_shop()
		"gift":
			_open_gift()
		"quit":
			Analytics.quit_game()


func _collection() -> void:
	state = S.BUSY
	_menu.close()
	_hints.hide()
	var partners := preload("res://scripts/collection/partners.gd")
	var card := await partners.choose(self, _dialog)
	if card.is_empty():
		_open_menu()
		return
	var rows := []
	for i in 3:
		var save := SaveGame.peek_slot(i)
		if not save.is_empty():
			rows.append({"id":str(i),"label":"槽 %d · %s" % [i+1, _cloud_summary(save)]})
	if rows.is_empty():
		if await _dialog.ask_yes_no("Renaiss", "在本机创建训练家并领取？已有云存档的玩家可返回后选择继续游戏。"):
			await new_game(0, card)
		else:
			_open_menu()
		return
	var slot := int(rows[0].id)
	if rows.size() > 1:
		rows.append({"id":"back","label":"返回"})
		var pick := await _dialog.ask_choice("Renaiss","领取到哪个训练家存档？",rows)
		if not pick.is_valid_int():
			_open_menu()
			return
		slot = int(pick)
	var save := SaveGame.peek_slot(slot)
	var st = GameState.new()
	st.from_dict(save.state)
	var replace_slot := await partners.destination(st, card, _dialog)
	if replace_slot == -2:
		_open_menu()
		return
	var result := await partners.claim(st, slot, card, false, replace_slot)
	if result.has("added"):
		if SaveGame.peek_slot(slot) != save:
			result = {"ok":false,"text":"存档已更新，请重新领取。"}
		else:
			# Preserve unrelated and legacy save fields.
			for key in ["dex_seen", "dex_caught"]:
				var entries: Array = save.state.get(key, [])
				if result.added.species not in entries: entries.append(result.added.species)
				save.state[key] = entries
			if not save.state.has("box"): save.state["box"] = []
			var field := "party" if st.party.has(result.added) else "box"
			if result.has("replaced"):
				save.state.box.append(save.state.party[replace_slot])
				save.state.party[replace_slot] = result.added.to_dict()
			else:
				save.state[field].append(result.added.to_dict())
			SaveGame.set_slot(slot)
			if not SaveGame.write(save):
				result = {"ok":false,"text":"本机保存失败，请重试。"}
			elif not Cloud.account.is_empty() and Cloud.automatic():
				Cloud.enqueue(slot, SaveGame.peek_slot(slot))
	await _dialog.say("Renaiss", [result.text])
	if result.ok:
		await continue_game(slot)
	else:
		_open_menu()


func _official_trial() -> void:
	state = S.BUSY
	_menu.close()
	_hints.hide()
	var start_action := "start"
	while true:
		var mode: String = await _dialog.ask_choice("", LocalLanguage.text("Official practice duel"), [
			{"id":"practice","label":"Practice / resume"}, {"id":"rewards","label":"AIPRO rewards"},
			{"id":"buy","label":"Buy AIPRO NFT"}, {"id":"back","label":"BACK"}])
		if mode == "buy":
			if not preload("res://scripts/front/nft_purchase.gd").open():
				await _dialog.say("", ["购买窗口未打开。可返回游戏，或允许钱包窗口后重试。"])
			continue
		if mode == "practice":
			break
		if mode != "rewards":
			_open_menu()
			return
		var status: Dictionary = await Net.api.call(HTTPClient.METHOD_POST, "/api/official", {"action":"reward_status"})
		await _dialog.say("", [LocalLanguage.text("Reward pool pending. This trial records practice weights only. No AIPRO can be claimed."),
			LocalLanguage.text("Weekly weights: first finish (25% pool) and first win (75% pool). NFT ownership is required before each new reward duel and at payout.")])
		if status.code == 200:
			var weights: Array = status.body.get("weights", [])
			await _dialog.say("", [LocalLanguage.text("Weekly finish recorded.") if weights.has("finish") else LocalLanguage.text("Weekly finish pending."),
				LocalLanguage.text("Weekly win recorded.") if weights.has("win") else LocalLanguage.text("Weekly win pending.")])
		var choice: String = await _dialog.ask_choice("", "AIPRO NFT", [
			{"id":"verify","label":"Verify NFT and practice"}, {"id":"buy","label":"Buy AIPRO NFT"}, {"id":"back","label":"BACK"}])
		if choice == "buy":
			if not preload("res://scripts/front/nft_purchase.gd").open():
				await _dialog.say("", ["购买窗口未打开。可返回游戏，或允许钱包窗口后重试。"])
		elif choice == "verify":
			start_action = "start_shadow"
			break
	await _dialog.say("", [LocalLanguage.text("Cerulean practice duel: rental Bulbasaur vs Squirtle. Win within 12 turns for a practice stamp."),
		LocalLanguage.text("Strike deals 8 damage. Guard takes 1 damage and builds a charge. At 2 charges, Burst deals 18 damage.")])
	var reply: Dictionary = await Net.api.call(HTTPClient.METHOD_POST, "/api/official", {"action":start_action})
	if start_action == "start_shadow" and reply.code != 200:
		var reason := str(reply.body.get("error", ""))
		var messages := {"nft_required":"AIPRO NFT required in your linked wallet.", "wallet_login_required":"Sign in with your TagAI wallet.", "login_required":"Sign in with your TagAI wallet.", "finish_current_practice":"Finish your current practice duel first.", "shadow_binding_conflict":"This weekly account, wallet or NFT is already bound."}
		await _dialog.say("", [LocalLanguage.text(messages.get(reason,"Unable to verify eligibility. Please retry."))])
		_open_menu()
		return
	while reply.code == 200:
		var run: Dictionary = reply.body
		if run.outcome != "active":
			var ending := LocalLanguage.text("Victory! Practice stamp earned. Score %d.") % int(run.score) if run.outcome == "win" else LocalLanguage.text("The practice duel ended in defeat.")
			await _dialog.say("", [ending])
			break
		var options := [{"id":"strike","label":"STRIKE"},{"id":"guard","label":"GUARD" if TranslationServer.get_locale() != "zh_CN" else "防守"},
			{"id":"burst","label":"BURST","disabled":int(run.energy) < 2},{"id":"pause","label":"PAUSE"}]
		var command: String = await _dialog.ask_choice("", LocalLanguage.text("Turn %d/12. HP %d / Foe %d. Charge %d/2. Incoming damage %d.") %
			[int(run.turn)+1, int(run.hp), int(run.foe), int(run.energy), int(run.incoming)], options)
		if command in ["pause", ""]:
			break
		reply = await Net.api.call(HTTPClient.METHOD_POST, "/api/official", {"action":"move","id":run.id,"turn":run.turn,"move":command})
		if reply.code != 200:
			reply = await Net.api.call(HTTPClient.METHOD_POST, "/api/official", {"action":"status","id":run.id})
	if reply.code != 200:
		await _dialog.say("", [LocalLanguage.text("Connection interrupted. Reopen Official Trial to resume.")])
	_open_menu()


func _summary(trainer: String, place: String, seconds: float, badges: int) -> String:
	return "%s · %s · %s · %s %d" % [trainer.left(14), place.left(28), GameState.format_time(seconds), LocalLanguage.text("Badges"), badges]


func _cloud_summary(snapshot: Dictionary) -> String:
	if snapshot.is_empty():
		return LocalLanguage.text("Empty")
	var st: Dictionary = snapshot.state
	return _summary(str(st.get("player_name", "?")), str(snapshot.get("location", "?")), float(st.get("play_time", 0)), st.get("badges", []).size())


func _dated_summary(snapshot: Dictionary) -> String:
	var summary := _cloud_summary(snapshot)
	var stamp := int(snapshot.get("saved_at", 0))
	if stamp > 0:
		summary += "  " + Time.get_datetime_string_from_unix_time(stamp, true) + " UTC"
	return summary


func _refresh_slots(panel: CloudPanel, for_play: bool) -> void:
	var rows := []
	for slot in SaveGame.SLOTS:
		var local := SaveGame.peek_slot(slot)
		var label := "%d   %s  %s" % [slot + 1, LocalLanguage.text("Local"), _cloud_summary(local)]
		var remote: Dictionary = _summaries.get(slot, {})
		var cloud := LocalLanguage.text("Checking…") if _list_code < 0 else LocalLanguage.text("Unavailable") if _list_code != 200 else LocalLanguage.text("Empty")
		if not remote.is_empty():
			cloud = _summary(str(remote.trainer), str(remote.location), float(remote.play_time), int(remote.badges))
		rows.append({"id":str(slot), "label":label + "\n      " + LocalLanguage.text("Cloud") + "  " + cloud})
	if for_play:
		rows.append({"id":"manage", "label":"Manage saves"})
	else:
		rows.append({"id":"local_backup","label":"Device backup"})
		rows.append({"id":"automatic", "label":"Disable backup on manual save" if Cloud.automatic() else "Enable backup on manual save"})
	rows.append({"id":"cancel", "label":"CLOSE"})
	panel.options(rows, panel.list.index)


func _fetch_slots(panel: CloudPanel, for_play: bool) -> void:
	var result: Dictionary = await Net.api.call(HTTPClient.METHOD_GET, Cloud.url("action=list"), {})
	if not is_instance_valid(panel) or _picker != panel:
		return
	_list_code = result.code
	for row in result.body.get("slots", []):
		_summaries[int(row.slot)] = row
	if _list_code != 200:
		panel.description.text = LocalLanguage.text(Cloud.error_text(_list_code))
	_refresh_slots(panel, for_play)


func _open_cloud_picker(for_play := false) -> void:
	state = S.BUSY
	Cloud.viewing = true
	_title.show_press_start(false)
	_menu.close()
	_hints.hide()
	var panel := CloudPanel.new()
	_picker = panel
	panel.title = "Other saves" if for_play else "Manage saves"
	panel.description.text = LocalLanguage.text("Choose a save to continue." if for_play else "Choose a cloud save slot.")
	add_child(panel)
	_list_code = -1
	_summaries.clear()
	panel.list.index = SaveGame.slot
	_refresh_slots(panel, for_play)
	_fetch_slots(panel, for_play)
	var choice: String = await panel.list.chosen
	_picker = null
	panel.list.active = false
	panel.hide()
	panel.queue_free()
	if choice == "manage":
		_open_cloud_picker(false)
	elif choice == "local_backup":
		var slots := []
		for i in SaveGame.SLOTS:
			slots.append({"id":str(i),"label":LocalLanguage.text("Slot") + " " + str(i + 1) + "  " + _cloud_summary(SaveGame.peek_slot(i))})
		slots.append({"id":"cancel","label":"CANCEL"})
		var selected: String = await _dialog.ask_choice("", "Choose a device backup slot.", slots)
		if selected.is_valid_int():
			await _device_backup(int(selected), false)
		_open_cloud_picker(for_play)
	elif choice == "automatic":
		var enabled := not Cloud.automatic()
		if not Cloud.set_option("automatic", enabled):
			await _dialog.say("", ["Could not save device settings."])
		_open_cloud_picker(for_play)
	elif choice.is_valid_int():
		var slot := int(choice)
		_cloud_slot(slot, for_play)
	else:
		_open_menu()


func _quick_continue() -> void:
	state = S.BUSY
	Cloud.viewing = true
	_title.show_press_start(false)
	var reply: Dictionary = await Net.api.call(HTTPClient.METHOD_GET, Cloud.url("action=list"), {})
	var available := []
	for slot in SaveGame.SLOTS:
		if not SaveGame.peek_slot(slot).is_empty():
			available.append(slot)
	for row in reply.body.get("slots", []):
		var slot := int(row.slot)
		if slot not in available:
			available.append(slot)
	var last := int(Cloud.option("last_slot", -1))
	var target := -1
	if last in available:
		target = last
	elif available.size() == 1:
		target = int(available[0])
	if target < 0:
		_open_cloud_picker(true)
	elif reply.code != 200 and not SaveGame.peek_slot(target).is_empty():
		Cloud.viewing = false
		continue_game(target)
	else:
		await _cloud_slot(target, true)


func _device_backup(slot: int, return_to_menu := true) -> void:
	state = S.BUSY
	Cloud.viewing = true
	_menu.close()
	_hints.hide()
	await _wait_for_web_world()
	while Cloud.busy.has(Cloud.meta_path(slot)):
		await get_tree().process_frame
	var path := SaveGame.slot_path(slot) + ".manual-backup"
	var current := SaveGame.peek_slot(slot)
	var backup := SaveGame.peek_file(path)
	var before := SaveGame.peek_file(SaveGame.slot_path(slot) + ".before-restore")
	var info := LocalLanguage.text("Device backups stay in this browser or app.") + "\n" + LocalLanguage.text("Current save") + "  " + _dated_summary(current) + "\n" + LocalLanguage.text("Device backup") + "  " + _dated_summary(backup)
	var options := []
	if not current.is_empty():
		options.append({"id":"create","label":"Back up this slot on device"})
	if not backup.is_empty():
		options.append({"id":"restore","label":"Restore device backup"})
	if not before.is_empty():
		options.append({"id":"undo","label":"Recover previous local save"})
	options.append({"id":"cancel","label":"CANCEL"})
	var action := await _cloud_choice(slot, info, options)
	if action in ["create","restore","undo"]:
		var prompt := "Replace the device backup with this progress?" if action == "create" else "Replace this local slot? Its current progress will be kept for recovery."
		if await _dialog.ask_choice("", prompt, [{"id":"no","label":"CANCEL"},{"id":"yes","label":"CONFIRM"}]) == "yes":
			var ok := false
			if action == "create":
				ok = DirAccess.copy_absolute(SaveGame.read_path_for(slot), path + ".tmp") == OK and DirAccess.rename_absolute(path + ".tmp", path) == OK
			else:
				ok = Cloud.protected_restore(slot, backup if action == "restore" else before)
				if ok:
					var cfg := Cloud.read(Cloud.meta_path(slot))
					if cfg.has_section("queue"):
						cfg.erase_section("queue")
						ok = Cloud.store(Cloud.meta_path(slot), cfg)
			await _dialog.say("", ["Device backup saved." if ok and action == "create" else "Restored." if ok else "Device backup operation failed. Check the slot before retrying."])
	if return_to_menu:
		_open_menu()


func _cloud_slot(slot: int, for_play := false) -> void:
	state = S.BUSY
	Cloud.viewing = true
	_menu.close()
	_hints.hide()
	await _wait_for_web_world()
	while Cloud.busy.has(Cloud.meta_path(slot)):
		await get_tree().process_frame
	var local := SaveGame.peek_slot(slot)
	var url := Cloud.url("slot=" + str(slot))
	var reply: Dictionary = await Net.api.call(HTTPClient.METHOD_GET, url, {})
	var remote: Dictionary = reply.body.get("snapshot", {})
	var revision := int(reply.body.get("revision", 0))
	var previous := int(reply.body.get("previous_revision", 0))
	var cfg := Cloud.read(Cloud.meta_path(slot))
	var base := int(cfg.get_value("cloud", "revision", -1))
	var changed := Cloud.digest(local) != str(cfg.get_value("cloud", "digest", ""))
	if for_play:
		if not local.is_empty() and (reply.code != 200 or remote.is_empty() or revision == base):
			Cloud.viewing = false
			continue_game(slot)
			return
		if reply.code == 200 and not remote.is_empty():
			var identical := not local.is_empty() and Cloud.digest(local) == Cloud.digest(remote)
			var safe_restore := not SaveGame.has_file_slot(slot) or (not local.is_empty() and not changed)
			if identical or safe_restore:
				if (identical or Cloud.protected_restore(slot, remote)) and Cloud.record(slot, revision, remote):
					Cloud.viewing = false
					continue_game(slot)
				else:
					await _dialog.say("", ["Could not restore this save."])
					_open_menu()
				return
	var info := ""
	if reply.code != 200:
		info = LocalLanguage.text(Cloud.error_text(reply.code))
	elif revision > 0 and local.is_empty():
		info = LocalLanguage.text("A cloud save is available on this device.")
	elif revision > 0 and revision != base:
		info = LocalLanguage.text("Compare both saves before choosing." if base < 0 else "Both devices changed this save." if changed else "A newer cloud save is available.")
	elif cfg.has_section("queue"):
		info = LocalLanguage.text("Local save pending backup.")
	var stamp := int(reply.body.get("backed_up_at", 0))
	if stamp > 0:
		info += "  " + LocalLanguage.text("Last backup") + " " + Time.get_datetime_string_from_unix_time(stamp, true) + " UTC"
	info += "\n%s  %s\n%s  %s" % [LocalLanguage.text("Local"), _dated_summary(local), LocalLanguage.text("Cloud"), _dated_summary(remote) if reply.code == 200 else LocalLanguage.text("Unavailable")]
	var options := []
	if not local.is_empty():
		options.append({"id":"play", "label":"Continue local save"})
	if not remote.is_empty():
		options.append({"id":"restore", "label":"Continue cloud save" if for_play else "RESTORE CLOUD SAVE"})
	if not for_play and not local.is_empty() and reply.code == 200:
		options.append({"id":"upload", "label":"BACK UP LOCAL SAVE"})
	var empty := -1
	for other in SaveGame.SLOTS:
		if other != slot and not SaveGame.has_file_slot(other):
			empty = other
			break
	if empty >= 0 and not local.is_empty() and not remote.is_empty():
		options.append({"id":"copy", "label":LocalLanguage.text("Copy cloud save to empty slot") + " " + str(empty + 1)})
	var backup := SaveGame.slot_path(slot) + ".before-restore"
	if not for_play and not SaveGame.peek_file(backup).is_empty():
		options.append({"id":"recover", "label":"Recover previous local save"})
	if not for_play and previous > 0:
		options.append({"id":"undo", "label":"UNDO LAST CLOUD CHANGE"})
	options.append({"id":"cancel","label":"KEEP BOTH / CLOSE"})
	var action := await _cloud_choice(slot, info, options)
	if action == "play":
		if for_play and reply.code == 200 and not remote.is_empty() and not Cloud.record(slot, revision, remote):
			await _dialog.say("", ["Could not save device settings."])
			_open_menu()
			return
		Cloud.viewing = false
		continue_game(slot)
		return
	if action in ["cancel", ""]:
		_open_menu()
		return
	var prompts := {"upload":"Replace the displayed cloud save with your local progress?", "restore":"Use this cloud save on this device?", "copy":"Write the cloud save into the empty local slot?", "undo":"Restore the previous cloud version?", "recover":"Use the local copy kept before the last restore?"}
	if await _dialog.ask_choice("", prompts[action], [{"id":"no","label":"CANCEL"},{"id":"yes","label":"CONFIRM"}]) != "yes":
		_open_menu()
		return
	var status := ""
	var restored := false
	if action in ["restore", "copy", "recover"]:
		var target := empty if action == "copy" else slot
		var snapshot := SaveGame.peek_file(backup) if action == "recover" else remote
		if (action != "copy" or not SaveGame.has_file_slot(target)) and Cloud.protected_restore(target, snapshot):
			slot = target
			restored = true
			status = "Restored."
			if action == "restore" and not Cloud.record(slot, revision, snapshot):
				status = "Restored locally. Sync history could not be saved."
			elif action != "restore":
				var meta := Cloud.read(Cloud.meta_path(slot))
				if meta.has_section("queue"):
					meta.erase_section("queue")
				if action == "copy" and meta.has_section("cloud"):
					meta.erase_section("cloud")
				Cloud.store(Cloud.meta_path(slot), meta)
		else:
			status = "Could not restore this save."
	else:
		var payload := {"revision":revision}
		if action == "undo":
			payload.merge({"restore_previous":true,"previous_revision":previous})
		else:
			local["save_schema"] = SaveGame.Compat.SCHEMA_VERSION
			local["aipro_slot"] = slot
			payload.merge({"snapshot":local, "request_id":Cloud.request_id()})
		var sent: Dictionary = await Net.api.call(HTTPClient.METHOD_POST, url, payload)
		if sent.code == 200:
			status = "Backup complete." if action == "upload" else "Previous cloud save restored."
			if action == "upload" and not Cloud.record(slot, int(sent.body.revision), local):
				status = "Backed up. Sync history could not be saved."
		else:
			status = Cloud.error_text(sent.code)
	if restored:
		Cloud.set_option("last_slot", slot)
		if for_play or await _dialog.ask_choice("", status, [{"id":"play","label":"Continue this save"},{"id":"back","label":"Return to slots"}]) == "play":
			Cloud.viewing = false
			continue_game(slot)
			return
	else:
		await _dialog.say("", [status])
	_open_menu()


func _cloud_choice(slot: int, info: String, options: Array) -> String:
	var panel := CloudPanel.new()
	panel.title = LocalLanguage.text("Slot") + " " + str(slot + 1)
	panel.description.text = info
	add_child(panel)
	panel.options(options, 0)
	var action: String = await panel.list.chosen
	panel.list.active = false
	panel.hide()
	panel.queue_free()
	return action


func _on_login_failed(_args: Array) -> void:
	await _dialog.say("", [LocalLanguage.text("Could not open TagAI login. Please try again.")])
	_open_menu()
	_login_failed = null


func new_game(slot: = 0, collection_card := {}) -> void :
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
		JavaScriptBridge.get_interface("window").aiproClearCheckpoint()
	Game.state.reset_new_game()
	Game.start_night_prologue()
	_menu.visible = false
	_hints.visible = false
	Audio.set_area_music("music/oak", 0.5)
	WebRegion.request_destination("zone-pallet_town")
	await _run_intro()
	await _wait_for_web_world()
	SaveGame.enabled = true
	if not collection_card.is_empty():
		var result := await preload("res://scripts/collection/partners.gd").claim(Game.state, slot, collection_card, true)
		await _dialog.say("Renaiss", [result.text])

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
	if _has_game_session:
		Cloud.set_option("last_slot", slot)
	SaveGame.restore()


static func _staged_web() -> bool:
	return OS.has_feature("web") and (JavaScriptBridge.get_interface("window").aiproStagedWorld == true)


func _wait_for_web_world() -> void:
	if not _staged_web() or OS.get_meta(&"aipro_world_loaded", false):
		return
	state = S.BUSY
	add_to_group("web_world_loading")
	var window := JavaScriptBridge.get_interface("window")
	window.aiproRequireWorld()
	while is_inside_tree() and not OS.get_meta(&"aipro_world_loaded", false):
		if window.aiproWorldReady == true:
			if ProjectSettings.load_resource_pack("/index-world.pck", false):
				OS.set_meta(&"aipro_world_loaded", true)
				window.aiproWorldMounted()
				break
			# Retry downloads replace the failed pack in place, preserving the selected save.
			window.aiproWorldMountFailed()
		await get_tree().process_frame
	remove_from_group("web_world_loading")
