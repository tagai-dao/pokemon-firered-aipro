extends "live_activities.gd"
## Use the ship's own spawn points. Never move a camera or change collision
## masks to frame the new detailing. Include the ladder wells and cabins.
const MAP := BASE+"ss_anne_interiors.tscn"
const STOPS:=["ssa_1f_in","ssa_1f_r4_back","ssa_1f_r7_back","ssa_2f_r4_back","ssa_3f_in","ssa_b1f_in","ssa_b1f_r3_back","ssa_b1f_r5_in","ssa_captain_in","ssa_kitchen_in","ssa_cargo_in"]

func _run()->void:
	_boot()
	var dbg:=root.get_node("Debug")
	dbg.auto_dialog=true
	dbg.save_slot=0
	game._apply_checkpoint(game.CHECKPOINTS.ss_anne_b1f)
	var stops:=STOPS.duplicate()
	if "cabins" in args:
		stops.clear()
		var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/interiors/ss_anne.json"))
		for entry in data.rooms:
			if entry.node!="SSAnneDeck":stops.append_array(entry.spawns)
	var report:=[]
	for code:String in stops:
		await motion.go_to(MAP,code,true,.243)
		var actor=game.get_player()
		if not check(is_instance_valid(actor),code):continue
		var key:String=current_scene.room_at(actor.global_position)
		var threshold:=current_scene.get_node_or_null(key+"/Room/_Generated/Threshold")
		if not check(threshold!=null and threshold.has_node("Shipwright"),code+" ship detail "+key):continue
		var trim:=threshold.get_node("Shipwright") as MeshInstance3D
		check(trim.is_visible_in_tree() and trim.mesh.get_surface_count()==1,code+" hull")
		check(threshold.find_children("*","CollisionObject3D",true,false).is_empty(),code+" physics")
		await create_timer(.44).timeout
		var row:={"id":code,"room":key,"triangles":trim.mesh.surface_get_array_index_len(0)/3}
		if DisplayServer.get_name()!="headless" and code in STOPS:
			await shot(code,.866)
			var result:Dictionary=audit._step(root,[[trim]])
			row.pixels=result.count
			if code in ["ssa_1f_r4_back","ssa_2f_r4_back","ssa_b1f_in","ssa_b1f_r3_back"]:
				check(result.count>500,code+" cabin mouldings")
			if "reverse" in args:result.missing.save_webp(out.path_join(code+"-plain.webp"),true,.965)
		report.append(row)
		print("CABIN ",row)
	check(report.size()==stops.size(),"all ship destinations")
	var file:=FileAccess.open(out.path_join("ship.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t")+"\n")
	file.close()
	print("VOYAGE stops=",report.size()," errors=",errors)
	await _end()
