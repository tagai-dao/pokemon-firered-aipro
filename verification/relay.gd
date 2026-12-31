extends SceneTree
## godot --path project --audio-driver Dummy --fixed-fps 24 --script ../verification/relay.gd -- /tmp/relay --race-test
var game: Node
var out: String
var failed := 0
var ride: Node
var quick := false


func _initialize() -> void:
	preload("compact.gd").configure(root)
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if not ok:
		failed += 1
	print("COAST_RELAY " + ("OK " if ok else "FAIL ") + message)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() else "/tmp/relay"
	DirAccess.make_dir_recursive_absolute(out)
	quick = args.has("quick")
	game = root.get_node("Game")
	root.get_node("Debug").no_encounters = true
	seed(1703)
	var preview := load("res://scripts/aipro_preview.gd").new() as Node
	root.add_child(preview)
	await preview._run("coast")
	if args.has("en"): TranslationServer.set_locale("en")
	if not args.has("--coast-relay"):
		await create_timer(3.25).timeout
	var p: Node3D = game.get_player()
	var party: Array = game.party.duplicate()
	var form: String = party[0].species
	var start := p.global_position
	var launcher := get_first_node_in_group("wrist_launcher")
	if not args.has("--coast-relay"):
		await _key(KEY_I)
		await create_timer(1.06).timeout
		await _shot("wrist")
		await _key(KEY_R)
		await create_timer(.76).timeout
	else:
		await create_timer(.31).timeout
	ride = get_first_node_in_group("coast_race")
	_check(is_instance_valid(ride) and paused and not p.controls_enabled and game.menu_open,"separate world")
	if not is_instance_valid(ride):
		quit(2)
		return
	if args.has("--sound-test"):
		_check(ride._score.playing and ride._score.stream.loop and ride._score.bus==&"Music","separate music loop")
	for panel in get_nodes_in_group("place_name_card"):
		_check(not panel.visible, "region card cleared")
	await _shot("pick")
	await _key(KEY_RIGHT)
	_check(ride.track.team==1,"second rider")
	await create_timer(.43).timeout
	await _shot("flame")
	await _click(Vector2(831,555))
	_check(ride.track.team==2,"third rider")
	await create_timer(.45).timeout
	await _shot("leaf")
	await _key(KEY_RIGHT)
	_check(ride.track.team==0,"wrap to first")
	await _key(KEY_ENTER)
	await create_timer(1.65).timeout
	await _shot("count")
	await create_timer(1.56).timeout
	await _key(KEY_ESCAPE)
	var before: float = ride.track.distance
	await create_timer(.4).timeout
	_check(ride.mode==ride.Mode.PAUSE and ride.track.distance==before,"freeze")
	if args.has("--sound-test"):_check(ride._score.volume_linear<.263,"duck pause")
	await _shot("pause")
	await _key(KEY_ENTER)
	await _key(KEY_SPACE)
	_check(ride.mode==ride.Mode.RUN and ride.track.turbo>0.,"resume & boost")
	await _touch(Vector2(225,580),true,0)
	await create_timer(.225).timeout
	await _touch(Vector2(225,580),false,0)
	_check(ride.track.across>1.,"touch steer")
	await _shot("touch")
	await _key(KEY_ESCAPE)
	await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	_check(ride.mode==ride.Mode.START and ride.track.distance==.0,"restart")
	if quick:
		ride._count=.005
	await process_frame
	var positions: Array = [33.,166.,365.,484.,644.,805.,930.,1119.,1287.]
	var boost := false
	for tick in 4600:
		if ride.mode==ride.Mode.FINISH:break
		if not positions.is_empty() and ride.track.distance > positions[0]:
			await _shot("run"+str(int(positions.pop_front())))
		if ride.track.distance>=45. and not boost:
			boost = true
			await _key(KEY_SPACE)
		if quick and ride.mode==ride.Mode.RUN:
			ride._process(.29)
		await process_frame
	_check(ride.track.done and ride.record and ride.track.stage==2 and ride.track.stamps.size()==330,"all stages & first finish")
	await create_timer(1.).timeout
	await _shot("cross")
	await create_timer(1.62).timeout
	await _shot("score")
	if args.has("--sound-test"):_check(ride._sounds_played>=4,"sound cues in all three sections")
	await _key(KEY_R)
	_check(ride.top_time>0. and ride._old_splits.size()==330 and ride.mode==ride.Mode.START,"rematch stores personal best")
	await _key(KEY_ESCAPE)
	await _click(Vector2(640,535))
	await create_timer(.863).timeout
	_check(not paused and is_instance_valid(launcher.dial) and game.menu_open,"return to watch")
	await _key(KEY_I)
	await create_timer(.71).timeout
	_check(not game.menu_open and p.controls_enabled and p.global_position.distance_to(start)<.16,"return to field")
	_check(party==game.party and form==game.party[0].species and not load("res://scripts/state/save_game.gd").enabled,"no party or save changes")
	await _shot("field")
	print("COAST_RELAY_DONE failures=",failed)
	root.get_node("Audio").stop_music(.09)
	root.get_node("Audio").set_ambience("",.09)
	await create_timer(.976).timeout
	await preload("compact.gd").settle(self)
	quit(int(failed>0))


func _touch(at: Vector2, held: bool, id: int) -> void:
	var e := InputEventScreenTouch.new()
	e.position = at
	e.index = id
	e.pressed = held
	root.push_input(e,true)
	await process_frame
	await process_frame
func _click(point: Vector2, moves: Array = []) -> void:
	for down in [true,false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = point
		e.pressed = down
		# Test coordinates already refer to the logical viewport.
		root.push_input(e,true)
		await process_frame
		if down:
			for delta in moves:
				var drag := InputEventMouseMotion.new()
				drag.relative = delta
				point += delta
				drag.position = point
				drag.button_mask = MOUSE_BUTTON_MASK_LEFT
				root.push_input(drag,true)
				await process_frame
	await process_frame


func _key(code: Key) -> void:
	for held in [true,false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = held
		Input.parse_input_event(e)
		await process_frame


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	if im != null:
		_check(im.save_png(out.path_join(label+".png")) == OK,label+" captured")
