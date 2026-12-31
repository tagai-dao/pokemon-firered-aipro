extends "live_activities.gd"
## Render portraits with the same VS stage used in a local trainer battle.
## Rotate the four costumes and intentionally test the two presentation modes.
var study:={}
var count:=0
var path_base:="res://assets/coast/style/"
var intro
var dress

func _run()->void:
	_boot()
	var target:=root.content_scale_size
	if "tablet" in args:target=Vector2i(960,720)
	if "phone" in args:target=Vector2i(720,1280)
	if "wide" in args:target=Vector2i(1680,720)
	root.content_scale_size=target
	intro=load("res://scripts/ui/battle_versus.gd")
	dress=load("res://scripts/coast/travel_style.gd")
	game.state.player_name="Eden"
	game.state.rival_name="Kai"
	var selected:=PackedStringArray()
	for arg in args:
		if arg.begins_with("only="):selected=arg.substr(5).split(",")
	var keys:=[]
	var cards:={}
	if "roster" in args:
		var trainers=load("res://scripts/trainers.gd")
		trainers._ensure()
		for id in trainers._defs:
			if not selected.is_empty() and not id in selected:continue
			cards[id]=trainers.versus_opts(id)
			keys.append(id)
	for name in DirAccess.get_files_at(path_base):
		if "roster" in args:break
		if not name.ends_with(".webp"):continue
		var id:=name.get_basename()
		if id in dress.KEYS or not selected.is_empty() and not id in selected:continue
		keys.append(id)
	keys.sort()
	var expected:=366 if "roster" in args else 66
	if not check(keys.size()==(expected if selected.is_empty() else selected.size()),"actor list"):
		await _end()
		return
	for id in keys:await _duel(id,cards.get(id,{}))
	var f:=FileAccess.open(out.path_join("duels.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(study,"\t"))
	f.close()
	print("DUELS ",count," / ",keys.size()," failures=",errors)
	await _end()

func _duel(id:String,raw:Dictionary={})->void:
	var v:CanvasLayer=intro.new()
	root.add_child(v)
	game.flags[dress.FLAG]=dress.KEYS[count%4]
	var label:="Kai" if id=="blue" else id.capitalize()
	if id=="blue":label="KAI"
	var spec:Dictionary=dress.duel_card({"hero":"res://assets/ui/portraits/red_battle.png",
		"foe":"res://assets/ui/portraits/blue_battle.png","foe_name":label,"hero_name":"Eden","hero_theme":"red",
		"foe_model":"field_blue" if id=="blue" else "lets_go_"+id,
		"light":("quick" in args or (not "full" in args and count%2==1))})
	var actor_key:=id
	if not raw.is_empty():
		spec=dress.duel_card(raw)
		actor_key=str(spec.get("foe_cast","")).trim_prefix("lets_go_")
	count+=1
	check(spec.get("foe_face","")==path_base+actor_key+".webp",id+" bust")
	check(spec.get("hero_face","")==path_base+dress.KEYS[dress.current()]+".webp",id+" style")
	var party:=6-((count+1)%6)
	if not raw.is_empty():
		var definition:Dictionary=load("res://scripts/trainers.gd").get_def(id)
		party=clampi(definition.get("party",[]).size(),1,6)
	await v.play(spec,1+(count%6),party)
	await process_frame
	await shot(id,0.)
	var source:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/trainer_roles_zh.json"))
	var expected:String="Kai" if actor_key=="blue" else str(source[actor_key])
	if not raw.is_empty():
		var book:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/trainer_names_zh.json"))
		expected="Kai" if actor_key=="blue" else str(book.get(spec.foe_name,""))
		check(not expected.is_empty(),id+" given name")
	var matches:=false
	for layer in v._fx:
		if not is_instance_valid(layer) or layer.get("labels")==null:continue
		matches=layer.labels.size()==2 and layer.labels[0]=="Eden" and layer.labels[1]==expected
	check(matches,id+" actual card names")
	study[id]={"pair":[],"look":dress.KEYS[dress.current()],"quick":spec.get("light",false),"name":expected,"labels":matches,
		"cast":actor_key,"party":party,"title":str(spec.get("foe_class",""))}
	for i in 2:
		var actor:Control=v._imgs[i]
		var label_id:String=dress.FILES[dress.current()] if i==0 else "lets_go_"+actor_key
		if not check(actor.get("_model")!=null and actor.portrait_ready(),label_id+" shown"):continue
		check(actor._model._motion.get_child(0).scene_file_path.ends_with(label_id+".glb"),label_id+" rig")
		check(actor._model.expression.pose==0,label_id+" gaze held during face-off")
		var viewport:SubViewport=actor._stage
		var camera:Camera3D=viewport.get_camera_3d()
		var used:=viewport.get_texture().get_image().get_used_rect()
		var hand:Node3D=actor._pose.orb
		var inset:=Rect2(Vector2(0.,0.),Vector2(viewport.size)).grow(-viewport.size.y*.054)
		var pulse:=Vector2.INF
		if is_instance_valid(hand):
			pulse=camera.unproject_position(hand.global_position)
		var s:Skeleton3D=actor._pose.get_skeleton()
		var bone:=s.find_bone("Head")
		var head:=Vector2.ZERO
		if bone>=0:head=camera.unproject_position(s.global_transform*s.get_bone_global_pose(bone).origin)
		var msg:={"head":str(head.round()),"orb":str(pulse.round()),"frame":str(viewport.size),"top":used.position.y,
			"rect":str(used),"face":label_id,"gaze":actor._model.expression.pose==0}
		study[id].pair.append(msg)
		var in_frame:=inset.has_point(pulse) and inset.has_point(head) and used.position.y>1
		check(in_frame,label_id+" head, crown and hand inside camera "+str(msg))
		msg["framed"]=in_frame
		check(used.size.y>viewport.size.y*.35,label_id+" empty silhouette")
	if "dock" in args:
		v.dock()
		await create_timer(.369).timeout
		await shot(id+"-dock",.0)
		await create_timer(.157).timeout
		await shot(id+"-badge",.0)
	if is_instance_valid(v):v.free()
	await process_frame
	print("OPPONENT ",id," ",study[id])
