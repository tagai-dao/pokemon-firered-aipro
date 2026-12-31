extends "live_activities.gd"
## Use a fresh directory for all slots. Match a user's input from the
## configured boot scene to the first night, including both name fields.
var front:Control
var seen:={}
var debug:Node
var save:Script
var strip:RefCounted

func _button(action:String)->void:
	for positive in [true,false]:
		var event:=InputEventAction.new()
		event.action=action
		event.pressed=positive
		Input.parse_input_event(event)
		await process_frame
	await process_frame

func _plate(label:String,seconds:=.39)->void:
	if seen.has(label):return
	seen[label]=true
	if strip:strip.mark(label)
	await shot(label,seconds)

func _run()->void:
	out=args[0]
	save=load("res://scripts/state/save_game.gd")
	var scratch:=out.path_join("blank")
	DirAccess.make_dir_recursive_absolute(scratch)
	save.path=scratch.path_join("profile.json")
	save.legacy_path=""
	save._platform_done=true
	save.enabled=false
	if not check(save.slot_path(0).begins_with(scratch) and not save.has_file_slot(0),"fresh isolated slots"):
		quit(3)
		return
	game=root.get_node("Game")
	debug=root.get_node("Debug")
	debug.auto_dialog=false
	debug.fps_on=false
	debug.recording=true
	TranslationServer.set_locale("en" if "english" in args else "zh_CN")
	var entry:=String(ProjectSettings.get_setting("application/run/main_scene"))
	# The offscreen runner initially owns a blank scene. Enter the same
	# production boot path verified by local_imports.gd, even for WebGL.
	if OS.has_feature("web") and entry=="res://verification/blank.tscn":
		entry="res://scenes/front/boot.tscn"
	print("STORY_BOOT ",entry)
	check(change_scene_to_file(entry)==OK,"boot")
	for i in 800:
		await process_frame
		if is_instance_valid(current_scene) and current_scene.get("_title"):
			front=current_scene
			break
	if not check(front!=null and not has_group("travel_book"),"boot real title"):
		quit(3)
		return
	if front.state==0:
		await _plate("splash",.98)
		await key(KEY_SPACE)
	for i in 3200:
		if front.state==1 and not is_instance_valid(front._prewarm):break
		await process_frame
	if "movie" in args:
		strip=preload("render_strip.gd").new()
		strip.begin(root,out)
	await _plate("title",2.49)
	await _button("pk_ok")
	await _plate("slots",.82)
	if not check(front.state==2 and front._menu.visible,"local slot menu"):
		quit(4)
		return
	await _button("pk_ok")
	for i in 240:
		if front.state==4 and is_instance_valid(front._oak):break
		await process_frame
	if not check(front.state==4,"new game"):
		quit(5)
		return
	if args.has("studio"):check(is_instance_valid(front._oak._studio),"studio active")
	await _plate("welcome",1.55)
	if "skip" in args:await _button("pk_back")
	for i in 490:
		if not is_instance_valid(front) or front.state!=4 or not front._oak:break
		var welcome:Control=front._oak
		if is_instance_valid(front._gender_pick):
			await _plate("choose",.91)
			if "female" in args:
				await _button("pk_right")
				await _plate("alternate",.77)
			await _button("pk_ok")
		elif is_instance_valid(front._name_entry):
			var rival:bool=welcome._blue.modulate.a>.1
			await _plate("rival" if rival else "name",.52)
			await _button("pk_start")
			await _button("pk_ok")
		elif welcome._box.visible:
			if welcome._blue.modulate.a>.45:await _plate("introduce",1.17)
			elif welcome._mon_out and seen.has("rival"):await _plate("final",1.25)
			elif welcome._mon_out:await _plate("partner",.81)
			if i%3==1:await _button("pk_ok")
		elif welcome._mon_out and not seen.has("choose") and not seen.has("arrival"):
			await _plate("arrival",.157)
		await process_frame
	print("INTRO ",seen.keys()," ",game.state.player_gender)
	if not "skip" in args:
		for id in ["choose","name","rival","introduce","final"]:check(seen.has(id),"played "+id)
		if args.has("female"):check(game.state.is_green(),"picked second character")
	for i in 540:
		await process_frame
		if not is_instance_valid(front) and is_instance_valid(game.get_player()):break
	if not check(is_instance_valid(game.get_player()),"entered new game"):
		quit(6)
		return
	await _plate("night",2.4)
	for i in 182:
		if game.get_player().controls_enabled and not game.is_busy():break
		if i%5==0:await _button("pk_ok")
		await process_frame
	await _plate("control",2.26)
	check(not has_group("travel_book") and not game.flags.has("aipro_preview_trainer"),"real field")
	print("FIRST field ",game.event_zone(game.get_player())," slot ",save.slot," input ",game.get_player().controls_enabled)
	save.enabled=false
	if strip:check(strip.finish(),"movie")
	await _end()
