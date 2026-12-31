extends "blocks.gd"
## Walk through real Area3D entries. No scene calls between the measured
## street step and target interior check, including the reverse passage.
const TESTS:={
	"stall":["indigo_plateau","ip_plaza","battle_gear",false],
	"cottage":["route_25","r25_cottage","sea_cottage",false],
	"rest":["safari_zone","sz_rest_center_door","sz_rest_center",false],
	"passage":["route_7","r7_grass","r7_ug_hut",false],
	"gate_w":["route_11","r11_gate","r11_gate",false],
	"gate_e":["route_11","r11_west","r11_gate",true],
	"pier":["route_12","r12_pier","r12_north_gate",true],
	"north":["route_5","r5_daycare","saffron_gate",false]}


func _run()->void:
	var args:=OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	TranslationServer.set_locale("zh_CN")
	seed(147)
	root.get_node("Debug").no_encounters=true
	root.get_node("Debug").no_trainers=true
	root.get_node("Debug").fps_on=false
	var save:=load("res://scripts/state/save_game.gd")
	save.enabled=false
	game=root.get_node("Game")
	trn=root.get_node("Transitions")
	game._apply_checkpoint(game.CHECKPOINTS.pallet)
	var tour:=load("res://scripts/coast/itinerary.gd")
	var keep:=load(tour.WORLD)
	for label:String in TESTS:
		if not args.has("all") and not args.has(label):continue
		var spec:Array=TESTS[label]
		print("WAYSTEP ",label)
		await trn.go_to(tour.WORLD,spec[1],true,.093)
		tour.set_hour(0)
		await create_timer(1.56).timeout
		var zone:Node=get_first_node_in_group("zone_streamer").loaded.get(spec[0])
		check(zone!=null,"spawn "+label)
		if not zone:continue
		var facade:Node3D
		for entry in get_nodes_in_group("coast_entrances"):
			if entry._address==spec[2] and zone.is_ancestor_of(entry):
				facade=entry
				break
		check(facade!=null,"live facade "+label)
		if not facade:continue
		var back:bool=spec[3]
		var door:Area3D=facade._rear_door if back else facade._door
		check(door and door.can_open(),"open by story rules "+label)
		if not door or not door.can_open():continue
		var scene:String=door.target_scene
		var p:Node3D=game.get_player()
		var rig:Node3D=game.get_camera_rig()
		var outward:=facade.global_basis.z.normalized()*(-1. if back else 1.)
		p.global_position=door.global_position+outward*1.304+Vector3.UP*.066
		p.velocity=Vector3.ZERO
		p.row=3 if outward.z>.7 else (0 if outward.z<-.7 else (1 if outward.x>.7 else 2))
		trn.reset_interp(p)
		rig._user_yaw=wrapf(rad_to_deg(atan2(outward.x,outward.z)),-180.,180.)
		rig._user_pitch=-4.
		rig.snap()
		await create_timer(1.08).timeout
		await shot(label+"_out")
		check((facade._rear_time>.91 and facade._time<.08) if back else (facade._time>.91 and facade._rear_time<.08),"leaf selection "+label)
		await move("move_up",1.25)
		check(current_scene.scene_file_path==scene,label+" threshold to "+current_scene.scene_file_path)
		if current_scene.scene_file_path==scene:
			await shot(label+"_in")
			check(is_instance_valid(game.get_player()) and not trn.busy(),label+" arrival")
		check(not save.enabled,label+" no save")
	for kind in ["AudioStreamPlayer","AudioStreamPlayer3D"]:
		for node in root.find_children("*",kind,true,false):node.stop()
	root.get_node("Audio").stop_music(.071)
	root.get_node("Audio").set_ambience("",.071)
	await create_timer(.66).timeout
	keep=null
	print("COAST_WAYWALK_DONE failures=",errors)
	await preload("compact.gd").settle(self)
	quit(errors)
