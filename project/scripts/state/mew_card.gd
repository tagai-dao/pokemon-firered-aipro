extends Node

const MonScript := preload("res://scripts/stats/mon.gd")
var busy := false
var next_check := 0
var baseline := ""
var notified_epoch := 0

func supported() -> bool:
	return OS.has_feature("web") and (JavaScriptBridge.get_interface("window").location.hostname == "pokemon.tagai.fun" or JavaScriptBridge.get_interface("window").aiproNative == true)

func safe() -> bool:
	return SaveGame.can_autosave() and not Game.daily_build and BattleTower.story_state == null

func _ready() -> void:
	set_process(supported())
	Game.battle_ended.connect(func(_result): next_check = 0)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		next_check = 0

func _process(_delta: float) -> void:
	if not busy and Time.get_ticks_msec() >= next_check and safe() and not Game.menu_open:
		refresh(false)

func label(en: String, zh: String) -> String:
	return zh if TranslationServer.get_locale().begins_with("zh") else en

func sync_on_save() -> void:
	if supported() and not busy and _find_mon() != null and safe():
		await refresh(false)

func _find_mon():
	for m in Game.party + Game.state.box:
		if m.card_epoch > 0:
			return m
	return null

func _detach(keep: bool) -> void:
	var m = _find_mon()
	if m == null:
		return
	var i := Game.party.find(m)
	if keep:
		Game.state.pending_card = {"mon":m.to_dict(), "box":i < 0}
	if i >= 0:
		Game.recall(i)
		Game.state.remove_from_party(i)
		for k in Game.state.companions:
			Game.state.companions[k].follow_slot = k
	else:
		Game.state.box.erase(m)
	Game.party_changed.emit()

func refresh(claim: bool) -> String:
	if busy:
		return label("Checking the card. Try again shortly.", "正在核验卡牌，请稍后再试。")
	busy = true
	var result := await _sync(claim)
	busy = false
	next_check = Time.get_ticks_msec() + 15000
	return result

func _sync(claim: bool) -> String:
	var generation := Game.state.card_load
	var st = Game.state
	var idx := SaveGame.slot
	var m = _find_mon()
	var request := {"op":"status"}
	var sent := ""
	if m != null:
		var snapshot: Dictionary = m.to_dict()
		sent = JSON.stringify(snapshot)
		if sent != baseline:
			request = {"op":"save", "epoch":m.card_epoch, "revision":m.card_revision, "mon":snapshot}
	var response: Dictionary = await Net.api.call(HTTPClient.METHOD_POST, "/api/mew", request)
	if st != Game.state or generation != st.card_load or idx != SaveGame.slot or not safe():
		return ""
	var data: Dictionary = response.get("body", {})
	if data.get("status") == "eligible" and claim and response.code == 200:
		if Game.party.size() >= st.PARTY_CAPACITY and st.box.size() >= st.BOX_CAPACITY:
			return label("Party and boxes are full.", "队伍和盒子都满了。")
		response = await Net.api.call(HTTPClient.METHOD_POST, "/api/mew", {"op":"claim","epoch":data.epoch})
		if st != Game.state or generation != st.card_load or idx != SaveGame.slot or not safe():
			return ""
		data = response.get("body", {})
	if response.code != 200 or not data.has("status"):
		_detach(true)
		if response.code == 401:
			return label("Sign in again with your TagAI wallet.", "请重新登录带钱包的 TagAI 账户。")
		return label("Card verification is unavailable. Progress is kept.", "卡牌暂时无法核验，培养进度已保留。")
	if data.status != "claimed":
		var changed: bool = m != null or not st.pending_card.is_empty()
		_detach(false)
		st.pending_card = {}
		if data.status == "eligible" and int(data.epoch) != notified_epoch:
			notified_epoch = int(data.epoch)
			Dialogue.msg(label("Open the menu to claim Mew.", "可在暂停菜单中申领梦幻。"))
		if changed:
			Dialogue.msg(label("Card ownership changed. The previous Mew left.", "卡牌持有状态已变更，上一次申领的梦幻已离开。"))
			SaveGame.save_now()
		return label("Card available to claim.", "可申领梦幻。") if data.status == "eligible" else label("Your wallet does not hold this Mew V.", "当前钱包未持有这张梦幻 V。")
	var epoch := int(data.epoch)
	var revision := int(data.revision)
	if m != null and m.card_epoch == epoch:
		if revision == m.card_revision or (request.op == "save" and revision == m.card_revision + 1 and data.get("accepted",false)):
			if data.get("accepted",false):
				m.card_revision = revision
				request.mon.card_revision = revision
				baseline = JSON.stringify(request.mon)
			return label("Mew is already with you.", "梦幻已在队伍或盒子中。")
	_detach(false)
	var pending: Dictionary = st.pending_card.get("mon", {})
	var use_pending := int(pending.get("card_epoch",0)) == epoch and int(pending.get("card_revision",0)) == revision
	var saved = pending if use_pending else data.get("mon")
	if not saved is Dictionary:
		return label("Card data is unavailable.", "暂时无法读取卡牌数据。")
	m = MonScript.from_dict(saved)
	m.card_epoch = epoch
	m.card_revision = revision
	var prefer_box: bool = use_pending and st.pending_card.get("box", false)
	if Game.party.size() < st.PARTY_CAPACITY and not (prefer_box and st.box.size() < st.BOX_CAPACITY):
		Game.party.append(m)
	elif st.box.size() < st.BOX_CAPACITY:
		st.box.append(m)
	else:
		return label("Free a party or box slot for Mew.", "请为梦幻腾出一个队伍或盒子位置。")
	st.pending_card = {}
	baseline = "" if use_pending or data.mon == null else JSON.stringify(m.to_dict())
	st.mark_caught("Mew")
	Game.party_changed.emit()
	SaveGame.save_now()
	return label("Mew is in your party or PC.", "梦幻已加入队伍或存入盒子。")
