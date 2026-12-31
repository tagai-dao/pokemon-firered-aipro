extends "live_activities.gd"
## Verify the head turn on the real in-world bodies. Run from an isolated
## new game and use ordinary interactions. No preview or profile writes.
var rig:Node
var kit:Node
var stats:=[]
var npc:Node3D

func _run()->void:
	_boot()
	var names:=["Pikachu","Eevee","Bulbasaur","Charmander","Squirtle","Arcanine"]
	if "sample" in args:names.resize(2)
	if "large" in args:names=["Arcanine","Blastoise","Charizard"]
	if "worms" in args:names=["Caterpie","Weedle","Wartortle","Geodude","Pinsir","Exeggcute"]
	game.state.reset_new_game()
	game.state.add_starter(names[0],19)
	game.flags["has_pokedex"]=true
	game.flags["starter_chosen"]=true
	game.flags["rival_battle_done"]=true
	for i in range(1,names.size()):
		game.party.append(load("res://scripts/stats/mon.gd").create(names[i],18))
	await motion.go_to(WORLD,"start",true,.1)
	visitor=game.get_player()
	rig=game.get_camera_rig()
	kit=visitor.get_node("FieldKit")
	_time(14)
	await create_timer(3.26).timeout
	for i in names.size():
		await _pair(i,names[i])
	var report:=FileAccess.open(out.path_join("gaze.json"),FileAccess.WRITE)
	report.store_string(JSON.stringify(stats,"\t")+"\n")
	report.close()
	await _end()

func _pair(i:int,label:String)->void:
	if i>0:
		await game.recall(i-1)
		await create_timer(.33).timeout
	visitor.face_toward(visitor.global_position+Vector3(-1.,0.,.256))
	var p:=visitor.global_position+Vector3(-1.22,.0,.251)
	_time(14 if i%2==0 else 18)
	npc=await game.send_out(i,p)
	if not check(is_instance_valid(npc),label+" loaded"):return
	rig._user_yaw=-15.
	rig._user_zoom=-1.23
	rig._user_pitch=-6.75
	rig.snap()
	await create_timer(.21).timeout
	var motion_rig:Node3D=npc._model_visual
	var layer:=motion_rig.find_child("CompanionGaze",true,false)
	if "worms" in args:
		await create_timer(1.41).timeout
		check(motion_rig.is_visible_in_tree(),label+" visible")
		await shot(label+"-rest",.0)
		if not is_instance_valid(layer):
			stats.append({"name":label,"head_joint":false})
			return
	if not check(is_instance_valid(layer),label+" gaze attached"):return
	var min_pitch:=.0
	var max_turn:=.0
	var peak:=.0
	var pos:Vector3=npc.global_position
	var looking:=false
	var joints:=0
	var sk:Skeleton3D=layer.get_skeleton()
	var head:int=layer._head
	var before:Basis=sk.get_bone_global_pose(head).basis
	for frame in 62:
		await process_frame
		if not check(is_instance_valid(npc),label+" valid"):return
		peak=maxf(peak,layer.weight)
		min_pitch=minf(min_pitch,float(layer.turn.y)*layer.weight)
		max_turn=maxf(max_turn,absf(layer.turn.x*layer.weight))
		if not looking and layer.weight>.6:
			await shot(label+"-engaged",.0)
			looking=true
		if before!=sk.get_bone_global_pose(head).basis:joints+=1
	print("FRAMING ",label," height ",motion_rig.display_height," shift ",rig._duo_focus," size ",rig._duo_height," screen ",rig._duo_angle," dissolve ",motion_rig._dissolve," approach ",npc.global_position-visitor.global_position)
	var log:={"name":label,"peak":peak,"yaw":max_turn,"pitch":min_pitch,"joint_samples":joints,"skeleton":sk.get_bone_name(head),"distance":pos.distance_to(npc.global_position)}
	print("GAZE ",log," mode=",npc.mode," act=",npc.act," velocity=",npc.velocity," focus=",visitor._focus_npc==npc)
	stats.append(log)
	check(peak>.61 and joints>6,label+" tracked pose")
	check(absf(min_pitch)<.396 and max_turn<.56,label+" safe angles")
	await shot(label+"-rest",.0)
	var replies:int=kit.replies
	var fri:int=game.party[i].friend
	var stamp:float=game._passive_t
	await key(KEY_Z)
	await shot(label+"-hello",.49)
	await create_timer(1.26).timeout
	check(kit.replies>replies,label+" greeted")
	var passive:int=game.PASSIVE_GAIN if game._passive_t<stamp else 0
	check(int(game.party[i].friend)==fri+passive,label+" no extra reward")
	fri=int(game.party[i].friend)
	if i<2 and not ("large" in args or "worms" in args):
		visitor.face_toward(npc.global_position)
		await create_timer(.26).timeout
		if check(visitor._focus_npc==npc,label+" interactable"):
			await key(KEY_S)
			await shot(label+"-pat",.63)
			await create_timer(1.91).timeout
			check(int(game.party[i].friend)>=fri+game.PET_GAIN,label+" completed pat")
	await shot(label+"-return",.14)
	if "orbit" in args:
		if not check(not game.menu_open and visitor._focus_npc==npc,label+" manual orbit entry"):return
		var basis:=root.get_final_transform().affine_inverse().basis_xform(Vector2.RIGHT)
		var input_scale:float=maxf(.001,basis.length())
		var drag:=InputEventMouseButton.new()
		drag.button_index=MOUSE_BUTTON_RIGHT
		drag.pressed=true
		Input.parse_input_event(drag)
		await process_frame
		var motion_event:=InputEventMouseMotion.new()
		motion_event.button_mask=MOUSE_BUTTON_MASK_RIGHT
		motion_event.relative=Vector2(96.,-3.)/input_scale
		Input.parse_input_event(motion_event)
		await process_frame
		drag.pressed=false
		Input.parse_input_event(drag)
		await create_timer(1.17).timeout
		print("ORBIT ",label," ",rig._user_yaw," ",rig._duo_angle," input scale ",input_scale)
		check(absf(rig._user_yaw+36.12)<.11 and absf(rig._duo_angle)<.025,label+" user yaw")
		await shot(label+"-manual",.0)
		rig.center_orbit()
		await create_timer(1.02).timeout
		check(rig._duo_manual==0 and absf(rig._user_yaw)<.001,label+" reset orbit")
		await shot(label+"-centered",.0)
