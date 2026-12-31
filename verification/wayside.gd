extends "metro.gd"
## Verify live front and back trigger placement in all 17 streamed road maps.
## This runner does not spoof achievements, issue badges or unlock doors.
const TOUR:={
	"indigo_plateau":"ip_plaza","route_25":"r25_cottage","safari_zone":"sz_rest_center_door",
	"route_5":"r5_daycare","route_6":"r6_pond","route_7":"r7_grass","route_8":"r8_mid",
	"route_2":"r2_square","route_3":"r3_fork","route_10":"r10_plaza","route_11":"r11_gate",
	"route_12":"r12_pier","route_15":"r15_terrace","route_16":"r16_top","route_18":"r18_road",
	"route_22":"r22_lake","route_23":"r23_foot"
}
var rear_count:=0
var sealed:=0


func _run()->void:
	args=OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	TranslationServer.set_locale("zh_CN")
	game=root.get_node("Game")
	clock_node=root.get_node("Clock")
	load("res://scripts/state/save_game.gd").enabled=false
	var dbg:=root.get_node("Debug")
	dbg.no_encounters=true
	dbg.no_trainers=true
	dbg.fps_on=false
	dbg.recording=true
	seed(1703)
	var motion:=root.get_node("Transitions")
	game._apply_checkpoint(game.CHECKPOINTS.pallet)
	var source:=load("res://scripts/coast/itinerary.gd")
	var keep:=load(source.WORLD)
	for district:String in TOUR:
		if not args.has("all") and not args.has(district):continue
		print("WAY_LOADING ",district)
		await motion.go_to(source.WORLD,TOUR[district],true,.091)
		await create_timer(.84).timeout
		player=game.get_player()
		rig=game.get_camera_rig()
		game.get_hud().set_overworld_hud_visible(false)
		source.set_hour(0)
		var zone:Node=get_first_node_in_group("zone_streamer").loaded.get(district)
		check(is_instance_valid(zone),"zone "+district)
		if not zone:continue
		var lots:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/"+district+".json"))
		var installed:={}
		for scene in get_nodes_in_group("coast_entrances"):
			if zone.is_ancestor_of(scene):
				installed[scene._address]=scene
		for b:Dictionary in lots.buildings:
			var addr:String=b.id
			var key:=district+"_"+addr
			check(installed.has(addr),key+" missing")
			if not installed.has(addr):continue
			var wall:Node3D=installed[addr]
			var tag:String=wall.landmark
			var first:=not types.has(tag)
			types[tag]=int(types.get(tag,0))+1
			var prop:Node3D=wall.get_parent().get_parent()
			check(prop.has_meta("wall_bounds") and prop.has_meta("wall_body"),key+" collision")
			check(wall._leaf_e!=wall._leaf_w and wall._leaf_w and wall._leaf_e,key+" leaves")
			check(wall._width*absf(wall.global_basis.get_scale().x)>.41,key+" width")
			if not b.has("door"):
				sealed+=1
				check(wall._sealed and not is_instance_valid(wall._door) and wall._time<.01,key+" message only")
				continue
			entrances+=1
			var entrance:=zone.get_node_or_null("Doors/Door_"+addr) as Area3D
			check(entrance and wall._door==entrance,key+" door")
			if not entrance:continue
			var gap:=wall.global_position.distance_to(entrance.global_position)
			var local:Vector3=wall.get_parent().to_local(entrance.global_position)
			var portal:=wall.global_basis.z.normalized()
			var bearing:=rad_to_deg(atan2(portal.x,portal.z))
			check(gap<.31,key+" offset "+str(gap))
			check(local.z>.4,key+" heading "+str(local))
			check(entrance.target_scene!="" and ResourceLoader.exists(entrance.target_scene) and entrance.target_spawn!="",key+" target")
			print("WAY_PORTAL ",key," ",tag," ",local," ",wall.scale," bearing ",bearing," ",entrance.can_open())
			if first or args.has("photos"):
				var pos:=entrance.global_position+Vector3.UP*.065
				# The fruit shop faces the train checkpoint. Stand short of
				# the turnstile there. Move only the camera further back.
				var step:=1.82 if addr=="berries" else 3.231
				rig._user_zoom=3.231-step
				await _shot(key+"_view",pos+portal*step,bearing,-10.)
				if first and args.has("twilight"):
					source.set_hour(2)
					await _shot(key+"_night",pos+portal*(step-.118),bearing,-10.)
					source.set_hour(0)
				rig._user_zoom=.0
			if first or args.has("leaves"):
				await _shot(key+"_step",entrance.global_position+portal*1.12+Vector3.UP*.079,bearing,-1.9)
				if player.global_position.distance_to(entrance.global_position)<1.443:
					check((wall._time>.85)==entrance.can_open(),key+" door permission")
			if b.has("back_door"):
				rear_count+=1
				var back:=zone.get_node_or_null("Doors/Door_"+addr+"_back") as Area3D
				check(back and wall._rear_gate and wall._rear_door==back,key+" rear")
				if back and wall._rear_gate:
					var shift:float=wall._rear_gate.global_position.distance_to(back.global_position)
					check(shift<.35,key+" rear alignment "+str(shift))
					if args.has("leaves"):
						await _shot(key+"_behind",back.global_position-portal*1.13+Vector3.UP*.065,wrapf(bearing+180.,-180.,180.),-2.)
						if player.global_position.distance_to(back.global_position)<1.444:
							check((wall._rear_time>.85)==back.can_open() and wall._time<.12,key+" rear permission")
		game.get_hud().set_overworld_hud_visible(true)
	if args.has("all"):
		check(entrances==38 and sealed==1 and rear_count==9,"38 front / 9 rear / 1 locked")
	check(not load("res://scripts/state/save_game.gd").enabled,"save disabled")
	for kind in ["AudioStreamPlayer","AudioStreamPlayer3D"]:
		for node in root.find_children("*",kind,true,false):node.stop()
	root.get_node("Audio").stop_music(.095)
	root.get_node("Audio").set_ambience("",.095)
	await create_timer(.84).timeout
	keep=null
	print("COAST_WAYSIDE_DONE doors=",entrances," back=",rear_count," locked=",sealed," types=",types," failures=",errors)
	await preload("compact.gd").settle(self)
	quit(errors)


func _shot(label:String,at:Vector3,yaw:=.0,pitch:=.0)->void:
	await super._shot(label,at,yaw,pitch)
	check(not game.get_hud().is_dialog_open(),label+" unexpected dialogue")
