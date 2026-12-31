extends "book.gd"
## Test story travel eligibility without accessing actual saves. The full
## path also walks in from the map app on the wrist and returns to play.
var menu:Control
var messages:=[]
var launcher:Node
var args:PackedStringArray


func key(k:Key)->void:
	for down in [true,false]:
		var e:=InputEventKey.new()
		e.keycode=k
		e.physical_keycode=k
		e.pressed=down
		Input.parse_input_event(e)
		await process_frame
	await process_frame


func _run()->void:
	args=OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	game=root.get_node("Game")
	var audio:=root.get_node("Audio")
	load("res://scripts/state/save_game.gd").enabled=false
	TranslationServer.set_locale("en" if args.has("en") else "zh_CN")
	var dbg:=root.get_node("Debug")
	dbg.no_encounters=true
	dbg.no_trainers=true
	dbg.fps_on=false
	seed(104)
	if args.has("quick"):
		var layer:=CanvasLayer.new()
		root.add_child(layer)
		menu=load("res://scripts/ui/town_map_panel.gd").new()
		layer.add_child(menu)
		menu.open(["pallet_town","pewter_city","celadon_city"],"route_1")
		menu.travel_requested.connect(func(p):messages.append(p.id))
		await create_timer(.69).timeout
	else:
		var preview:Node=load("res://scripts/aipro_preview.gd").new()
		root.add_child(preview)
		await preview._run("coast")
		await create_timer(2.88).timeout
		launcher=get_first_node_in_group("wrist_launcher")
		await key(KEY_I)
		await create_timer(1.1).timeout
		if not is_instance_valid(launcher.dial):
			check(false,"watch")
			quit(1)
			return
		book=launcher.dial
		await point(book._tile(4))
		await create_timer(.81).timeout
		menu=game.get_hud().pause_menu._map
	if not is_instance_valid(menu) or not menu.visible:
		check(false,"flat map")
		quit(1)
		return
	book=menu
	await snap("town-map")
	var old_clock:String=root.get_node("Clock").period()
	var old_marks:Dictionary=menu.visited.duplicate(true)
	await key(KEY_G)
	book=get_first_node_in_group("coast_atlas")
	if not is_instance_valid(book):
		check(false,"relief map exists")
		quit(1)
		return
	check(book.entries.size()==43 and book._zones==11 and book._pins.size()==43,"43 entries and 11 towns")
	var covered:=0
	var direct:=0
	var pics:=0
	for i in book.entries.size():
		if book.GEO.has(book.entries[i].id):covered+=1
		if book._at(book._pins[i])==book.PIN+i:direct+=1
		book._select(i)
		if book._photo:pics+=1
	print("COVERED ",covered," DIRECT ",direct," PHOTOS ",pics)
	check(covered==43 and direct==43,"every entry has a distinct pin")
	if not args.has("draft"):check(pics==43,"every place has a card")
	await key(KEY_W)
	check(book.here==(14 if args.has("quick") else 0) and book.index==book.here,"locate")
	await key(KEY_R)
	await snap("relief")
	await key(KEY_LEFT)
	await key(KEY_LEFT)
	await key(KEY_R)
	book._select(menu.find("victory_road"))
	await key(KEY_S)
	await snap("pass")
	check(not menu._confirm_card.visible and book.visible and book.board.zoom<.54,"no travel from landmark")
	book._select(menu.find("indigo_plateau"))
	await key(KEY_ENTER)
	await snap("highlands")
	check(not menu._confirm_card.visible and book.visible,"unvisited town blocked")
	await key(KEY_E)
	check(book.index==0,"cycle visited")
	await pad(JOY_BUTTON_B)
	check(not has_group("coast_atlas") and menu.visible and menu.index==0,"returns to paper view")
	check(old_marks==menu.visited and old_clock==root.get_node("Clock").period(),"no clock or progress changes")
	book=menu
	var click:=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	click.position=menu._atlas_rect().get_center()
	await send(click)
	book=get_first_node_in_group("coast_atlas")
	if not is_instance_valid(book):
		check(false,"atlas via mouse")
		quit(1)
		return
	if args.has("quick"):
		await key(KEY_E)
		check(book.index==2,"next available town")
		await key(KEY_S)
		book=menu
		await snap("confirm")
		check(menu._confirm_card.visible and messages.is_empty(),"travel waits for confirmation")
		await key(KEY_A)
		check(not menu._confirm_card.visible and messages.is_empty(),"cancel")
		await pad(JOY_BUTTON_RIGHT_STICK)
		if has_group("coast_atlas"):
			await pad(JOY_BUTTON_A)
			check(menu._confirm_card.visible and messages.is_empty(),"pad asks too")
			await key(KEY_S)
			check(messages==["pewter_city"],"one verified request")
		else:check(false,"controller map")
	else:
		await key(KEY_A)
		book=menu
		await key(KEY_A)
		await create_timer(1.1).timeout
		check(is_instance_valid(launcher.dial),"watch restored")
		await key(KEY_I)
		await create_timer(.7).timeout
		check(not game.menu_open and game.get_player().controls_enabled,"field restored")
	for kind in ["AudioStreamPlayer","AudioStreamPlayer3D"]:
		for node in root.find_children("*",kind,true,false):node.stop()
	audio.stop_music(.052)
	audio.set_ambience("",.052)
	await create_timer(.486).timeout
	var end:=Time.get_ticks_msec()+273
	while Time.get_ticks_msec()<end:
		OS.delay_msec(6)
		await process_frame
	print("COAST_STORY_MAP_DONE failures=",errors)
	quit(errors)
