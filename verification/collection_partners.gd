extends SceneTree
var allowed := true
var failed := false
func _initialize():
	call_deferred("run")
func request(_method, _path, payload):
	if not allowed:
		return {"code":403,"body":{"error":"not_owner"}}
	return {"code":200,"body":{"id":payload.id,"edition":"tea","species":"Pikachu","revision":1}}
func check(ok,msg):
	if not ok:
		failed=true
		printerr("CHECK FAILED ",msg)
func run():
	var partners=load("res://scripts/collection/partners.gd")
	var cloud=load("res://scripts/state/cloud_saves.gd")
	check(cloud.save_notice(true,false)=="Saved locally. Sign in to sync.","guest save")
	check(cloud.save_notice(true,true)=="Saved locally. Use Sync Save above.","signed local save")
	check(cloud.save_notice(false,true)=="Synced to account.","account save")
	var bound={"code":409,"body":{"error":"original_save","slot":0,"trainerName":"IANYIN"}}
	check("IANYIN（存档 1）" in partners.status(bound),"bound trainer")
	bound.body.erase("trainerName")
	check("另一名训练师（存档 1）" in partners.status(bound),"unknown name")
	var g=root.get_node("Game")
	await g.start_checkpoint("mount")
	var state=g.state
	root.get_node("Net").api=request
	var card={"id":"75469098360480165347779714559009350456256309307481336422664095179559284489643"}
	state.party.clear()
	state.box.clear()
	var result=await partners.claim(state,2,card,false)
	check(result.get("ok") and state.party.size()==1,"claim")
	await partners.claim(state,2,card,false)
	check(state.party.size()==1,"retry")
	var mon=state.party[0]
	var backup=state.to_dict()
	var copy=load("res://scripts/state/game_state.gd").new()
	copy.from_dict(backup)
	await partners.claim(copy,2,card,false)
	check(copy.party.size()==1 and copy.party[0].collection==mon.collection,"restored device")
	check(await root.get_node("Battle")._collection_ready(),"battle eligibility")
	allowed=false
	check(not await root.get_node("Battle")._collection_ready(),"transferred ownership")
	check(state.flags.get("collection_memories",{}).size()==1 and state.party.is_empty(),"preserved training")
	allowed=true
	var restored=load("res://scripts/stats/mon.gd").from_dict(backup.party[0])
	state.party.append(restored)
	g.party_changed.emit()
	var player=g.get_player()
	var target_mon=load("res://scripts/stats/mon.gd").create("Rattata",5)
	var target=root.get_node("Encounters").spawn_mon(target_mon,player.get_parent(),player.global_position+Vector3(2,0,2))
	var battle=root.get_node("Battle")
	await battle.start_battle(target)
	check(battle.in_battle and is_instance_valid(battle.partner),"enter wild battle")
	if is_instance_valid(battle.partner):
		check(battle.partner.mon==restored and battle.partner._model_token==card.id,"active fighter uses collector model")
		battle.partner.play_move_anim({"id":"thunder_shock","kind":"projectile"})
		battle.partner._update_model_visual(0.12,false)
		check(battle.partner._model_action==&"Cast","collector cast animation")
	print("COLLECTION_PARTNER_GAMEPLAY ",not failed)
	quit(1 if failed else 0)
