extends "book.gd"
## Opens the shipping menu, uses physical shortcuts and projected screen
## coordinates, then travels through the same code path as the paper page.

func drag(at:Vector2,delta:Vector2,button:=MOUSE_BUTTON_LEFT)->void:
	var start:=InputEventMouseButton.new()
	start.button_index=button
	start.position=book.position+at*book.frame_ratio
	start.pressed=true
	root.push_input(start,true)
	for j in 8:
		var move:=InputEventMouseMotion.new()
		move.position=start.position+delta*float(j+1)/8.*book.frame_ratio
		move.relative=delta/8.*book.frame_ratio
		root.push_input(move,true)
		await process_frame
	start.pressed=false
	start.position+=delta*book.frame_ratio
	root.push_input(start,true)
	await process_frame


func _run()->void:
	var args:=OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	game=root.get_node("Game")
	seed(1703)
	load("res://scripts/aipro_preview.gd").open(root,"coast")
	for i in 110:
		book=get_first_node_in_group("travel_book")
		if book:break
		await process_frame
	if not book or not book.visible:
		check(false,"book not mounted")
		quit(1)
		return
	await snap("itinerary")
	var parent:=book
	await key(KEY_G)
	book=get_first_node_in_group("coast_atlas")
	if not is_instance_valid(book):
		check(false,"atlas missing")
		quit(1)
		return
	await snap("atlas")
	print("ATLAS_BOUNDS ",book.markers)
	check(book.markers.size()==14,"all wide markers")
	for i:int in book.markers:
		var pt:Vector2=book.markers[i].get_center()
		check(book._at(pt)==book.PIN+i,"marker "+str(i))
	if book.markers.has(2):
		await point(book.markers[2].get_center())
		check(book.index==2,"cart marker")
	await key(KEY_F)
	await key(KEY_E)
	await key(KEY_RIGHT)
	check(book.hour==1 and book.actor==1 and book.board.zoom<.54,"adjacent page controls")
	await snap("detail")
	var yaw:float=book.board.bearing
	await drag(Vector2(395,298),Vector2(-290,44))
	check(absf(yaw-book.board.bearing)>1.1,"orbit")
	var where:Vector3=book.board.center
	await drag(Vector2(471,291),Vector2(106,98),MOUSE_BUTTON_RIGHT)
	check(where.distance_to(book.board.center)>.1,"pan")
	await key(KEY_H)
	await snap("turned")
	check(book.markers.is_empty(),"clean view")
	await pad(JOY_BUTTON_Y)
	await key(KEY_R)
	await point(Vector2(1182,435),true)
	await point(Vector2(1203,504),true)
	check(book.hour==2 and book.actor==2 and book.labels,"touch controls")
	await snap("dark")
	await pad(JOY_BUTTON_B)
	book=parent
	check(not has_group("coast_atlas") and parent.index==2 and book.hour==2 and book.actor==2,"transfer to book")
	await point(Vector2(352,75),true)
	book=get_first_node_in_group("coast_atlas")
	if not is_instance_valid(book):
		check(false,"touch page")
		quit(1)
		return
	await point(Vector2(1217,131))
	check(book.index==3,"next")
	await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_DPAD_DOWN)
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	await pad(JOY_BUTTON_DPAD_RIGHT)
	await pad(JOY_BUTTON_X)
	await snap("atlas-museum")
	check(book.index==6 and book.actor==3 and book.hour==0,"target with pad")
	await key(KEY_G)
	book=parent
	await pad(JOY_BUTTON_RIGHT_STICK)
	book=get_first_node_in_group("coast_atlas")
	if not is_instance_valid(book):
		check(false,"pad entry")
		quit(1)
		return
	check(book.index==6 and book.actor==3 and book.hour==0,"preserved")
	book._timer=25.1
	for j in 5:await process_frame
	check(book._idle and not book.is_processing(),"energy saving")
	await key(KEY_F)
	check(not book._idle and book.is_processing(),"wake on press")
	if not args.has("quick"):
		await point(Vector2(1121,581))
		book=parent
		if await wait_for_field("museum"):
			check(book.here==6 and book.actor==3 and game.flags.get("aipro_preview_trainer")=="elaine","correct arrival")
			await snap("arrived")
			await key(KEY_M)
			await key(KEY_G)
			book=get_first_node_in_group("coast_atlas")
			if book:
				check(book.index==6 and book.visits.has(6) and book.here==6,"stamped page")
				await snap("stamped")
				await key(KEY_ESCAPE)
			else:check(false,"atlas after arrival")
			book=parent
			await key(KEY_A)
			check(not game.menu_open and game.get_player().controls_enabled,"return to play")
	else:
		await pad(JOY_BUTTON_B)
		book=parent
	print("COAST_ATLAS_DONE failures=",errors)
	await parent.finish_preview()
	# Fixed frame stepping advances faster than this driver's mixer.
	var end:=Time.get_ticks_msec()+273
	while Time.get_ticks_msec()<end:
		OS.delay_msec(6)
		await process_frame
	quit(errors)
