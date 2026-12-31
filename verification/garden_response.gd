extends "book.gd"
## Exercise the garden's two existing greeting paths with local engine events.
## The second viewport measures only the character drawn by the live camera.
const SHOT:=Vector2i(768,432)
const BODY_LAYER:=1<<18
var panel:Control
var court:Node3D
var plate:SubViewport
var lens:Camera3D
var count:=0
var chimes:=0
var cheers:=0
var tight:=0

func _heard(what:String,_volume:float)->void:
	if what=="chirp":chimes+=1

func _celebrated(quick:bool)->void:
	if not quick:cheers+=1

func _button(code:Key)->void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.physical_keycode=code
	event.pressed=true
	panel._input(event)

func _mask()->void:
	plate=SubViewport.new()
	plate.size=SHOT
	plate.transparent_bg=true
	plate.world_3d=court.get_world_3d()
	plate.render_target_update_mode=SubViewport.UPDATE_DISABLED
	root.add_child(plate)
	check(plate.find_world_3d()==court.get_world_3d(),"shared portrait viewport")
	lens=court.camera.duplicate() as Camera3D
	lens.environment=Environment.new()
	lens.environment.background_mode=Environment.BG_COLOR
	lens.environment.background_color=Color.TRANSPARENT
	lens.cull_mask=BODY_LAYER
	plate.add_child(lens)
	lens.make_current()

func _snap(id:int,phase:String)->Array:
	await process_frame
	lens.global_transform=court.camera.global_transform
	lens.fov=court.camera.fov
	lens.h_offset=court.camera.h_offset
	lens.v_offset=court.camera.v_offset
	lens.near=court.camera.near
	lens.far=court.camera.far
	panel._world.render_target_update_mode=SubViewport.UPDATE_ONCE
	plate.render_target_update_mode=SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var mask:=plate.get_texture().get_image()
	var box:=mask.get_used_rect()
	var margin:=mini(mini(box.position.x,box.position.y),mini(SHOT.x-box.end.x,SHOT.y-box.end.y))
	if margin<1:
		print("TIGHT ",id," ",phase," ",box)
		tight+=1
	if box.size.x<8 or box.size.y<8 or box.size==SHOT:check(false,"unseen "+str(id))
	var image:Image=panel._world.get_texture().get_image()
	if image.get_size()!=SHOT or image.save_webp(out.path_join("wave-%03d-%s.webp"%[id,phase]),true,.958)!=OK:
		check(false,"garden image "+str(id))
	return [box.position.x,box.position.y,box.end.x-1,box.end.y-1]

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	TranslationServer.set_locale("zh_CN")
	game=root.get_node("Game")
	load("res://scripts/state/save_game.gd").enabled=false
	game._apply_checkpoint(game.CHECKPOINTS.pallet)
	seed(2983)
	var dex=load("res://scripts/dex.gd")
	var factory=load("res://scripts/stats/mon.gd")
	var names:={}
	for sp in dex.all_species():
		var no:=int(dex.species(sp).get("dex_no",0))
		if no>=1 and no<=151:names[no]=String(sp)
	game.party[0]=factory.create("Pikachu",24)
	panel=load("res://scripts/coast/play_garden.gd").new()
	root.add_child(panel)
	court=panel.court
	court.change_period(0)
	court.heard.connect(_heard)
	court.celebrated.connect(_celebrated)
	court.set_process(false)
	for k in 4:await process_frame
	# Skip intermediate draws while changing the party. Capture the two
	# views on the same rendering tick as the live camera.
	panel._world.render_target_update_mode=SubViewport.UPDATE_DISABLED
	panel._world.size=SHOT
	_mask()
	check(paused and panel.present and panel._world.own_world_3d,"garden open")
	var records:=[]
	var gestures:=0
	for id in range(1,152):
		if not args.has("all") and not args.has(str(id)):continue
		game.party[0]=factory.create(names[id],24)
		court.select(0)
		for j in 180:
			if court.ready_for_play:break
			await process_frame
		if not court.ready_for_play:
			check(false,"load "+str(id))
			continue
		court.home()
		if not court.portrait:panel._command(panel.POSE)
		var fallback:bool=court.rig.expression._subject.is_empty()
		if fallback:gestures+=1
		panel._pose=-1
		panel._tag=""
		# Settle the portrait lens after changing species. Use the same pose,
		# camera fit, material and gesture logic as the interactive view.
		for j in 10:court._process(.1)
		court._orbit(2.)
		for j in 4:await process_frame
		# HERO_MASK includes the soft disc on the floor. Put only the real
		# character on a spare camera layer, leaving all original layers
		# and the shadow untouched in the color view.
		var painted:=0
		for mesh:MeshInstance3D in court.rig.find_children("*","MeshInstance3D",true,false):
			if mesh.name=="ContactShadow" or not (mesh.layers & court.HERO_MASK):continue
			mesh.layers|=BODY_LAYER
			painted+=1
		if not painted:check(false,"no body geometry "+str(id))
		var start:Vector3=court.rig.global_position
		var score:int=court.score
		var before:=await _snap(id,"start")
		if not fallback:
			for phase in [0,3,2,-1]:
				_button(KEY_V)
				check(panel._pose==phase and court.rig.expression.pose==phase,"V "+str(id))
				for mat in court.rig.expression._marks:
					check(mat.get_shader_parameter("mark_pose")==maxi(phase,0),"face "+str(id))
		var key:=KEY_V if fallback else KEY_Z
		var sounds:=chimes
		var burst:=cheers
		_button(key)
		_button(key)
		if not court.portrait or court.state!=court.State.GREET or panel._burst<=0. or chimes!=sounds+1 or cheers!=burst+1:
			check(false,"greeting or repeated input "+str(id))
		if fallback and (not "动作回应" in panel._tag or panel._pose!=-1):
			check(false,"gesture notice "+str(id))
		var max_lift:=0.
		for j in 20:
			court._process(1./24.)
			max_lift=maxf(max_lift,court.rig.global_position.y-start.y)
		var at:Vector3=court.rig.global_position
		var point:Vector2=court.camera.unproject_position(at)
		var pixels:float=court.camera.unproject_position(start).y-point.y
		if max_lift<.04 or at.y-start.y<.99*max_lift or pixels<=1. or not court.rig.is_visible_in_tree():
			check(false,"jump "+str(id))
		var jump:=await _snap(id,"jump")
		for j in 18:court._process(1./24.)
		var drift:float=court.rig.global_position.distance_to(start)
		if drift>.0001 or court.state!=court.State.READY or court.score!=score:check(false,"rest "+str(id))
		# Calling again now must be accepted. Reset the ball for the next party.
		_button(KEY_Z)
		if court.state!=court.State.GREET or chimes!=sounds+2 or cheers!=burst+2:check(false,"repeat "+str(id))
		court.reset_ball()
		records.append({"n":id,"name":names[id],"action":"V" if fallback else "Z","start":before,
			"jump":jump,"height":max_lift,"pixels":pixels,"rest":drift,"sounds":chimes-sounds,"bursts":cheers-burst})
		count+=1
		print("RESPONSE ",id," ",names[id]," key=",records.back().action," lift=",max_lift," pixels=",pixels," rest=",drift)
	if args.has("all"):check(count==151 and gestures==0,"coverage")
	var journal:=FileAccess.open(out.path_join("garden-responses.json"),FileAccess.WRITE)
	journal.store_string(JSON.stringify(records)+"\n")
	journal.close()
	plate.queue_free()
	panel.close()
	for j in 18:await process_frame
	check(not paused and not load("res://scripts/state/save_game.gd").enabled,"unpaused without saving")
	print("GARDEN_RESPONSE_DONE count=",count," gestures=",gestures," tight=",tight," errors=",errors)
	quit(1 if errors else 0)
