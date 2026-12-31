extends SceneTree
## S tap via the normal player controller. Every scenario uses a temporary party.
var game: Node
var out: String
var player: Node3D
var failed := 0
func _initialize() -> void:
	preload("compact.gd").configure(root)
	call_deferred("_run")

func check(ok:bool,message:String)->void:
	if not ok: failed+=1
	print("CONTACT ", "OK " if ok else "FAIL ",message)

func snap(tag:String)->void:
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out+"/"+tag+".png")

func _bones(node:Node3D,label:String)->void:
	for sk:Skeleton3D in node.find_children("*","Skeleton3D",true,false):
		for j in sk.get_bone_count():
			var key:=sk.get_bone_name(j)
			var g:Vector3=sk.global_transform*sk.get_bone_global_pose(j).origin
			var p:Vector3=node.global_transform.affine_inverse()*g
			print(label," ",key," ",p.snapped(Vector3.ONE*.001)," ",sk.get_bone_name(sk.get_bone_parent(j)) if sk.get_bone_parent(j)>=0 else "-")

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	game=root.get_node("Game")
	root.get_node("Debug").no_encounters=true
	seed(1703)
	var preview=load("res://scripts/aipro_preview.gd").new()
	root.add_child(preview)
	await preview._run("coast")
	player=game.get_player()
	var kit=player.get_node("FieldKit")
	var cam=game.get_camera_rig()
	# Browser and headless launchers may insert flags before the slot.
	var i:=0
	for token in args.slice(1):
		if token.is_valid_int():
			i=int(token)
			break
	if i<0 or i>=game.party.size():
		check(false,"invalid party slot")
		quit(1)
		return
	await create_timer(3.15).timeout
	var buddy:Node3D=game.companions[0]
	if i!=0:
		await game.recall(0)
		buddy=await game.send_out(i,player.global_position+Vector3.LEFT*1.05)
		await create_timer(.94).timeout
	check(buddy!=null and not game.is_busy(),"can approach")
	if args.has("bones"):
		_bones(kit._visual,"TRAINER")
		_bones(buddy._model_visual,"FRIEND")
		print("AXES ",kit._visual.global_transform," ",buddy._model_visual.global_transform)
	cam._user_yaw=-13.
	cam._user_pitch=-4.6
	cam.snap()
	await create_timer(.23).timeout
	print("POSE ",player.global_position," ",buddy.global_position," ",buddy._model_visual.display_height," ",buddy.body_radius()," ",player._focus_npc)
	await snap("start")
	if not args.has("bones") or args.has("test"):
		await _pat(args,buddy,i,kit)
	if args.has("party"):
		var folder:=out
		for j in range(1,6):
			out=folder+"/"+str(j)
			DirAccess.make_dir_recursive_absolute(out)
			await game.recall(j-1)
			await create_timer(.415).timeout
			buddy=await game.send_out(j,player.global_position+Vector3.LEFT*(1.17 if j<5 else 1.43))
			await create_timer(1.134).timeout
			if not is_instance_valid(buddy):
				check(false,"send out %d"%j)
				break
			print("SLOT ",j," ",buddy.species," radius ",buddy.body_radius()," height ",buddy._model_visual.display_height)
			await _pat(args,buddy,j,kit)
	var audio:=root.get_node("Audio")
	audio.stop_music(.09)
	audio.set_ambience("",.09)
	await create_timer(.52).timeout
	var book:=get_first_node_in_group("travel_book")
	if book:await book.finish_preview()
	print("COAST_CONTACT_DONE failures=",failed)
	quit(1 if failed>0 else 0)

func _pat(args:PackedStringArray,buddy:Node3D,i:int,kit:Node)->void:
	if args.has("party") and i>0:
		# Repeat from a fixed mark on the same flat path. Large actors' own
		# follow radii may otherwise put the story sign closer than the buddy.
		player.face_toward(player.global_position+Vector3.LEFT)
		buddy.global_position=player.global_position+Vector3.LEFT*(1.02 if i<5 else 1.14)
		buddy.facing=Vector3.RIGHT
		buddy.set_act(buddy.Act.COME)
		buddy.come_radius=1.19
		await create_timer(.612).timeout
		print("MARK ",player._focus_npc," ",buddy.global_position," act ",buddy.act)
	# On the town path an NPC can cross between the player and the buddy.
	# Wait for the actual interaction prompt, including one complete tick of
	# stability. Never replace the target of the player controller by hand.
	var ready_frames:=0
	for tick in 240:
		if player._focus_npc==buddy:
			ready_frames+=1
			if ready_frames>=3:break
		else:
			ready_frames=0
			if tick==0:print("WAIT_FOR_BUDDY ",player._focus_npc)
			if tick%40==0:player.face_toward(buddy.global_position)
		await physics_frame
	if ready_frames==3:print("FRIEND_PROMPT ",buddy.species," slot=",i)
	var m=game.party[i]
	var value:int=m.friend
	if ready_frames<3 or player._focus_npc!=buddy or not game._can_friend(i):
		check(false,"pat focus unavailable")
		return
	for held in [true,false]:
		var e:=InputEventKey.new()
		e.keycode=KEY_S
		e.physical_keycode=KEY_S
		e.pressed=held
		Input.parse_input_event(e)
		for wait in 3:await process_frame
	var pat=kit._pose.get_skeleton().get_node_or_null("FieldPat")
	check(is_instance_valid(pat),"S tap starts gesture")
	if not is_instance_valid(pat):return
	var shot:=0
	var closest:=1.
	var ankle:=.0
	var reached:=false
	var moved:=false
	for count in 82:
		if not is_instance_valid(pat):break
		if shot<4 and pat._at>[.203,.465,.736,1.005][shot]:
			shot+=1
			print("REACH ",pat._at," ",pat._amount," ",pat._target()," distance ",pat.hand_error," feet ",pat.ankle_error)
			if not args.has("fast") or shot==2:await snap("hand%d"%shot)
		if not is_instance_valid(pat):break
		closest=minf(closest,pat.hand_error)
		ankle=maxf(ankle,pat.ankle_error)
		reached=reached or pat.palmed
		if not moved and args.has("cancel") and pat._at>.25:
			Input.action_press("move_right")
			moved=true
		await process_frame
	if moved:Input.action_release("move_right")
	print("CEIL ",closest," ",ankle)
	await create_timer(.53).timeout
	if not args.has("fast"):await snap("finish")
	check(not buddy.has_meta("field_pat") and not buddy.hopping,"follow restored")
	check(not is_instance_valid(pat),"modifier released")
	check(m.friend==mini(255,value+game.PET_GAIN) and game._cooldown.get(i,0.)>0.,"single gain")
	check(not game.pet(i),"cooldown unchanged")
	if not args.has("cancel"):
		check(reached and closest<.07,"palm within 7 cm")
		check(ankle<.021,"stable shoes")
	else:check(moved and not reached,"movement interrupted pat")
	check(not load("res://scripts/state/save_game.gd").enabled,"save disabled")
