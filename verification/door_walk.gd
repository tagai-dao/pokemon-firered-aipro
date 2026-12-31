extends SceneTree
## Cross a live Area3D from the street, capture the adjoining room, then walk
## back through its return trigger. No save actions, menu scripts or story flags.
var game: Node
var trn: Node
var folder := ""
var failed := 0
var base := "res://scenes/interiors/pallet_town_interiors.tscn"

func _initialize() -> void:
	preload("compact.gd").configure(root)
	call_deferred("_run")


func _verify(yes: bool, what: String) -> void:
	if not yes:
		failed += 1
	print("COAST_PORTAL ", "OK " if yes else "FAIL ",what)


func _run() -> void:
	var _room_bundle := load(base)
	var _portal_bundle := load("res://scenes/door.tscn")
	var args := OS.get_cmdline_user_args()
	folder = args[0] if args.size() else "/tmp/door-walk"
	DirAccess.make_dir_recursive_absolute(folder)
	TranslationServer.set_locale("zh_CN")
	seed(1703)
	load("res://scripts/state/save_game.gd").enabled = false
	game = root.get_node("Game")
	trn = root.get_node("Transitions")
	var dbg := root.get_node("Debug")
	dbg.auto_test_party = false
	dbg.no_trainers = true
	dbg.no_encounters = true
	dbg.fps_on = false
	if args.has("onlyrooms"):
		var save = load("res://scripts/state/save_game.gd")
		save.enabled = false
		game._apply_checkpoint(game.CHECKPOINTS["pallet"])
		if args.has("starter"):
			game._apply_checkpoint({"party":[],"unset_flags":["starter_chosen","rival_battle_done","rival_battle_won","starter_squirtle","starter_bulbasaur","starter_charmander","rival_starter"]})
			root.get_node("Clock").set_time(0,12,0)
			await trn.go_to(base,"lab",true)
			await create_timer(.88).timeout
			await _choice()
			print("COAST_STORY_DONE failures=",failed)
			await _finish()
			return
		root.get_node("Clock").set_time(0,12,0)
		var routes := {"observatory":"lab","qing":"player_house","song":"rival_house","bedroom":"bedroom"}
		for key in routes:
			if args.size()>2 and not args.has(key):
				continue
			await trn.go_to(base,routes[key],true)
			await create_timer(1.08).timeout
			_verify(has_group("coast_room"),"Blender scene active")
			await _shot(key+"_entry")
			if key=="observatory":
				await _lab()
			elif key=="qing":
				await _shot("qing_den",Vector3(39.93,.021,1.65))
				await _shot("side_stair",Vector3(43.61,.01,.927))
			elif key=="bedroom":
				await _shot("bedside",Vector3(-1.,.023,.26))
				await _shot("desk",Vector3(-4.2,.023,-1.043))
				root.get_node("Clock").set_time(0,22,0)
				await create_timer(.58).timeout
				await _shot("bedroom_dark")
		print("COAST_ROOMS_DONE failures=",failed)
		await _finish()
		return
	await game.start_checkpoint("pallet")
	root.get_node("Clock").set_time(0,12,0)
	current_scene.get_node("TimeOfDay").apply_period("midday",0.)
	await create_timer(2.7).timeout
	var route := {"observatory":"lab","qing":"player_house","song":"rival_house"}
	for key in route:
		if args.size()>1 and not args.has(key):
			continue
		var door: Node3D
		for entry in get_nodes_in_group("coast_entrances"):
			if entry.landmark == key and entry.global_position.z > -10.:
				door = entry
				break
		_verify(is_instance_valid(door),key+" appeared")
		if not door:
			continue
		var anchor := door.global_position
		var player: Node3D = game.get_player()
		player.global_position = anchor + Vector3(0,.025,2.61)
		player.row = 3
		player.reset_physics_interpolation()
		game.get_camera_rig().snap()
		await create_timer(.72).timeout
		await _shot(key+"_street")
		await _move("move_up",2.3)
		var entered := current_scene.scene_file_path == base
		_verify(entered,key+" crossed the original portal")
		if not entered:
			continue
		player = game.get_player()
		_verify(player.controls_enabled,key+" can move indoors")
		await _shot(key+"_entry")
		var from := player.global_position
		if key=="observatory":
			await _lab()
		elif key=="qing":
			await _shot(key+"_den",Vector3(39.93,.021,1.65))
			await _shot("side_stair",Vector3(43.61,.01,.927))
		player.global_position = from
		player.reset_physics_interpolation()
		game.get_camera_rig().snap()
		await create_timer(.55).timeout
		await _move("move_down",2.3)
		var back := current_scene.scene_file_path.ends_with("overworld.tscn")
		_verify(back,key+" can walk back out")
		if not back:
			break
		var new_pos: Vector3 = game.get_player().global_position
		_verify(new_pos.distance_to(anchor)<3.8 and game.get_player().controls_enabled,key+" emerged at original entrance")
		await _shot(key+"_return")
	if args.has("bedroom"):
		await trn.go_to(base,"bedroom",true)
		await _shot("bedroom")
		await _shot("bedside",Vector3(-1.,.023,.26))
	print("COAST_PORTAL_DONE failures=",failed)
	await _finish()


func _finish() -> void:
	for kind in ["AudioStreamPlayer","AudioStreamPlayer2D","AudioStreamPlayer3D"]:
		for node in root.find_children("*",kind,true,false):node.stop()
	await create_timer(.24,true,false,true).timeout
	await preload("compact.gd").settle(self)
	quit(int(failed>0))


func _move(action: String, cap: float) -> void:
	Input.action_press(action)
	var tick := Engine.get_physics_frames()
	while not trn.busy() and Engine.get_physics_frames()-tick < cap*Engine.physics_ticks_per_second:
		await physics_frame
	Input.action_release(action)
	var until := Engine.get_process_frames()+2400
	while trn.busy() and Engine.get_process_frames()<until:
		await process_frame
	await create_timer(.78).timeout


func _shot(label: String, at:=Vector3.INF) -> void:
	var p := game.get_player() as Node3D
	if at.is_finite():
		p.global_position = at
		p.reset_physics_interpolation()
		game.get_camera_rig().snap()
		await create_timer(.87).timeout
	await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	if shot:
		shot.save_png(folder.path_join(label+".png"))
	print("COAST_ROOM ",label," ",p.global_position," ",current_scene.name," calls ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))


func _lab() -> void:
	var player: Node3D = game.get_player()
	await _shot("observatory_study",Vector3(120,.022,.45))
	await _shot("observatory_upper",Vector3(120,.022,-3.7))
	await _shot("observatory_shelf",Vector3(123.2,.023,-.88))
	await _shot("first_step",Vector3(114.55,.024,4.14))
	await _move("move_up",3.49)
	await _shot("mezzanine")
	_verify(player.global_position.y>3.1,"ascended stair on foot")
	await _shot("tank",Vector3(117.97,3.26,-3.429))
	await _shot("islands",Vector3(122.42,3.28,-3.712))
	await _shot("landing",Vector3(114.55,3.27,-3.218))
	await _move("move_down",2.63)
	await _shot("downstairs")
	_verify(player.global_position.y<.12,"descended stair on foot")


func _choice() -> void:
	var target := "Squirtle"
	var player: Node3D = game.get_player()
	player.row = 3
	for i in 3:
		var species := String(["Bulbasaur","Charmander","Squirtle"][i])
		var ball := current_scene.find_child("Starter_"+species,true,false) as Node3D
		_verify(is_instance_valid(ball),"story socket "+species)
		if not ball:
			return
		await _shot("pedestal"+str(i),ball.global_position+Vector3(0.,-.659,1.418))
		var focus: Node3D = player.focus_target()
		print("COAST_FOCUS ",player.global_position," ",focus)
		_verify(focus==ball,"can focus "+species)
	if player.focus_target()!=current_scene.find_child("Starter_"+target,true,false):
		return
	var dbg := root.get_node("Debug")
	dbg.auto_dialog = true
	var chosen: Node3D = player.focus_target()
	chosen.interact(player)
	await create_timer(.51).timeout
	await _shot("first_choice")
	var end := Time.get_ticks_msec()+26000
	while Time.get_ticks_msec()<end and (game.is_busy() or not game.flags.has("rival_starter")):
		await process_frame
	_verify(game.flags.get("starter_chosen",false) and game.party.size()==1,"one starter acquired")
	_verify(not game.party.is_empty() and game.party[0].species==target,"correct partner")
	_verify(game.flags.get("rival_starter","")=="Bulbasaur","rival received counter")
	_verify(not game.is_busy() and player.controls_enabled,"story relinquished controls")
	await _shot("first_partner")
