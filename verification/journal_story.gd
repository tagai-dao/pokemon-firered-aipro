extends "live_activities.gd"
## Read standard collection flags through the real wrist and walk each
## shortcut back to the same map. Autosave and profile times are disabled.
var journal:Control
var owner:Node
var start:=Vector3.ZERO
var flags_before:={}
var crew:=[]
var balance:=0

func _open(mode:int)->bool:
	var watch:=await _dial()
	if not is_instance_valid(watch):return false
	if mode==0:
		await shot("journal-wrist",.48)
		await key(KEY_M)
	elif mode==1:await point(watch,Vector2(153,590))
	else:
		for down in [true,false]:
			var press:=InputEventJoypadButton.new()
			press.pressed=down
			press.button_index=JOY_BUTTON_LEFT_STICK
			root.push_input(press,true)
			await process_frame
	await create_timer(.84).timeout
	journal=get_first_node_in_group("field_journal")
	return check(is_instance_valid(journal) and not has_group("raised_watch") and game.menu_open,"journal "+str(mode))

func _unchanged()->void:
	for key_name:String in game.flags:
		if key_name.begins_with("coast_") or key_name.begins_with("cape_"):
			check(game.flags.get(key_name)==flags_before.get(key_name),"no grants to "+key_name)
	check(game.state.money==balance and game.party==crew,"no rewards")
	check(visitor.global_position.distance_to(start)<.21 and visitor==game.get_player(),"same map and player")

func _shortcut(label:String,group:String)->bool:
	await key(KEY_ENTER)
	await shot(label,1.86)
	if not check(has_group(group),"open "+group):return false
	if group=="coast_garden" and args.has("postcard"):
		var stage:SubViewport=get_first_node_in_group(group)._world
		var image:=stage.get_texture().get_image()
		image.resize(696,392,Image.INTERPOLATE_LANCZOS)
		check(image.save_webp(out.path_join("bloom.webp"),false,.94)==OK,"garden card")
	await key(KEY_ESCAPE)
	await create_timer(1.8).timeout
	_unchanged()
	return check(has_group("raised_watch"),"returned from "+label)

func _run()->void:
	_boot()
	var spec:Dictionary=game.CHECKPOINTS.route19_surf.duplicate(true)
	spec.party=[["Eevee",32],["Squirtle",36]]
	game._apply_checkpoint(spec)
	await motion.go_to(WORLD,"start",true,.1)
	_time()
	visitor=game.get_player()
	await create_timer(2.83).timeout
	await _arrival("pallet_town")
	owner=get_first_node_in_group("wrist_launcher")
	start=visitor.global_position
	crew=game.party.duplicate()
	balance=game.state.money
	flags_before=game.flags.duplicate(true)
	if not await _open(0):
		await _end()
		return
	check(journal.total==0,"empty")
	await shot("journal-empty")
	await key(KEY_ESCAPE)
	await create_timer(1.48).timeout
	_unchanged()
	var keys:Array=journal_marks()
	for k in [0,1,3,4,6,8,9,10,14,18,19,23,24]:game.flags[keys[k]]=true
	game.flags["coast_juice_star_1"]=true
	flags_before=game.flags.duplicate(true)
	if not await _open(1):
		await _end()
		return
	check(journal.total==13 and journal.chapter==0 and journal.row==2,"read partial marks")
	await shot("journal-cape",.34)
	await key(KEY_RIGHT)
	check(journal.chapter==1,"select juice")
	await shot("journal-juice",.4)
	await point(journal,journal._tab(2))
	check(journal.chapter==2 and journal._products.size()==18,"shop art")
	await point(journal,journal._line(6))
	check(journal.row==6,"workshop pick")
	await shot("journal-craft",.39)
	for step in 18:
		check(journal._earned(2,journal.row)==bool(game.flags.get("coast_workshop_%02d"%(journal.row+1),false)),"shop "+str(journal.row))
		await key(KEY_DOWN)
	_unchanged()
	if not await _shortcut("journal-photo","field_camera"):
		await _end()
		return
	if not await _open(2):
		await _end()
		return
	check(journal.chapter==2,"remember last page")
	await key(KEY_RIGHT)
	await point(journal,journal._line(1))
	await shot("journal-port",.33)
	if not await _shortcut("journal-court","coast_garden"):
		await _end()
		return
	if not await _open(1):
		await _end()
		return
	await key(KEY_RIGHT)
	check(journal.best==[0.,0.,0.],"private test has no records")
	await shot("journal-relay",.39)
	if not await _shortcut("journal-relay-home","coast_race"):
		await _end()
		return
	for k in keys:game.flags[k]=true
	flags_before=game.flags.duplicate(true)
	if not await _open(1):
		await _end()
		return
	check(journal.total==26,"all stamps")
	await point(journal,journal._tab(2))
	await shot("journal-full",.35)
	TranslationServer.set_locale("en")
	journal.fit()
	await shot("journal-en",.38)
	await point(journal,journal.BACK)
	await create_timer(1.28).timeout
	if has_group("raised_watch"):await key(KEY_I)
	await create_timer(.92).timeout
	_unchanged()
	check(not game.menu_open and not paused and visitor.controls_enabled,"return to field")
	print("JOURNAL ",keys.size()," entries, 5 pages, 3 shortcuts")
	await _end()

func journal_marks()->Array:
	var keys:Array=load("res://scripts/coast/seal.gd").MARKS.duplicate()
	for i in 3:keys.append("coast_juice_"+str(i))
	for i in range(1,19):keys.append("coast_workshop_%02d"%i)
	keys.append_array(["coast_pilot","coast_garden"])
	return keys
