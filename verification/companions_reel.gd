extends "live_activities.gd"
## Exercise interaction, wrist and courtyard in the real overworld. The
## recorder lives in the isolated test tree. No save slot or desktop input.
var reel_frame:=0
var _recording:=false
var _previous_frame:=-1
var moments:={}

func _take()->void:
	if not _recording or _previous_frame==Engine.get_process_frames():return
	_previous_frame=Engine.get_process_frames()
	reel_frame+=1
	if "movie" in args:
		var filename:=out.path_join("take-%04d.webp"%reel_frame)
		check(root.get_texture().get_image().save_webp(filename,true,.961)==OK,filename)

func _cue(label:String)->void:
	moments[label]=reel_frame
	print("CUE ",label," ",reel_frame)

func _run()->void:
	_boot()
	root.get_node("Debug").recording=false
	game.state.reset_new_game()
	game.state.player_gender="green"
	game.flags[load("res://scripts/coast/travel_style.gd").FLAG]="green"
	var species:="Pikachu"
	for arg in args:
		if arg.begins_with("buddy="):species=arg.get_slice("=",1)
	game.state.add_starter(species,19)
	game.flags["has_pokedex"]=true
	game.flags["starter_chosen"]=true
	game.flags["rival_battle_done"]=true
	await motion.go_to(WORLD,"start",true,.1)
	visitor=game.get_player()
	var rig:Node3D=game.get_camera_rig()
	var kit:=visitor.get_node("FieldKit")
	_time(14)
	await create_timer(3.26).timeout
	visitor.face_toward(visitor.global_position+Vector3(-1.,0.,.256))
	var p:=visitor.global_position+Vector3(-1.22,.0,.251)
	rig._user_yaw=-15.
	rig._user_zoom=-1.23
	rig._user_pitch=-6.75
	rig.snap()
	await create_timer(.4).timeout
	RenderingServer.frame_post_draw.connect(_take)
	_recording=true
	await create_timer(.42).timeout
	_cue("send")
	var npc:Node3D=await game.send_out(0,p)
	if not check(is_instance_valid(npc),"companion arrival"):
		await _end()
		return
	await create_timer(1.92).timeout
	_cue("hello")
	var replies:int=kit.replies
	await key(KEY_Z)
	await create_timer(1.93).timeout
	check(kit.replies>replies,"companion response")
	visitor.face_toward(npc.global_position)
	await create_timer(.26).timeout
	if check(visitor._focus_npc==npc,"companion nearby"):
		var before:int=game.party[0].friend
		_cue("pet")
		await key(KEY_S)
		await create_timer(2.67).timeout
		check(int(game.party[0].friend)>=before+game.PET_GAIN,"affection gained")
	if "wrist" in args:
		_cue("watch")
		var watch:=await _dial()
		if watch:
			await create_timer(1.03).timeout
			_cue("garden")
			await key(KEY_C)
			await create_timer(2.1).timeout
			var court:=get_first_node_in_group("coast_garden")
			if check(is_instance_valid(court),"garden opens"):
				_cue("call")
				await key(KEY_Z)
				await create_timer(1.48).timeout
				_cue("throw")
				await key(KEY_S)
				await create_timer(3.18).timeout
				_cue("exit")
				await key(KEY_ESCAPE)
				await create_timer(1.41).timeout
				check(not is_instance_valid(court) or not court.visible,"garden closes")
	_recording=false
	RenderingServer.frame_post_draw.disconnect(_take)
	_cue("finish")
	var record:=FileAccess.open(out.path_join("moments.json"),FileAccess.WRITE)
	record.store_string(JSON.stringify(moments,"\t")+"\n")
	record.close()
	await _end()
