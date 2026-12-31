extends SceneTree
## Real Q input in a local wild battle. Freeze only AI steering and move the
## opponent across the outside edge of the projectile's contact cylinder.
var game: Node
var battle: Node
var caster: Node
var foe: Node
var failed:=0

func _initialize()->void:
	ProjectSettings.set_setting("aipro/league_online_enabled",false)
	call_deferred("_run")

func _check(ok:bool,label:String)->void:
	if not ok:failed+=1
	print("VOLT ", "OK " if ok else "FAIL ", label)

func _press(code:Key,down:bool)->void:
	var key:=InputEventKey.new()
	key.pressed=down
	key.physical_keycode=code
	key.keycode=code
	Input.parse_input_event(key)
	Input.flush_buffered_events()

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
	await root.get_node("Transitions").go_to("res://scenes/world/overworld.tscn","start",true)
	var at:Vector3=game.get_player().global_position+Vector3.RIGHT
	foe=root.get_node("Encounters").spawn_creature({"species":"Snorlax","level":48},current_scene,at)
	await battle.start_battle(foe)
	caster=battle.partner
	foe.process_mode=Node.PROCESS_MODE_DISABLED
	caster.combat.moves.assign(["thunder_shock","thunderbolt"])
	print("VOLT started ",caster.mon.species," vs ",foe.mon.species," radius=",foe.body_radius()," speed=",battle.fight_speed())
	for i in 100:await process_frame
	for move in ["thunder_shock","thunderbolt"]:
		for kind in ["dodge","moving","depart","pause","redirect","hit"]:
			await _cast(move,kind)
			if failed:break
		if failed:break
	foe.process_mode=Node.PROCESS_MODE_INHERIT
	await battle.end_battle("fled")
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
	print("VOLT_DONE failures=",failed)
	quit(int(failed>0))

func _cast(move:String,kind:String)->void:
	var c=caster.combat
	for i in 720:
		if c.can_act() and c.cooldown_move=="" and c.gcd_t<=0. and c.move_cd.get(move,0.)<=0.:break
		await process_frame
	_check(c.can_act() and c.gcd_t<=0. and c.move_cd.get(move,0.)<=0.,move+" "+kind+" ready again")
	if failed:return
	c.moves[0]=move
	foe.global_position=caster.global_position+Vector3.RIGHT*4.
	print("VOLT Q ",move," ",kind," active=",c.can_act()," cooldown=",c.cooldown_move," cd=",c.move_cd)
	await physics_frame
	_press(KEY_Q,true)
	await process_frame
	await physics_frame
	_press(KEY_Q,false)
	var shot:Node
	for i in 150:
		for s in get_nodes_in_group("live_wire_shot"):
			if s.user==caster:shot=s
		if shot:break
		await process_frame
	_check(is_instance_valid(shot),move+" Q fired")
	if not is_instance_valid(shot):
		print("VOLT state selected=",c.selected_move," cd=",c.move_cd," prepare=",c.prepare_id," caster=",caster," side=",caster.side," speed=",battle.fight_speed())
		return
	var hp:int=foe.hp
	var observed:=false
	var start:Vector3=caster.global_position
	var lure:Node
	if kind=="redirect":
		# A Follow Me user switches out alive while the bolt is in flight.
		lure=root.get_node("Encounters").spawn_creature({"species":"Snorlax","level":48},current_scene,start+Vector3(0,0,4))
		lure.process_mode=Node.PROCESS_MODE_DISABLED
		lure.side=foe.side
		lure.add_to_group("combatant")
		lure.combat.follow_me_t=1.0
		await process_frame
		_check(is_instance_valid(shot) and shot.target==lure,"Follow Me redirected")
		lure.remove_from_group("combatant")
		lure.combat.follow_me_t=0.0
		battle._retarget_allies()
		_check(caster.opponent==foe,"original target reacquired")
	if kind in ["dodge","moving","depart","pause"]:
		var lateral:Vector3=Vector3.UP.cross(shot.vel).normalized()
		var radius:float=foe.body_radius()+shot.art_radius()
		var gap:float=(maxf(shot.hit_radius,foe.body_radius()+.1)+radius)*.5
		var aim:Vector3=shot.global_position+shot.vel*shot.get_process_delta_time()*battle.fight_speed()+lateral*gap
		foe.global_position=aim-Vector3.UP*foe.look_height()*.4
		await process_frame
		if is_instance_valid(shot):
			observed=shot._closing==foe
			print("VOLT contact ",observed," gap=",gap," radius=",radius," velocity=",shot.vel)
		if kind=="pause":
			battle.set_paused(true)
			var point:Vector3=shot.global_position
			for i in 16:await process_frame
			_check(is_instance_valid(shot) and shot.global_position.is_equal_approx(point),"pause preserves flight")
			battle.set_paused(false)
		if kind=="moving":_press(KEY_LEFT,true)
		if kind=="depart":foe.remove_from_group("combatant")
		else:foe.global_position+=lateral*2.
		_check(observed,"grazing contact started")
	if kind=="moving":
		for i in 15:await process_frame
		_press(KEY_LEFT,false)
		_check(start.distance_to(caster.global_position)>.01,"caster moved")
	for i in 100:await process_frame
	if is_instance_valid(lure):lure.queue_free()
	if kind=="depart":foe.add_to_group("combatant")
	if is_instance_valid(shot):
		print("VOLT retained distance=",shot._travelled," range=",shot.range_m," closing=",shot._closing==foe," resolved=",shot.cooldown_resolved," cooldown=",c.cooldown_move)
	_check(not is_instance_valid(shot),"projectile released")
	_check(c.cooldown_move=="","cooldown started")
	_check(get_nodes_in_group("style_a_live_wire").is_empty(),"electric effect retired")
	if kind=="hit":_check(foe.hp<hp,"normal direct hit")
	else:_check(foe.hp==hp,"no phantom damage")
