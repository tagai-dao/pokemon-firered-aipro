extends SceneTree
var failures:=0
func _initialize():
	call_deferred("run")
func keycode(key:Key,pressed:bool):
	var ev:=InputEventKey.new()
	ev.physical_keycode=key
	ev.keycode=key
	ev.pressed=pressed
	Input.parse_input_event(ev)
func check(ok:bool,msg:String):
	print("OK " if ok else "FAILED ",msg)
	if not ok: failures+=1
func run():
	# Hold scene dependencies before threaded transitions on headless Godot.
	var _scene_door = load("res://scenes/door.tscn")
	var _scene_CeladonGameCorner = load("res://scenes/interiors/celadon/CeladonGameCorner.tscn")
	var _scene_celadon_interiors = load("res://scenes/interiors/celadon_interiors.tscn")
	var g=root.get_node("Game")
	await g.start_checkpoint("celadon_game_corner")
	var p=g.get_player()
	var rig=g.get_camera_rig()
	var hud=g.get_hud()
	var props=load("res://scripts/world/props.gd")
	await create_timer(1.25).timeout
	var start:Vector3=p.global_position
	print("LOGICAL VIEWPORT ",root.get_visible_rect())
	print("ENTRY ",g.event_zone(p)," pos=",start," arcade=",rig._arcade_shot," yaw=",rig.rotation_degrees.y," pitch=",rig.camera.rotation_degrees.x)
	check(g.event_zone(p)=="celadon_game_corner" and rig._arcade_shot>0.95,"active arcade camera")
	var nodes=props.faders_near(start,32)
	var stools=[]
	var machines:=0
	var registered:=0
	var room=current_scene.find_child("CeladonGameCorner",true,false)
	if room==null:
		printerr("FAILED room missing")
		quit(1)
		return
	for item in room.get_node("Props").get_children():
		if not ("model" in item):continue
		if item.model=="arcade/gambling-machine": machines+=1
		if item.model!="furniture/stoolBar":continue
		var visual=item.get_node_or_null("_gen_model")
		if visual!=null and visual.has_meta("sight_bounds") and visual in nodes:
			registered+=1
		stools.append(visual)
	print("PROPS stools=",stools.size()," registered=",registered," machines=",machines)
	check(registered==22 and registered==stools.size(),"stool registration")
	var seen:={}
	var reached:=false
	keycode(KEY_UP,true)
	for i in 80:
		await physics_frame
		for stool in stools:
			if is_instance_valid(stool) and not stool.visible:
				seen[stool.get_parent().name]=true
		if i%8==0:
			print("WALK ",i," pos=",p.global_position," prompt=",hud.interact_verb()," target=",p.focus_target())
		if hud.interact_available() and hud.interact_verb().to_lower()=="talk" and start.distance_to(p.global_position)>1.55:
			reached=true
			break
	keycode(KEY_UP,false)
	await create_timer(.22).timeout
	print("PROMPT ",hud.interact_verb()," rect=",hud.interact_prompt_rect()," actor=",p.focus_target()," pos=",p.global_position," hidden=",seen.keys()," camera=",rig._arcade_shot)
	check(reached and hud.interact_available() and hud.interact_verb().to_lower()=="talk","Talk prompt after Up")
	check(not seen.is_empty(),"foreground stool yielded on approach")
	if reached:
		keycode(KEY_S,true)
		await physics_frame
		await physics_frame
		keycode(KEY_S,false)
		await create_timer(1.1).timeout
		print("DIALOGUE talking=",g.talking," blend=",rig._dialog_shot," arcade=",rig._arcade_shot," yaw=",rig.rotation_degrees.y," pitch=",rig.camera.rotation_degrees.x)
		check(g.talking and rig._dialog_shot>0.8,"S opens dialogue camera")
		for i in 8:
			if not g.talking:break
			keycode(KEY_S,true)
			await physics_frame
			await physics_frame
			keycode(KEY_S,false)
			await create_timer(0.6).timeout
		await create_timer(0.9).timeout
		check(not g.talking and p.controls_enabled and rig._dialog_shot<0.1 and rig._arcade_shot>0.95,"dialogue exits and camera returns")
		keycode(KEY_DOWN,true)
		for j in 24:
			await physics_frame
		keycode(KEY_DOWN,false)
		await create_timer(0.5).timeout
		var d8=room.get_node("Props/SlotD8Stool/_gen_model")
		print("RETURN pos=",p.global_position," prompt=",hud.interact_verb()," stool=",d8.visible," cam=",rig._arcade_shot," dialogue=",rig._dialog_shot)
		check(d8.visible and not hud.interact_available(),"stool restored and prompt dismissed")
	print("CELADON failures=",failures)
	await preload("compact.gd").settle(self)
	quit(0 if failures==0 else 1)
