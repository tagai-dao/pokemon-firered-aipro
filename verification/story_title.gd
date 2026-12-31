extends "book.gd"
## Use a new sandbox for the slot picker. Never load, create, edit or select a
## real save file. This test deliberately stops before accepting a slot.
func snap(label: String)->void:
	if DisplayServer.get_name()=="headless":
		# The title hand-off is native only. Exercise the same controls and
		# assert real scene state below without waiting for a presentation.
		await create_timer(.55).timeout
		print("NATIVE_TITLE_STATE ",label)
		return
	await super(label)

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var save:=load("res://scripts/state/save_game.gd")
	save.path=out.path_join("standalone-test.json")
	save.legacy_path=""
	save._platform_done=true
	save.enabled=false
	game=root.get_node("Game")
	var dbg:=root.get_node("Debug")
	var entry:=load("res://scripts/aipro_preview.gd")
	var defaults:=[dbg.no_trainers,dbg.no_encounters,game.state.player_gender,game.party.size(),game.flags.duplicate(true),Engine.max_fps,OS.low_processor_usage_mode,root.disable_3d]
	check(entry.requested()=="coast","launcher")
	check(change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))==OK,"boot")
	for i in 230:
		await process_frame
		book=get_first_node_in_group("travel_book")
		if book and book.visible:break
	check(is_instance_valid(book) and book._has_story(),"start page")
	if not book:
		quit(1)
		return
	await snap("front")
	await key(KEY_E)
	check(not game.flags.has("aipro_preview_trainer"),"pending avatar is a draft")
	check(book._target(Vector2(1092,77))==43,"story button")
	if "touch" in args:
		await point(Vector2(1090,72),true)
	elif "pad" in args:
		await pad(JOY_BUTTON_Y)
	else:
		await key(KEY_T)
	for i in 290:
		await process_frame
		if is_instance_valid(current_scene) and current_scene.get("_title") and not is_instance_valid(book):break
	var front:=current_scene
	check(is_instance_valid(front) and front.get("_title")!=null,"original frontend")
	if not front or not front.get("_title"):
		quit(2)
		return
	check(not has_group("travel_book") and entry.requested()=="","preview cleared")
	check(defaults==[dbg.no_trainers,dbg.no_encounters,game.state.player_gender,game.party.size(),game.flags,Engine.max_fps,OS.low_processor_usage_mode,root.disable_3d],"intact story defaults")
	check(not dbg.fps_on,"hide frame statistics")
	var lang:=ConfigFile.new()
	var loaded:=lang.load(load("res://scripts/local_language.gd").SAVE_PATH)
	var locale:=str(lang.get_value("language","locale","zh_CN")) if loaded==OK else "zh_CN"
	check(TranslationServer.get_locale()==locale,"language")
	if front.state==0:await key(KEY_SPACE)
	for i in 360:
		if front.state==1:break
		await process_frame
	check(front.state==1,"title")
	for i in 2400:
		if not is_instance_valid(front._prewarm):break
		await process_frame
	check(not is_instance_valid(front._prewarm),"resources ready")
	await create_timer(2.43).timeout
	await snap("title")
	var accept:=InputEventAction.new()
	accept.action="pk_ok"
	await send(accept)
	await create_timer(.61).timeout
	check(front.state==2 and front._menu.visible,"original slot picker")
	await snap("slots")
	check(not save.enabled and not FileAccess.file_exists(save.path),"no writes")
	await preload("compact.gd").settle(self)
	print("COAST_TITLE_DONE failures=",errors)
	quit(errors)
