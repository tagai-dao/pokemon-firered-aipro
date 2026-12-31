extends RefCounted

const Mon := preload("res://scripts/stats/mon.gd")
const Cloud := preload("res://scripts/state/cloud_saves.gd")
const Preview := preload("res://scripts/ui/pokemon_model_preview.gd")

static func api(payload: Dictionary) -> Dictionary:
	return await Net.api.call(HTTPClient.METHOD_POST, "/api/collection", payload)

static func trainer_key(state) -> String:
	return "%s:%d" % [state.trainer_id, state.started_at]

static func status(reply: Dictionary) -> String:
	match str(reply.body.get("error", "")):
		"not_owner": return "当前钱包已不再持有这张卡。"
		"original_save":
			var trainer := str(reply.body.get("trainerName", "")).strip_edges()
			var label := "训练师 " + trainer if not trainer.is_empty() else "另一名训练师"
			return "该伙伴已绑定%s（存档 %d），请在原存档中使用。" % [label, int(reply.body.slot) + 1]
		"unsupported": return "这个卡版尚未开放。"
		"claim_required": return "请先在收藏伙伴菜单领取这张卡。"
	return "请登录已绑定钱包的 TagAI 账户。" if reply.code == 401 else "暂时无法核验收藏，请稍后重试。"

static func choose(parent: Control, dialog: PkDialogBox, memories := {}) -> Dictionary:
	var page := 0
	while true:
		var response := await api({"op":"list","page":page})
		if response.code != 200:
			var message := status(response)
			var last := str(Cloud.option("collection_checked_at", "")) if not Cloud.account.is_empty() else ""
			if last != "" and response.code != 401:
				message += "\n上次读取：" + last
			if await dialog.ask_yes_no("Renaiss", message + "\n重试？"):
				continue
			return {}
		if not Cloud.account.is_empty():
			Cloud.set_option("collection_checked_at", Time.get_datetime_string_from_system(false, true))
		var rows := []
		var cards: Array = response.body.get("cards", [])
		for i in cards.size():
			var c: Dictionary = cards[i]
			rows.append({"id":str(i),"label":str(c.get("label", c.name)).left(38) + " · " + str(c.id).right(6)})
		if page > 0: rows.append({"id":"prev","label":"上一页"})
		if response.body.get("more", false): rows.append({"id":"next","label":"下一页"})
		if not memories.is_empty(): rows.append({"id":"memories","label":"培养纪念"})
		rows.append({"id":"back","label":"返回"})
		var pick := await dialog.ask_choice("Renaiss", "选择收藏卡 · 第 %d 页" % (page + 1) if not cards.is_empty() else "钱包中暂无收藏卡。", rows)
		if pick == "memories":
			var lines := []
			for m in memories.values():
				lines.append("%s · Lv.%d · #%s" % [m.species,m.level,str(m.collection.id).right(6)])
			await dialog.say("培养纪念", lines)
		elif pick == "next": page += 1
		elif pick == "prev": page -= 1
		elif pick.is_valid_int():
			var card: Dictionary = cards[int(pick)]
			if not card.has("edition") and not card.has("previewSpecies"):
				await dialog.say("Renaiss", [str(card.name), "该卡暂未开放可领取的伙伴。"])
				continue
			var preview := Preview.new()
			preview.full_body = true
			parent.add_child(preview)
			preview.position = Vector2(340, 12)
			preview.size = Vector2(520, 310)
			var shown_species := str(card.get("species",card.get("previewSpecies","")))
			if not preview.show_model(shown_species, false, str(card.get("edition","prism")), card.id):
				preview.queue_free()
				await dialog.say("Renaiss",["模型暂不可用。" if TranslationServer.get_locale().begins_with("zh") else "Model unavailable."])
				continue
			if card.get("previewOnly",false):
				var notice := "可旋转查看模型。领取与出战尚未开放。" if TranslationServer.get_locale().begins_with("zh") else "Drag to rotate. Claiming and battling are not available yet."
				if card.has("previewSpecies"):
					var zh := TranslationServer.get_locale().begins_with("zh")
					var prefix := ("建议搭档" if zh else "Suggested companion") if card.get("suggested",false) else ("待评审" if zh else "Pending review")
					notice = prefix + " · " + shown_species + "\n" + notice
				await dialog.say("Renaiss",[str(card.name),notice])
				preview.queue_free()
				continue
			var confirm := await dialog.ask_yes_no("Renaiss", "%s · %s\n拖动可旋转模型。领取或查看这只伙伴？" % [card.label,card.serial])
			preview.queue_free()
			if confirm: return card
		else: return {}
	return {}

static func archive(mon) -> void:
	var state = Game.state
	var memories: Dictionary = state.flags.get("collection_memories", {})
	memories["%s/%s" % [mon.collection.id, mon.collection.revision]] = mon.to_dict()
	state.flags["collection_memories"] = memories
	var idx: int = state.party.find(mon)
	if idx >= 0:
		Game.recall(idx)
		state.remove_from_party(idx)
		for k in state.companions:
			state.companions[k].follow_slot = k
	else:
		state.box.erase(mon)
	Game.party_changed.emit()


static func verify(mon) -> bool:
	if mon.collection.is_empty(): return true
	var card: Dictionary = mon.collection
	var state = Game.state
	var generation: int = state.card_load
	var slot := SaveGame.slot
	var reply := await api({"op":"verify","id":card.get("id",""),"slot":SaveGame.slot,"trainer":trainer_key(Game.state)})
	if state != Game.state or state.card_load != generation or SaveGame.slot != slot:
		return false
	var ok: bool = reply.code == 200 and reply.body.get("species") == mon.species and reply.body.get("edition") == card.get("edition") and int(reply.body.get("revision",-1)) == int(card.get("revision",0))
	if not ok:
		if reply.body.get("error") == "not_owner" or (reply.code == 200 and int(reply.body.get("revision",0)) != int(card.get("revision",0))):
			archive(mon)
		Dialogue.msg(status(reply) if reply.code != 200 else "伙伴记录已更新，请重新领取。")
	return ok

static func destination(state, card: Dictionary, dialog: PkDialogBox) -> int:
	if state.party.size() < state.PARTY_CAPACITY or state.box.size() >= state.BOX_CAPACITY:
		return -1
	for mon in state.party + state.box:
		if mon.collection.get("id") == card.id:
			return -1
	var rows := [{"id":"box","label":"将新伙伴送入盒子"}]
	for i in state.party.size():
		if not state.is_out(i):
			rows.append({"id":str(i),"label":"换下 " + str(state.party[i].display_name)})
	rows.append({"id":"back","label":"取消"})
	var selected := await dialog.ask_choice("Renaiss", "队伍已满，被换下的伙伴将进入盒子。", rows)
	return int(selected) if selected.is_valid_int() else -1 if selected == "box" else -2


static func claim(state, slot: int, card: Dictionary, live: bool, replace_slot := -1) -> Dictionary:
	var key := trainer_key(state)
	var response := await api({"op":"claim","id":card.id,"trainer":key,"slot":slot})
	if response.code != 200: return {"ok":false,"text":status(response)}
	if live and (Game.state != state or SaveGame.slot != slot or trainer_key(Game.state) != key):
		return {"ok":false,"text":"存档已切换，请重试。"}
	for existing in state.party + state.box:
		if existing.collection.get("id") == card.id and int(existing.collection.get("revision",0)) == int(response.body.revision):
			return {"ok":true,"text":"伙伴已在队伍或盒子中。"}
	var to_party: bool = state.party.size() < state.PARTY_CAPACITY
	var team: Array = state.party if to_party else state.box
	if not to_party and team.size() >= state.BOX_CAPACITY:
		return {"ok":false,"text":"请先腾出队伍或盒子空间。"}
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%s/%s" % [card.id,response.body.revision]).sha256_text().left(15).hex_to_int()
	var mon = Mon.create(response.body.species, 5, rng)
	state.mark_caught(mon.species)
	mon.owner = "player"
	mon.met_zone = "Renaiss"
	mon.collection = {"id":card.id,"edition":response.body.edition,"revision":response.body.revision}
	mon.ensure_ot_id(state.trainer_id, state.player_name)
	if replace_slot >= 0 and not to_party and replace_slot < state.party.size() and not state.is_out(replace_slot):
		var previous = state.party[replace_slot]
		state.box.append(previous)
		state.party[replace_slot] = mon
		return {"ok":true,"added":mon,"replaced":previous,"text":"伙伴已加入队伍。"}
	team.append(mon)
	return {"ok":true,"added":mon,"text":"伙伴已加入队伍。" if to_party else "伙伴已送入盒子。"}

static func live_claim(card: Dictionary, dialog: PkDialogBox) -> String:
	var state = Game.state
	var replace_slot := await destination(state, card, dialog)
	if replace_slot == -2: return "已取消领取。"
	var seen: bool = state.dex_seen.has(card.species)
	var caught: bool = state.dex_caught.has(card.species)
	var result := await claim(state, SaveGame.slot, card, true, replace_slot)
	if result.has("added"):
		if not SaveGame.save_now():
			if not seen: state.dex_seen.erase(result.added.species)
			if not caught: state.dex_caught.erase(result.added.species)
			if result.has("replaced"):
				state.party[replace_slot] = result.replaced
				state.box.erase(result.replaced)
			else:
				state.party.erase(result.added)
				state.box.erase(result.added)
			return "本机存档写入失败，请重新领取。"
		Game.party_changed.emit()
		if not Cloud.account.is_empty() and Cloud.automatic():
			Cloud.enqueue(SaveGame.slot, SaveGame.peek())
	return result.text
