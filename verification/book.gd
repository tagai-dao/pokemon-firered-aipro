extends SceneTree
## Exercise the public preview entry, including selecting a different trainer
## across scene reloads, without ever opening a save slot.
var out: String
var game: Node
var book: Control
var errors := 0

func _initialize() -> void:
	preload("compact.gd").configure(root)
	call_deferred("_run")

func check(ok: bool, what: String) -> void:
	print("BOOK ", "OK " if ok else "FAIL ", what)
	if not ok: errors += 1

func snap(label: String) -> void:
	await create_timer(.55).timeout
	# The idle page intentionally stops issuing frames. Request a single
	# presentation for screenshot tests, leaving playback idle otherwise.
	if is_instance_valid(book) and book.visible:book.queue_redraw()
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(out.path_join(label+".png")) == OK, label+" captured")

func send(event: InputEvent) -> void:
	for down in [true,false]:
		event.pressed = down
		root.push_input(event,true)
		await process_frame

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	await send(event)

func pad(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	await send(event)

func point(at: Vector2,touch:=false) -> void:
	var e
	if touch:
		e = InputEventScreenTouch.new()
	else:
		e = InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
	e.position = book.position+at*book.frame_ratio
	await send(e)

func wait_for_field(label: String, race:=false) -> bool:
	for i in 2200:
		if not book.visible and not book._loading:
			if (race and has_group("coast_race")) or (not race and book._ready_field()):
				check(not load("res://scripts/state/save_game.gd").enabled,label+" save disabled")
				check(game.party.size()==6,label+" full party")
				check(book._stamp.has(book.here),label+" visit registered")
				await create_timer(.42).timeout
				return true
		await process_frame
	check(false, label+" controls released")
	return false

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	game = root.get_node("Game")
	seed(1703)
	load("res://scripts/aipro_preview.gd").open(root,"coast")
	for i in 110:
		book=get_first_node_in_group("travel_book")
		if book: break
		await process_frame
	if not book or not book.visible:
		check(false,"book not mounted. Include --coast-book")
		quit(1)
		return
	await snap("itinerary")
	await pad(JOY_BUTTON_DPAD_UP)
	check(book.index==13,"D-pad wraps")
	await key(KEY_DOWN)
	await key(KEY_E)
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	await key(KEY_LEFT)
	check(book.actor==2 and book.index==0 and book.hour==2,"time and avatars")
	await point(Vector2(147,202))
	check(book.index==2,"mouse selects cart")
	await point(Vector2(786,579),true)
	await point(Vector2(955,579),true)
	check(book.actor==3 and book.hour==0,"touch chooses fourth avatar and noon")
	for i in 14:
		await key(KEY_DOWN)
		check(book._photo.resource_path.ends_with(".webp"), "photo "+str(book.index))
	await snap("cart_info")
	if not args.has("quick"):
		await key(KEY_ENTER)
		if not await wait_for_field("juice"):
			quit(1)
			return
		check(game.flags.get("aipro_preview_trainer")=="elaine" and is_instance_valid(game.companions.get(0)), "actor and partner")
		await snap("cart")
		game.flags["_book_check"]=true
		await key(KEY_M)
		check(book.visible and game.menu_open and not game.get_player().controls_enabled,"freeze field")
		await key(KEY_Q)
		await pad(JOY_BUTTON_B)
		check(not book.visible and not game.menu_open and game.get_player().controls_enabled,"cancel")
		await key(KEY_M)
		check(book.actor==3,"no avatar change on cancel")
		await point(Vector2(180,422),true)
		await point(Vector2(1149,575))
		await key(KEY_E)
		check(book.actor==0 and book.hour==2 and book.index==8,"port at night")
		await point(Vector2(1080,640))
		if not await wait_for_field("port"):
			quit(1)
			return
		check(game.flags.get("_book_check",false) and game.flags.get("aipro_preview_trainer")=="red","flags kept through actor change")
		check(is_instance_valid(game.companions.get(0)) and game.get_player().global_position.distance_to(Vector3(458.5,0.,-67.3))<.5,"port position and follower")
		await snap("port")
		await key(KEY_M)
		await snap("visits")
		await point(Vector2(201,124))
		await key(KEY_RIGHT)
		await pad(JOY_BUTTON_A)
		if not await wait_for_field("home"):
			quit(1)
			return
		check(book.here==0 and book._stamp.size()==3,"three different stops")
		await snap("home")
		if args.has("race"):
			await key(KEY_M)
			await point(Vector2(150,236))
			await key(KEY_S)
			if await wait_for_field("relay",true):
				await snap("relay")
				await key(KEY_ESCAPE)
				await wait_for_field("after race")
	print("COAST_BOOK_DONE failures=",errors)
	# Let preview audio and async resource requests finish before forwarding
	# the result to the headless fixture runner.
	await preload("compact.gd").settle(self)
	quit(errors)
