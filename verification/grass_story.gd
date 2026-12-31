extends "live_activities.gd"
## A real Route 1 patch far from z=0. Confirm the shader's packed coordinates,
## the low companion clearance, and an A/B/A readback of its own influence.
var results:=[]
func _run()->void:
	_boot()
	var names:=["Caterpie","Weedle","Eevee","Pikachu","Arcanine"]
	game.state.reset_new_game()
	game.state.add_starter(names[0],19)
	for flag in ["has_pokedex","starter_chosen","rival_battle_done"]:game.flags[flag]=true
	for i in range(1,names.size()):game.party.append(load("res://scripts/stats/mon.gd").create(names[i],18))
	await motion.go_to(WORLD,"r1_south",true,.13)
	_time(14)
	visitor=game.get_player()
	await create_timer(2.33).timeout
	var patch:Node3D
	for node in get_nodes_in_group("tall_grass"):
		if node.global_position.distance_to(Vector3(-19.,0.,-27.))<.8:
			patch=node
			break
	if not check(is_instance_valid(patch),"Route 1 patch"):
		for node in get_nodes_in_group("tall_grass"):print("TUFT ",node.global_position)
		await _end()
		return
	var trigger:CollisionShape3D=patch.get_node("_gen_shape")
	var size:Vector3=trigger.shape.size
	var table:String=patch.encounter_table
	var active:bool=patch.encounters_enabled
	visitor.global_position=patch.global_position+Vector3(.64,.08,-.2)
	visitor.face_toward(visitor.global_position+Vector3(-1.,0.,.237))
	motion.reset_interp(visitor)
	var rig:=game.get_camera_rig() as Node3D
	rig._user_yaw=-14.
	rig._user_zoom=-1.23
	rig._user_pitch=-7.
	rig.snap()
	await create_timer(.9).timeout
	for i in names.size():
		if i>0:await game.recall(i-1)
		var at:=visitor.global_position+Vector3(-1.22,.0,.251)
		var mate:Node3D=await game.send_out(i,at)
		if not check(is_instance_valid(mate),names[i]+" sent"):break
		await create_timer(1.52).timeout
		_silent()
		await process_frame
		var index:=-1
		var sent:PackedVector4Array=patch._sent_pushers
		for j in sent.size():
			var p:=sent[j]
			if p.w>.0 and Vector2(p.x,p.z).distance_to(Vector2(mate.global_position.x,mate.global_position.z))<.08:index=j
		var label:String=names[i]
		print("GRASS ",label," at ",mate.global_position," shader ",sent.slice(0,3))
		if not check(index>=0,label+" matches XZ"):continue
		if i<2:check(sent[index].y>.2,label+" low")
		if label=="Arcanine":check(sent[index].y<.12,label+" tall")
		var row:={"species":label,"xz":[sent[index].x,sent[index].z],"clearance":sent[index].y}
		if DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			var off:=sent.duplicate()
			off[index].x+=100.
			var normal:Image=audit._take(root)
			patch._mat.set_shader_parameter("pushers",off)
			var absent:Image=audit._take(root)
			patch._mat.set_shader_parameter("pushers",sent)
			var after:Image=audit._take(root)
			var a:=normal.get_data()
			var b:=absent.get_data()
			var c:=after.get_data()
			var pixels:=0
			for k in range(0,a.size(),4):
				if absi(a[k+1]-b[k+1])>9 and absi(a[k+1]-c[k+1])<4:pixels+=1
			row["pixels"]=pixels
			print("BLADES ",label," ",pixels)
			check(pixels>40,label+" reversible pixels")
			check(normal.save_webp(out.path_join(label+".webp"),true,.965)==OK,label)
			check(absent.save_webp(out.path_join(label+"-static.webp"),true,.965)==OK,label+" off")
		results.append(row)
		game.get_hud().show()
	check(size==trigger.shape.size and table==patch.encounter_table and active==patch.encounters_enabled,"encounter unchanged")
	await game.recall(names.size()-1)
	await create_timer(.73).timeout
	for p:Vector4 in patch._sent_pushers:
		if p.w>0:check(p.y==.0,"no stale low pusher")
	if DisplayServer.get_name()!="headless":
		var f:=FileAccess.open(out.path_join("grass.json"),FileAccess.WRITE)
		f.store_string(JSON.stringify(results,"  ")+"\n")
		f.close()
	print("GRASS_DONE species=",results.size()," failures=",errors)
	await _end()
