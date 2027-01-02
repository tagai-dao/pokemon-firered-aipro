extends SceneTree
## Native / Compatibility renderer smoke test. Does not load or create a save.
## godot --path project --script ../verification/field_kit.gd -- /tmp/field_kit watch

var game: Node
var out: String
var player: Node3D
var failed := 0

func _initialize() -> void:
	preload("compact.gd").configure(root)
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if not ok:
		failed += 1
	print("COAST_CHECK " + ("OK " if ok else "FAIL ") + message)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if not args.is_empty() else "/tmp/field_kit"
	DirAccess.make_dir_recursive_absolute(out)
	game = root.get_node("Game")
	root.get_node("Debug").no_encounters = true
	if args.has("guide"):
		var mixer:=root.get_node("Audio")
		mixer.cfg_path=out.path_join("voice_only.cfg")
		mixer._cfg=ConfigFile.new()
		mixer.set_volume("Guide",.66)
	seed(1703)
	var preview := load("res://scripts/aipro_preview.gd").new() as Node
	root.add_child(preview)
	if args.has("chase"):
		game.flags["aipro_preview_trainer"] = "chase"
	elif args.has("elaine"):
		game.state.player_gender = "green"
	# Keep the dummy renderer's texture registration on the main thread
	# while loading-screen text is drawn. The browser uses the normal path.
	var _world: PackedScene
	if DisplayServer.get_name() == "headless":
		_world = load("res://scenes/world/overworld.tscn")
	await preview._run("coast")
	player = game.get_player()
	_check(player != null and game.party.size()==6,"six party members")
	_check(not load("res://scripts/state/save_game.gd").enabled,"saves off")
	await create_timer(3.8).timeout
	var kit: Node = player.get_node("FieldKit")
	_check(kit._pose != null,"player skeleton bound")
	var launcher := get_first_node_in_group("wrist_launcher")
	_check(launcher != null,"wrist controller ready")
	_check(not game.is_busy(),"exploration active")
	await _shot("trail")
	if not args.has("fast"):
		player.row = 0
		player._update_model_visual(1.,false)
		await create_timer(.4).timeout
		await _key(KEY_Z)
		await create_timer(.41).timeout
		await _shot("call")
		await create_timer(.35).timeout
		await _shot("wave")
		await create_timer(.7).timeout
		_check(kit.wave_count == 1 and kit.replies == 1,"one wave, one answer")
		kit.raised = true
		await create_timer(.4).timeout
		await _shot("check")
		kit.raised = false
	if args.has("watch"):
		await _test_dial(launcher)
	var audio:=root.get_node("Audio")
	audio.stop_music(.09)
	audio.set_ambience("",.09)
	await create_timer(.53).timeout
	var book:=get_first_node_in_group("travel_book")
	if book:await book.finish_preview()
	print("COAST_FIELD_DONE failures=",failed)
	quit(int(failed>0))


func _test_dial(launcher: Node) -> void:
	await _key(KEY_I)
	await create_timer(1.55).timeout
	_check(is_instance_valid(launcher.dial) and game.menu_open and not player.controls_enabled,"player input paused")
	if not is_instance_valid(launcher.dial):
		return
	var panel: Control = launcher.dial
	await _shot("dial")
	if OS.get_cmdline_user_args().has("guide"):
		var cue:=get_first_node_in_group("guide_caption")
		var mixer:=root.get_node("Audio")
		var buses:={}
		for bus in ["UI","Ambience","SFX","Music"]:buses[bus]=mixer.get_volume(bus)
		_check(cue!=null and cue.key=="dial" and cue._talk.playing and cue._talk.bus==&"Guide","dial narration")
		await _key(KEY_V)
		_check(mixer.get_volume("Guide")==.0 and cue.visible and cue.modulate.a>.4,"muted, caption retained")
		var config:=ConfigFile.new()
		_check(config.load(mixer.cfg_path)==OK and config.get_value("volume","Guide",1.)==.0,"mute persisted")
		await _shot("muted")
		await _click(Vector2(1122.,574.))
		await create_timer(.413).timeout
		var lines:=get_nodes_in_group("guide_caption")
		_check(lines.size()==1 and lines[0].key=="hello" and lines[0]._talk.playing,"one greeting")
		_check(absf(mixer.get_volume("Guide")-.66)<.003,"previous level restored")
		for bus in buses:_check(is_equal_approx(buses[bus],mixer.get_volume(bus)),bus+" unaffected")
		await _shot("greeting")
	await _key(KEY_RIGHT)
	await create_timer(.65).timeout
	_check(panel.selected == 1, "carousel selected next")
	await _shot("swap")
	await _key(KEY_Z)
	await create_timer(.32).timeout
	await _shot("play")
	if OS.get_cmdline_user_args().has("menus"):
		await create_timer(.72).timeout
		var source: Control = panel
		var at: Vector2 = source._positions[source.selected]-Vector2(0,94)
		await _click(at, [Vector2(85,0),Vector2(-78,0),Vector2(80,0)])
		_check(source._play < .68 and absf(source._spin[source.selected])>.20, "drag spin and shake")
		await _click(source._tile(2))
		_check(launcher.dial==source and not source._confirm,"save is locked in preview")
		for i in [5,4,3,1,0]:
			if not is_instance_valid(launcher.dial):
				break
			var p: Vector2 = launcher.dial._tile(i)
			await _click(p)
			await create_timer(1.2).timeout
			_check(not is_instance_valid(launcher.dial) and game.menu_open and game.get_hud().pause_menu.is_open,"page %s" % i)
			await _shot("page%d"%i)
			for attempt in 3:
				if is_instance_valid(launcher.dial):
					break
				await _key(KEY_A)
				await create_timer(.93).timeout
			_check(is_instance_valid(launcher.dial),"page %s returned to watch" % i)
		if not is_instance_valid(launcher.dial):
			return
	await _key(KEY_I)
	await create_timer(.38).timeout
	_check(not is_instance_valid(launcher.dial) and not game.menu_open and player.controls_enabled, "exit to field")
	await _shot("resume")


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
