extends "blocks.gd"
## Enter the project's service rooms through their own manifests. Trigger
## healing and the item/storage menus through the player's usual S key.
var args:PackedStringArray
var player:Node3D
var room:Node3D
var tests:=0

func _run()->void:
	args=OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.unfocusable=true
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_size=Vector2i(1280,720)
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	TranslationServer.set_locale("zh_CN")
	seed(1703)
	var save:=load("res://scripts/state/save_game.gd")
	save.enabled=false
	var debug:=root.get_node("Debug")
	debug.fps_on=false
	debug.no_trainers=true
	debug.no_encounters=true
	debug.auto_dialog=true
	debug.auto_test_party=false
	game=root.get_node("Game")
	trn=root.get_node("Transitions")
	game._apply_checkpoint(game.CHECKPOINTS["pallet"])
	var tour:=load("res://scripts/coast/itinerary.gd")
	tour.prepare_party()
	game.flags["has_parcel"]=true
	var lots:=["viridian","pewter","cerulean","fuchsia","cinnabar","celadon","lavender","saffron","vermilion","indigo_plateau","mt_moon","route_10"]
	for id in lots:
		if not args.has("all") and not args.has(id):continue
		var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/interiors/"+id+".json"))
		var whole:PackedScene=load(String(data.scene))
		for spec in data.rooms:
			if spec.node not in ["PokemonCenter","PokeMart"]:continue
			await trn.go_to(data.scene,spec.spawns[0],true,.15)
			root.get_node("Clock").set_time(0,20 if id in ["fuchsia","cerulean"] else 12,0)
			await create_timer(.839).timeout
			player=game.get_player()
			room=current_scene.get_node_or_null(spec.node)
			check(room!=null and room.is_in_group("coast_services") and has_group("coast_room") and player.controls_enabled,id+" "+spec.node)
			if not room or not room.is_in_group("coast_services"):break
			await shot(id+"_"+spec.node)
			var full:bool=id in ["viridian","pewter"] or args.has("deep")
			if full and not game.is_out(0):
				await game.send_out(0,player.global_position+Vector3.RIGHT*1.2)
				await create_timer(.55).timeout
			if full:check(is_instance_valid(game.companions.get(0)),"follower present")
			if spec.node=="PokemonCenter":
				check(room._member_icons.size()==6 and room._member_icons[0].visible and room._member_icons[0].texture!=null,"PC roster")
				if full:await care(id)
			else:
				if full:await shop(id)
			tests+=1
			if errors:break
		whole=null
		if errors:break
	check(not save.enabled and tests>0,"disabled saving")
	for kind in ["AudioStreamPlayer","AudioStreamPlayer3D"]:
		for node in root.find_children("*",kind,true,false):node.stop()
	root.get_node("Audio").stop_music(.1)
	root.get_node("Audio").set_ambience("",.1)
	await create_timer(.61).timeout
	print("COAST_SERVICES_DONE rooms=",tests," failures=",errors)
	quit(errors)

func speak(what:Node3D,at:Vector3)->bool:
	player.global_position=room.to_global(at)
	player.face_toward(what.global_position)
	trn.reset_interp(player)
	game.get_camera_rig().snap()
	var ready:=Time.get_ticks_msec()+281
	await create_timer(.62).timeout
	while Time.get_ticks_msec()<ready:await process_frame
	# Simulate a follower who has caught up in a narrow aisle. Checking
	# both directions prevents a clerk claiming input behind the avatar.
	var pet:Node3D=game.companions.get(0)
	if is_instance_valid(pet):
		var old:=pet.global_position
		pet.global_position=player.global_position-player.facing_vector()*.786
		player._update_npc_focus()
		check(player._focus_npc==what,"facing counter "+str(what.name))
		player.face_toward(pet.global_position,false)
		player._update_npc_focus()
		check(player._focus_npc==pet,"return to companion "+str(what.name))
		pet.global_position=old
		player.face_toward(what.global_position)
		player._update_npc_focus()
		print("SERVICE_PRIORITY ",what.name," done")
	print("SERVICE_TARGET ",what.name," ",player.global_position," ",player._focus_npc," ",game.is_busy())
	check(player._focus_npc==what,"focus "+str(what.name))
	if player._focus_npc!=what:return false
	for held in [true,false]:
		var e:=InputEventKey.new()
		e.physical_keycode=KEY_S
		e.keycode=KEY_S
		e.pressed=held
		Input.parse_input_event(e)
		await process_frame
	return true

func care(id:String)->void:
	var eye:=root.get_camera_3d()
	var k:float=room._scale
	# Temporary party state in an isolated preview.
	var before:Texture2D=room._member_icons[0].texture
	game.party.reverse()
	game.party_changed.emit()
	check(before!=room._member_icons[0].texture,"roster changed")
	game.party.reverse()
	game.party_changed.emit()
	game.party[0].hp=1
	var npc:Node3D=room.get_node("NPC_Nurse")
	if not await speak(npc,Vector3(0.,.044,-1.57*k+.419)):return
	var machine:Node3D=room.get_node("HealingMachine")
	for j in 245:
		if machine.playing:break
		await process_frame
	check(machine.playing,"nurse started machine")
	if not machine.playing:
		await shot("not_started")
		return
	await create_timer(2.48).timeout
	check(room._shot!=null and root.get_camera_3d()==room._shot and machine.balls[0].visible,"live machine lens")
	await shot(id+"_treatment")
	for i in 640:
		if not machine.playing and not game.talking and player.controls_enabled and not room._shot:break
		await process_frame
	check(player.controls_enabled and game.party[0].hp==game.party[0].max_hp,"HP restored")
	check(root.get_camera_3d()==eye and not room._shot and not machine.balls[0].visible,"released lens")
	if errors:return
	var pc:=room.get_node("Props/PC") as Node3D
	if not await speak(pc,Vector3(4.05*k,.044,-1.498*k)):return
	for j in 250:
		if is_instance_valid(game.get_hud()._pc) and game.get_hud()._pc.visible:break
		await process_frame
	var panel:Control=game.get_hud()._pc
	check(is_instance_valid(panel) and panel.visible,"native storage")
	if is_instance_valid(panel):
		await shot(id+"_terminal")
		panel.close()
		await create_timer(.52).timeout

func shop(id:String)->void:
	var k:float=room._scale
	var npc:Node3D=room.get_node("NPC_Clerk")
	if not await speak(npc,Vector3(-4.*k,.034,-.422*k+.443)):return
	for j in 270:
		if is_instance_valid(game.get_hud()._shop) and game.get_hud()._shop.visible:break
		await process_frame
	var panel:Control=game.get_hud()._shop
	check(is_instance_valid(panel) and panel.visible,"native inventory")
	if is_instance_valid(panel):
		await create_timer(.757).timeout
		check(game.get_camera_rig()._dialog_shot>.82,"counter framing")
		await shot(id+"_checkout")
		panel._close()
		await create_timer(.62).timeout
		check(game.get_camera_rig()._dialog_shot<.17,"free look")
