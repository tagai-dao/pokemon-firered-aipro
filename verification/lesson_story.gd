extends "live_activities.gd"
## Exercise a true first-battle lesson. Only the starter and pre-battle
## flags are set in memory. Drive the six lesson steps with input actions.
var battle: Node
var tutor: Node
var observed: Dictionary = {}
var beat := 0
var live := false
var result := ""
var held := ""
var hero_floor := false
var contact_frames:=0

func _contact_frame()->void:
	if not is_instance_valid(battle.partner) or not is_instance_valid(battle.wild):return
	var lens:=root.get_camera_3d()
	var pair:=[battle.partner,battle.wild]
	var line:="CONTACT %04d"%beat
	var world:=PackedVector3Array()
	var view:=PackedVector2Array()
	for body in pair:
		var model:Node3D=body._model_visual
		if not is_instance_valid(model) or not model.visible:return
		var height:float=body.model_nameplate_anchor().y-body.global_position.y-.27
		var foot:Vector3=body.get_global_transform_interpolated().origin
		var offset:Vector3=model.global_position-body.global_position
		var center:=foot+Vector3(offset.x,height*.54,offset.z)
		var screen:=lens.unproject_position(center)
		var scale_px:=lens.unproject_position(center+Vector3.UP*height).distance_to(screen)
		line+=" %s body=%s r=%.2f h=%.2f clip=%s off=%s m=%s screen=%s px=%.1f"%[body.look_species(),foot.snapped(Vector3.ONE*.01),body.body_radius(),height,model._clip,offset.snapped(Vector3.ONE*.01),model._motion.position.snapped(Vector3.ONE*.01),screen.round(),scale_px]
		world.append(foot)
		view.append(screen)
	print(line," gap=%.3f pixels=%.1f"%[world[0].distance_to(world[1]),view[0].distance_to(view[1])])
	if "reel" in args and contact_frames<106:
		await _capture("contact-%04d"%contact_frames)
	contact_frames+=1

func _action(key_name:String, down:bool) -> void:
	var input:=InputEventAction.new()
	input.action=key_name
	input.pressed=down
	Input.parse_input_event(input)
	Input.flush_buffered_events()

func _tap(action:String) -> void:
	_action(action,true)
	await process_frame
	_action(action,false)
	await process_frame

func _step_toward(key_name: String) -> void:
	if held==key_name:return
	if not held.is_empty():_action(held,false)
	held=key_name
	if not held.is_empty():_action(held,true)

func _capture(label:String) -> void:
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_webp(out.path_join(label+".webp"),true,.967)==OK,label)

func _run() -> void:
	_boot()
	var debug:=root.get_node("Debug")
	debug.recording=false
	debug.auto_dialog=true
	var settings:=root.get_node("Settings")
	settings.battle_tips=true
	settings.first_mon=true
	var oak:=root.get_node("Story")
	battle=root.get_node("Battle")
	game.state.reset_new_game()
	var starter:="Squirtle" if "water" in args else ("Charmander" if "fire" in args else "Bulbasaur")
	game.state.player_gender="green" if "female" in args else "red"
	game.state.add_starter(starter,5)
	var dress=load("res://scripts/coast/travel_style.gd")
	for arg in args:
		if arg.begins_with("costume="):game.flags[dress.FLAG]=arg.get_slice("=",1)
	var expected:String=dress.FILES[dress.current()]
	var versus_seen:=0
	var matched:=false
	game.flags.merge({"night_prologue_done":true,"starter":starter,"starter_chosen":true,"oak_stopped":true,
		"rival_starter":{"Bulbasaur":"Charmander","Charmander":"Squirtle","Squirtle":"Bulbasaur"}[starter]},true)
	await motion.go_to(BASE+"pallet_town_interiors.tscn","lab",true,.15)
	_time(13)
	visitor=game.get_player()
	var centre:Node3D=current_scene.find_child("RivalBattleSpot",true,false)
	if not check(centre!=null and is_instance_valid(visitor),"lab scene"):
		await _end()
		return
	visitor.global_position=centre.global_position+Vector3(.0,.005,2.17)
	motion.reset_interp(visitor)
	game.get_camera_rig().snap()
	game.battle_ended.connect(func(outcome):result=str(outcome))
	await create_timer(1.4).timeout
	await _capture("room")
	if not oak.running:oak.lab_exit()
	for f in range(5700):
		await process_frame
		beat+=1
		if "contact" in args and observed.has("attack"):await _contact_frame()
		var versus:=get_first_node_in_group("battle_versus")
		if is_instance_valid(versus):
			versus_seen+=1
			if versus_seen==23:await _capture("versus")
			for rendered:Node3D in versus.find_children("AIPROModel","Node3D",true,false):
				if rendered._model_ready and rendered._motion.get_child(0).scene_file_path.ends_with(expected+".glb"):matched=true
		if not battle.in_battle:
			if live:break
			if beat>1700:break
			continue
		if not live:
			debug.auto_dialog=false
			live=true
			await _capture("opening")
		tutor=get_first_node_in_group("battle_tutorial")
		if not is_instance_valid(tutor):continue
		if tutor._lesson<0:
			if observed.size()>=6:
				_step_toward("")
				if not observed.has("fight"):
					await _capture("fight")
					observed["fight"]=beat
				battle.autopilot=true
				debug.auto_dialog=true
				if beat-int(observed.fight)>240 and is_instance_valid(battle.wild):
					battle.wild.take_damage(99999, Vector3.ZERO,0.)
			elif beat%42==0:
				await _tap("confirm")
			continue
		var step:=str(tutor.LESSON[tutor._lesson])
		if step in ["moves","stat"] and beat%5==0 and is_instance_valid(battle.wild) and is_instance_valid(battle.partner):
			print("SPACE ",step," ",beat," delta=",battle.wild.global_position-battle.partner.global_position," mods=",battle.wild.stages," chips=",tutor._lesson_target("stat"))
		if not hero_floor:
			var local:Vector3=centre.to_local(visitor.global_position)
			var view:Dictionary=battle.trainer_battle.versus
			print("TRAINERS ",view," match=",matched," seen=",versus_seen)
			check(matched and str(view.get("hero_face","")).ends_with(dress.KEYS[dress.current()]+".webp") and str(view.get("foe_face","")).ends_with("blue.webp"),"versus appearance")
			print("POSITION ",local," foe ",centre.to_local(battle.trainer_battle.node.global_position))
			hero_floor=check(absf(local.y)<.08 and local.x> -4.12,"player above stairs")
			if not hero_floor:break
		if not observed.has(step) and tutor._lesson_t>=.522:
			observed[step]=beat
			print("LESSON ",step," rect=",tutor._lesson_target(step)," bubble=",tutor._bubble.get_global_rect())
			if step=="stat":
				var stat:=str(tutor._move_def(tutor._status_slot).get("stat",""))
				check(int(battle.wild.stages.get(stat,0))<0 and tutor._lesson_target(step).has_area(),"visible drop")
			var box:Rect2=tutor._bubble.get_global_rect()
			check(root.get_visible_rect().encloses(box),step+" bubble clipped")
			check(not box.intersects(tutor._lesson_target(step)),step+" bubble covers control")
			var hud:=get_first_node_in_group("battle_plate_layout")
			if hud:
				for area in hud._silhouettes:
					if box.intersects(area):print("OBSTRUCT ",step," ",area)
			await _capture("lesson-"+step)
		if tutor._lesson_t<.94:continue
		if step=="moves" or step=="attack":
			if step=="attack" and is_instance_valid(battle.wild) and is_instance_valid(battle.partner):
				var diff:Vector3=battle.wild.global_position-battle.partner.global_position
				_step_toward(("move_right" if diff.x>0. else "move_left") if absf(diff.x)>.945 else "")
			if beat%9==0:await _tap("move_%d"%(battle.tut_move+1))
		elif step!="stat" and beat%7==0:
			await _tap("confirm")
		if beat%180==0:print("INSTRUCTION ",step," beat=",beat," live=",live)
	_step_toward("")
	debug.auto_dialog=true
	for f in 1250:
		await process_frame
		if game.flags.get("rival_battle_done",false) and not oak.running:break
	check(not result.is_empty() and game.flags.get("rival_battle_done",false),"battle ended")
	check(hero_floor and observed.size()==7 and game.flags.get("tut_battle_lesson",false),"lesson progression")
	print("DUEL ",result," ",observed)
	if not errors:
		var restored:=root.get_camera_3d()
		if restored:
			print("RETURN eye=",restored.global_position," hero=",visitor.global_position," direction=",-restored.global_basis.z," focus=",game.get_camera_rig().global_position)
		await _capture("after")
		if "return" in args:
			for t in 24:
				await process_frame
				if t in [0,2,5,10,15,23]:
					print("RECOVER ",t," eye=",restored.global_position," focus=",game.get_camera_rig().global_position)
					await _capture("recover-%02d"%t)
		await oak._leave_room("Lab")
		await oak._await_transition()
		await create_timer(1.356).timeout
		var field:String=game.event_zone(game.get_player())
		print("EXIT ",field)
		check(field=="pallet_town" and oak._auto_failed.is_empty(),"leave lab")
		await _capture("outside")
		await create_timer(3.74).timeout
	unload_current_scene()
	await process_frame
	await load("res://scripts/async_assets.gd").release_abandoned()
	await _end()
