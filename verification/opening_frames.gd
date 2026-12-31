extends "live_world.gd"
## The opening shot of a real encounter. Compare the rendered actor, not
## just its rest pose, with the same frame without its skinned meshes.
var report:=[]
func _run()->void:
	_boot()
	var battle:=root.get_node("Battle")
	var debug:=root.get_node("Debug")
	debug.auto_dialog=true
	debug.recording=false
	debug.save_slot=0
	game.state.reset_new_game()
	game.state.add_starter("Charizard",62)
	game.flags["starter_chosen"]=true
	game.flags["rival_battle_done"]=true
	await motion.go_to(WORLD,"start",true,.148)
	_time(15)
	var list:=PackedStringArray(["Venusaur","Pidgeot","Pikachu","Onix","Blastoise","Dragonite"])
	var cycles:=1
	var quick:bool=args.has("opening_only")
	var samples:=[1,2,5] if quick else [1,2,3,5,8,12,16]
	for arg in args:
		if arg.begins_with("only="):list=arg.substr(5).split(",")
		elif arg.begins_with("cycles="):cycles=clampi(arg.substr(7).to_int(),1,16)
		elif arg.begins_with("dex="):
			var marks:=arg.substr(4).split("-")
			var dex=load("res://scripts/dex.gd")
			var index:={}
			for species in dex.all_species():
				var number:=int(dex.species(species).get("dex_no",0))
				if number in range(1,152):index[number]=str(species)
			list.clear()
			for id in range(int(marks[0]),int(marks[-1])+1):list.append(index[id])
	check(not list.is_empty(),"at least one encounter")
	var hero=game.get_player()
	var rig=game.get_camera_rig()
	await create_timer(5.2 if args.has("catalogue") else 3.156).timeout
	for turn in range(list.size()*cycles):
		var foe_name:=list[turn%list.size()]
		var cycle:=floori(float(turn)/list.size())
		var suffix:="-%02d"%cycle if cycles>1 else ""
		var start:Vector3=hero.global_position+Vector3.RIGHT
		await load("res://scripts/pokemon_sprites.gd").prepare_species(foe_name)
		var held=root.get_node("Encounters").spawn_creature({"species":foe_name,"level":59},current_scene,start)
		held.peace_timer=30.
		for j in 120:
			if is_instance_valid(held._model_visual) and held._model_visual.visible:break
			await process_frame
		if cycles>1:
			# Fix a different idle phase on each pass without changing the
			# animation, battle camera or spawn height.
			held._bob_phase=TAU*float(cycle)/cycles
			if args.has("early_tick"):await process_frame
			else:await create_timer(.086).timeout
		rig.center_orbit()
		rig.snap()
		battle.start_battle(held)
		var count:=0
		var strikes:=0
		for j in 520:
			await RenderingServer.frame_post_draw
			if not battle.in_battle:continue
			if not battle._intro:break
			if count>=int(samples[-1])+1:
				battle._intro_skip=true
				continue
			count+=1
			if count not in samples:continue
			if "debug_pose" in args:
				var cam:Camera3D=rig.camera
				var visual:Node3D=held._model_visual
				var seen:Array=[]
				for h in [0.,rig._body_height(held)]:
					seen.append(cam.unproject_position(held.global_position+Vector3.UP*h).round())
				print("POSE ",foe_name," ",count," camera=",cam.global_position," view=",cam.get_camera_transform().origin," body=",held.global_position," placed=",visual.global_position," x=",visual.global_basis.x," y=",visual.global_basis.y," z=",visual.global_basis.z," projected=",seen)
			var meshes:=[]
			for mi in held._model_visual._motion.find_children("*","MeshInstance3D",true,false):
				if mi.is_visible_in_tree() and root.get_camera_3d().cull_mask&mi.layers:meshes.append([mi])
			var diff:Dictionary=audit._step(root,meshes)
			var shot:Image=diff.normal
			var bb:Array=diff.bounds
			var intro=game.get_hud().intro
			var scale:=clampf(shot.get_height()/720.,.68,1.66)
			var top:=clampf(59.*scale,38.,shot.get_height()*.11)*float(intro._amount)
			var bottom:=clampf(81.*scale,46.,shot.get_height()*.147)*float(intro._amount)
			var safe:bool=diff.count>=95 and bb[0]>5 and bb[1]>top+5 and bb[2]<shot.get_width()-6 and bb[3]<shot.get_height()-bottom-5
			if not safe:strikes+=1
			report.append({"name":foe_name,"frame":count,"box":bb,"pixels":diff.count,"bar_top":top,"bar_bottom":bottom,"clear":safe,"height":shot.get_height(),"width":shot.get_width(),"cycle":cycle})
			print("OPENING ",foe_name," ",count," ",bb," pixels=",diff.count," safe=",safe," bars=",roundi(top),"/",roundi(bottom)," time=",snappedf(rig._encounter._elapsed,.01)," lens=",snappedf(rig.camera.position.length(),.01)," body=",snappedf(rig._body_height(held),.01))
			if not quick or count==1 or not safe:
				var base:=foe_name.replace("'","_")+suffix
				check(shot.save_webp(out.path_join(base+"-%02d.webp"%count),true,.974)==OK,"output")
		if "require" in args:check(strikes==0,foe_name+" no edge cuts")
		check(count>=int(samples[-1]),foe_name+" real opening")
		if battle.in_battle:await battle.end_battle("fled")
		if is_instance_valid(held):held.queue_free()
		# Allow the previous recall callout to finish between catalogue entries.
		await create_timer(1.36 if args.has("catalogue") else .714).timeout
	var f:=FileAccess.open(out.path_join("opening.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(report,"\t")+"\n")
	f.close()
	check(report.size()==list.size()*cycles*samples.size(),"complete frame measurements")
	print("OPENINGS ",list.size()*cycles," checks=",report.size()," issues=",errors)
	await _end()
