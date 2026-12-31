extends "live_world.gd"
## Emulate the actual lifetime edge case verified with voyage.gd "cabins":
## the field buddy is unloaded, while the enemy survives the room change.
var results:=[]
var begins:=0

func _run()->void:
	_boot()
	var battle:=root.get_node("Battle")
	root.get_node("Debug").auto_dialog=true
	root.get_node("Debug").save_slot=0
	game.battle_ended.connect(func(result):results.append(result))
	game.battle_started.connect(func(_lead,_foe):begins+=1)
	game.state.reset_new_game()
	game.state.add_starter("Squirtle",34)
	game.flags["starter_chosen"]=true
	game.flags["rival_battle_done"]=true
	await motion.go_to(WORLD,"start",true,.175)
	var hero=game.get_player()
	var at:Vector3=hero.global_position+Vector3.RIGHT
	var enemy=root.get_node("Encounters").spawn_creature({"species":"Zubat","level":22},current_scene,at)
	battle.start_battle(enemy)
	for i in 720:
		if battle._intro and is_instance_valid(battle.partner):break
		await process_frame
	if not check(battle._intro and is_instance_valid(battle.partner),"lead deployed"):
		await _end()
		return
	game.companions.erase(0)
	battle.partner.queue_free()
	for i in 480:
		if not battle.in_battle:break
		await process_frame
	check(results==["aborted"] and begins==0,"cancel exactly once before fight")
	check(not battle.in_battle and not battle._ending and not battle._intro,"state released")
	check(is_instance_valid(hero) and hero.controls_enabled,"controls returned")
	if not errors:
		var next=root.get_node("Encounters").spawn_creature({"species":"Pidgey","level":3},current_scene,at)
		await battle.start_battle(next)
		check(is_instance_valid(battle.partner) and begins==1,"redeployed")
		if battle.in_battle:await battle.end_battle("fled")
		check(results==["aborted","fled"] and not battle.in_battle,"follow-up encounter")
	print("INTRO_LIFETIME starts=",begins," results=",results," issues=",errors)
	await _end()
