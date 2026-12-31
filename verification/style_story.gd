extends "live_activities.gd"
## The actual story player, serialized via its GameState, and the real wrist
## on all four outfits. Only test JSON in the designated scratch folder is read.
var style:Script
var look:Control

func _enter(index:int,tap:=false)->bool:
	var watch:=await _dial()
	if not watch:return false
	if index==1:await shot("watch")
	if tap:await point(watch,Vector2(1122,529))
	else:await key(KEY_U)
	await create_timer(.78).timeout
	look=get_first_node_in_group("field_outfit")
	if not check(is_instance_valid(look),"open wardrobe "+str(index)):return false
	check(not visitor.controls_enabled and game.menu_open,"modal "+str(index))
	if index!=look.selected:
		if tap:await point(look,Vector2(901,211+96*index))
		else:
			for n in 3:
				if look.selected==index:break
				await key(KEY_DOWN)
	await shot(style.KEYS[index],.82)
	check(look.selected==index and look._available(),"ready "+str(index))
	check(get_nodes_in_group("expedition_kit").size()==1,"single field kit")
	return true

func _proof(index:int)->void:
	var id:String=style.KEYS[index]
	check(style.current()==index,"outfit "+id)
	check(visitor._model_visual._motion.get_child(0).scene_file_path.ends_with(style.FILES[index]+".glb"),"equipped "+id)
	check(is_instance_valid(visitor.get_node("FieldKit")._pose),"equipped skeleton")
	var watch:=await _dial()
	if not watch:return
	await shot("wrist-"+id)
	audit.scan("wrist_"+id,watch,true)
	check(audit.made.has("sleeve_"+id),"sleeve "+id)
	await key(KEY_I)
	await create_timer(.92).timeout
	check(is_instance_valid(visitor) and visitor.controls_enabled and not game.menu_open,"wrist return")

func _run()->void:
	_boot()
	style=load("res://scripts/coast/travel_style.gd")
	var spec:Dictionary=game.CHECKPOINTS.route19_surf.duplicate(true)
	spec.party=[["Eevee",32],["Squirtle",36]]
	game._apply_checkpoint(spec)
	game.flags.erase(style.FLAG)
	await motion.go_to(WORLD,"start",true,.1)
	_time()
	visitor=game.get_player()
	await create_timer(3.).timeout
	await _arrival("pallet_town")
	if not game.is_out(0):await game.send_out(0,visitor.global_position+Vector3.RIGHT*1.06)
	await shot("field",1.3)
	var party:Array=game.party.duplicate()
	var pet:Node=game.companions.get(0)
	check(is_instance_valid(pet),"active follower")
	var sex:String=game.state.player_gender
	var hero:String=game.state.player_name
	var original:Vector3=visitor.global_position
	var initial:int=style.current()
	await _proof(initial)
	for i in [1,2,3,0,2]:
		if not await _enter(i,i==3):break
		var key_name:String=style.KEYS[i]
		if args.has("portraits"):
			await key(KEY_F)
			await shot("close-"+key_name,.89)
			look.stage.get_texture().get_image().save_png(out.path_join(key_name+".png"))
		if i==1:
			await key(KEY_Z)
			await shot("wave",.45)
			await key(KEY_R)
			await key(KEY_R)
			await shot("reverse")
			await key(KEY_ESCAPE)
			await create_timer(.85).timeout
			check(has_group("raised_watch") and initial==style.current() and not game.flags.has(style.FLAG),"cancel preserved outfit")
			if not await _enter(i,true):break
		if i==3:await point(look,look.GO)
		else:await key(KEY_ENTER)
		await shot("out-"+key_name,.92)
		if not check(not has_group("field_outfit") and visitor.controls_enabled and not game.menu_open,"confirmed "+key_name):break
		check(game.get_player()==visitor and original.is_equal_approx(visitor.global_position),"same hero and position")
		check(game.companions.get(0)==pet and party==game.party and game.state.player_gender==sex and game.state.player_name==hero,"retained party & identity")
		check(get_nodes_in_group("expedition_kit").size()==1 and visitor.sprite.get_child_count()>0,"replaced kit")
		check(game.flags.has(style.FLAG)==(i!=initial),"only save nondefault")
		await _proof(i)
		if args.has("short"):break
	var selected:int=style.current()
	await motion.go_to(BASE+"pallet_town_interiors.tscn","player_house",true,.1,true)
	visitor=game.get_player()
	await shot("home",1.36)
	check(visitor._model_visual._motion.get_child(0).scene_file_path.ends_with(style.FILES[selected]+".glb"),"after warp")
	var save_file:=out.path_join(".roundtrip")
	var stream:=FileAccess.open(save_file,FileAccess.WRITE)
	stream.store_string(JSON.stringify(game.state.to_dict()))
	stream.close()
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(save_file))
	DirAccess.remove_absolute(save_file)
	game.state.reset_new_game()
	game.state.from_dict(data)
	await motion.go_to(WORLD,"start",true,.15,true)
	visitor=game.get_player()
	await shot("restore",2.5)
	check(visitor._model_visual._motion.get_child(0).scene_file_path.ends_with(style.FILES[selected]+".glb"),"after save round trip")
	check(style.current()==selected and game.state.player_gender==sex and game.state.player_name==hero and game.party.size()==party.size(),"restored player")
	check(not game.flags.has("aipro_preview_trainer") and not has_group("travel_book"),"no preview flags")
	await _end()
