extends SceneTree

var failed := false

func _initialize():
	call_deferred("run")

func check(ok, label):
	if not ok:
		failed = true
		printerr("FAILED ", label)
	else:
		print("PASS ", label)

func prompt(message: String):
	if not OS.get_cmdline_user_args().has("interactive"):
		return
	var panel := AcceptDialog.new()
	panel.title = "TagClaw · 模拟玩家"
	panel.dialog_text = message
	panel.ok_button_text = "执行"
	root.add_child(panel)
	panel.popup_centered()
	await panel.visibility_changed
	panel.queue_free()

func run():
	var partners = load("res://scripts/collection/partners.gd")
	var game = root.get_node("Game")
	var net = root.get_node("Net")
	var battle = root.get_node("Battle")
	var save = load("res://scripts/state/save_game.gd")
	var args = OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].begins_with("http://127.0.0.1:"):
		quit(2)
		return
	net._server = args[0]
	save.enabled = false
	await game.start_checkpoint("mount")
	save.enabled = false
	save.set_slot(2)
	var state = game.state
	state.party.clear()
	state.box.clear()
	game.party_changed.emit()
	var fixtures = JSON.parse_string(FileAccess.get_file_as_string("res://../verification/renaiss/batch-01.json"))
	for row in fixtures:
		await net.api.call(HTTPClient.METHOD_POST, "/test/select", {"id":row.id})
		var page = await partners.api({"op":"list","page":0})
		var item = page.body.cards[0]
		check(item.get("edition")=="prism" and not item.get("previewOnly",true) and item.id==row.id, "exact mapping " + row.species)
		var delivered = await partners.claim(state,save.slot,item,true)
		if not delivered.get("ok") or state.party.size()!=1:
			printerr("Prism claim failed ",delivered)
			quit(1)
			return
		var partner = state.party[0]
		game.party_changed.emit()
		check(partner.species==row.species and partner.collection.id==row.id and partner.level==5, "claim " + row.species)
		check(await battle._collection_ready(), "battle eligibility " + row.species)
		state.party.clear()
		game.party_changed.emit()
	if not failed: print("PASS 八枚实卡独立领取与出战核验")
	await net.api.call(HTTPClient.METHOD_POST, "/test/select", {"id":"75469098360480165347779714559009350456256309307481336422664095179559284489643"})
	var listed = await partners.api({"op":"list","page":0})
	if listed.code != 200 or listed.body.get("cards", []).size() != 1:
		printerr("Failed to list card ", listed)
		quit(1)
		return
	var card = listed.body.cards[0]
	check(card.get("edition") == "tea", "Renaiss metadata maps to tea edition")
	await prompt("模拟持有收藏卡，领取伙伴")
	var claim = await partners.claim(state, save.slot, card, true)
	if not claim.get("ok") or state.party.size() != 1:
		printerr("Claim failed ", claim)
		quit(1)
		return
	game.party_changed.emit()
	var mon = state.party[0]
	check(mon.species == "Pikachu" and mon.level == 5 and mon.collection.id == card.id, "level 5 partner with intact token id")
	await partners.claim(state, save.slot, card, true)
	check(state.party.size() == 1 and state.box.is_empty(), "retry leaves one partner")
	var player = game.get_player()
	var target_mon = load("res://scripts/stats/mon.gd").create("Rattata",5)
	var target = root.get_node("Encounters").spawn_mon(target_mon,player.get_parent(),player.global_position+Vector3(2,0,2))
	await prompt("用已领取的伙伴出战")
	await battle.start_battle(target)
	check(battle.in_battle and is_instance_valid(battle.partner), "entered wild battle")
	if is_instance_valid(battle.partner):
		check(battle.partner.mon == mon and battle.partner._model_token == card.id, "active fighter bound to card model")
		battle.partner.play_move_anim({"id":"thunder_shock","kind":"projectile"})
		battle.partner._update_model_visual(0.12,false)
		check(battle.partner._model_action == &"Cast", "collector cast animation")
	await prompt("结束对战并测试断网保护")
	await battle.end_battle("fled")
	check(not battle.in_battle, "left battle")
	var training = mon.to_dict()
	var offline = await net.api.call(HTTPClient.METHOD_POST, "/test/offline", {})
	check(offline.code == 200 and not await battle._collection_ready() and state.party.has(mon), "RPC outage prevents battle but keeps partner")
	await prompt("模拟转出收藏卡并再次尝试出战")
	var transfer = await net.api.call(HTTPClient.METHOD_POST, "/test/transfer", {})
	check(transfer.code == 200, "test chain transfer")
	var next = root.get_node("Encounters").spawn_mon(load("res://scripts/stats/mon.gd").create("Rattata",5),player.get_parent(),player.global_position+Vector3(3,0,2))
	await battle.start_battle(next)
	check(not battle.in_battle and state.party.is_empty() and state.box.is_empty(), "former holder cannot enter next battle")
	var memories = state.flags.get("collection_memories",{})
	check(memories.size() == 1 and memories.values()[0].collection.id == card.id and memories.values()[0].level == training.level, "training memory preserved")
	var restored = load("res://scripts/state/game_state.gd").new()
	restored.from_dict(JSON.parse_string(JSON.stringify(state.to_dict())))
	check(restored.party.is_empty() and restored.box.is_empty() and restored.flags.get("collection_memories",{}).size() == 1, "save reload keeps memory without restoring access")
	var again = await partners.claim(state, save.slot, card, true)
	check(not again.get("ok") and state.party.is_empty(), "former holder cannot reclaim")
	await prompt("验收失败，请检查报告" if failed else "已撤销出战权限并保留培养纪念，结束预览")
	await create_timer(0.5).timeout
	if DisplayServer.get_name() == "headless":
		await preload("audio_shutdown.gd").drain(self)
	print("RENAISS_FLOW ", not failed)
	quit(1 if failed else 0)
