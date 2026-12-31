extends SceneTree
## Exercise the live trainer definitions, including repeated classes and
## ordinary proper names that may also be words in the general glossary.

func _initialize()->void:
	call_deferred("_run")

func _run()->void:
	var game=root.get_node("Game")
	var trainers=load("res://scripts/trainers.gd")
	var dress=load("res://scripts/coast/travel_style.gd")
	var names=load("res://scripts/coast/cast_names.gd")
	TranslationServer.set_locale("zh_CN")
	game.state.player_name="RED"
	game.state.rival_name="Brock"
	trainers._ensure()
	var issues:=0
	var total:=0
	var actors:={}
	var origin=load("res://scenes/npc.tscn")
	var trainer_script=load("res://scripts/trainer.gd")
	var playfield:=Node3D.new()
	root.add_child(playfield)
	for id in trainers._defs:
		var original:Dictionary=trainers.versus_opts(id)
		var card:Dictionary=dress.duel_card(original)
		var foe:String=card.get("foe_name","")
		var model:String=card.get("foe_model","")
		var title:String=card.get("foe_class","")
		var role:String=names.local(title)
		var resolved:String=names.opponent(card,foe)
		var rig:String=card.get("foe_cast","")
		var ok:=not card.is_empty() and not rig.is_empty() and ResourceLoader.exists("res://assets/aipro_3d/%s.glb"%rig) and card.has("foe_face")
		ok=ok and not original.has("hero_cast") and card.get("hero_name","")=="RED" and not resolved.is_empty()
		if id=="brock":ok=ok and resolved=="小刚"
		if id=="rival_blue_route22":ok=ok and resolved=="Brock"
		var def:Dictionary=trainers.get_def(id)
		var title_line:String=names.speaker(trainers.display_name(id))
		ok=ok and title_line.contains(resolved) and role!=title and resolved!=foe
		var npc=origin.instantiate()
		npc.set_script(trainer_script)
		npc.trainer_id=id
		npc.sprite_sheet=load("res://assets/sprites/"+str(def.get("sprite","")))
		playfield.add_child(npc)
		if def.has("disguise_sprite"):npc._reveal()
		var rig_path:=""
		if is_instance_valid(npc._field_visual) and npc._field_visual._model_ready and npc._field_visual.visible:
			rig_path=npc._field_visual._motion.get_child(0).scene_file_path
		ok=ok and rig_path.ends_with("/"+rig+".glb")
		npc.free()
		if not ok:issues+=1
		total+=1
		actors[model]=true
		print("CARD\t",id,"\t",model,"\t",title,"\t",role,"\t",foe,"\t",resolved,"\t",title_line,"\t",rig_path.get_file(),"\t",ok)
		if total%12==0:await process_frame
	playfield.free()
	TranslationServer.set_locale("en")
	for s in ["PSYCHIC","JAMES","Eden","BROCK","HIKER"]:
		if names.local(s)!=s:issues+=1
	print("TRAINER CARDS rows=",total," models=",actors.size()," failures=",issues)
	await preload("compact.gd").settle(self)
	quit(0 if issues==0 else 1)
