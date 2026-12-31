extends SceneTree
## Interrupted party changes must not leave a live fight without a fighter.
var game: Node
var battle: Node
var failed:=0

func _initialize()->void:
	ProjectSettings.set_setting("aipro/league_online_enabled",false)
	call_deferred("_run")

func _check(ok:bool,label:String)->void:
	if not ok:failed+=1
	print("SWITCH ", "OK " if ok else "FAIL ", label)

func _remove_trainer(trainer:Node)->void:
	trainer.queue_free()
	await process_frame

func _run()->void:
	game=root.get_node("Game")
	battle=root.get_node("Battle")
	var debug=root.get_node("Debug")
	debug.save_slot=0
	debug.auto_dialog=true
	debug.no_encounters=true
	load("res://scripts/state/save_game.gd").enabled=false
	seed(2401)
	game.state.reset_new_game()
	game.state.add_starter("Pikachu",8)
	var mon=preload("res://scripts/stats/mon.gd")
	game.party.append(mon.create("Charmander",8))
	await root.get_node("Transitions").go_to("res://scenes/world/overworld.tscn","start",true)
	var at:Vector3=game.get_player().global_position+Vector3.RIGHT
	var results:Array=[]
	game.battle_ended.connect(func(outcome:String):results.append(outcome))
	var trainer=Node3D.new()
	current_scene.add_child(trainer)
	trainer.global_position=at+Vector3.RIGHT*3.0
	var opts={"keep_spots":true,"center":at,"challenge":true,"pre_fight":_remove_trainer}
	var result:String=await battle.start_trainer_battle(trainer,"Probe",[mon.create("Snorlax",8)],opts)
	_check(result=="aborted" and not battle.in_battle,"trainer left during intro")
	_check(game.get_player().controls_enabled and battle.trainer_battle.is_empty() and not battle.challenge,"trainer UI and controls restored")
	_check(results.is_empty(),"intro cancellation never records a win or loss")
	var foe=root.get_node("Encounters").spawn_creature({"species":"Snorlax","level":48},current_scene,at)
	await battle.start_battle(foe)
	foe.process_mode=Node.PROCESS_MODE_DISABLED
	_check(is_instance_valid(battle.partner) and battle.partner.mon==game.party[0],"lead deployed")
	battle._switch_fighter(-1)
	battle._switch_fighter(game.party.size())
	_check(is_instance_valid(battle.partner) and not battle._switching, "invalid slots keep the lead")
	battle._switch_fighter(1)
	_check(game._sending.has(1) and battle._switching,"replacement requested")
	battle._switch_fighter(1, true)
	_check(battle.in_battle and not battle._ending and battle._switching and game._sending.has(1) and results.is_empty(),"duplicate forced switch ignored during throw")
	# Simulate a party update invalidating the pending throw.
	game.party[1]=mon.create("Squirtle",8)
	game.party_changed.emit()
	for frame in 200:
		await process_frame
		if not battle.in_battle:break
	print("SWITCH in_battle=",battle.in_battle," partner=",battle.partner," switching=",battle._switching," sending=",game._sending)
	_check(not battle.in_battle and not battle._switching and game._sending.is_empty(),"interrupted switch recovered")
	_check(results==["aborted"] and game.get_player().controls_enabled,"aborted once without a win or loss")
	foe.process_mode=Node.PROCESS_MODE_INHERIT
	if battle.in_battle:await battle.end_battle("fled")
	await create_timer(1.75).timeout
	_check(not battle.in_battle and not game.menu_open,"returned to field")
	# Let the mixer release one-shot playback before the isolated tree exits.
	var audio=root.get_node("Audio")
	audio.clear_jingles()
	audio.stop_music(.05)
	audio.set_ambience("",.05)
	await create_timer(.6).timeout
	if DisplayServer.get_name()=="headless":
		for player in root.find_children("*","AudioStreamPlayer",true,false)+root.find_children("*","AudioStreamPlayer3D",true,false)+root.find_children("*","AudioStreamPlayer2D",true,false):
			player.stop()
		for frame in 40:
			OS.delay_msec(12)
			await process_frame
	print("SWITCH_DONE failures=",failed)
	quit(int(failed>0))
