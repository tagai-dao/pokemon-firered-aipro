extends SceneTree
## Render a tour in the normal streamed world. Use -- old before changing the assets.
const TOWNS:={"pallet":"pallet_town","viridian":"viridian_city","pewter":"pewter_city","cerulean":"cerulean_city","vermilion":"vermilion_city","lavender":"lavender_town","celadon_city":"celadon_city","saffron_city":"saffron_city","fuchsia":"fuchsia_city","cinnabar":"cinnabar_island"}
var game:Node
var clock_node:Node
var player:Node3D
var rig:Node3D
var args:PackedStringArray
var out:String
var errors:=0
var entrances := 0
var outside := 0
var types := {}
var covered := {}

func _initialize() -> void:
	preload("compact.gd").configure(root)
	call_deferred("_run")

func check(ok:bool,label:String)->void:
	if not ok:
		push_error(label)
		errors+=1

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
	seed(1703)
	var keep:=load("res://scenes/world/overworld.tscn")
	for checkpoint in TOWNS:
		if not args.has(checkpoint) and not args.has("all"):continue
		await game.start_checkpoint(checkpoint)
		player=game.get_player()
		rig=game.get_camera_rig()
		_time(true)
		await create_timer(2.49).timeout
		print("COAST_TOWN ",checkpoint," ",player.global_position," ",game.event_zone(player))
		if args.has("streets"):
			await _shot(checkpoint,player.global_position)
		var zone:String=TOWNS[checkpoint]
		var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/"+zone+".json"))
		var streamer := get_first_node_in_group("zone_streamer")
		if not streamer.loaded.has(zone):
			check(false,"missing "+zone+" in "+checkpoint)
			continue
		var level: Node = streamer.loaded[zone]
		if not args.has("old"):
			check(game.event_zone(player)==zone,"checkpoint did not reach "+zone)
		var doors: Dictionary = {}
		for facade in get_nodes_in_group("coast_entrances"):
			if not level.is_ancestor_of(facade): continue
			var lot := String(facade._address)
			var nameplate := String(facade.landmark)
			var area := level.get_node_or_null("Doors/Door_"+lot) as Area3D
			var key: String = checkpoint + "/" + lot
			check(is_instance_valid(area) and area==facade._door,key+" has correct door")
			if not area:continue
			doors[lot]=facade
			var delta: Vector3 = area.global_position-facade.global_position
			check(Vector2(delta.x,delta.z).length()<.72,key+" aligned "+str(delta))
			check(area.target_scene!="" and area.target_spawn!="" and ResourceLoader.exists(area.target_scene),key+" target")
			check(not facade._leaf_e==facade._leaf_w and facade._leaf_e!=null and facade._leaf_w!=null,key+" split leaves")
			check(facade._width*absf(facade.global_basis.get_scale().x)>.317,key+" entry width")
			check(facade.get_parent().get_parent().has_meta("wall_bounds"),key+" collision")
			var paint:ShaderMaterial=facade._tint
			check(paint and paint.shader!=null and facade._leaf_e.material_override==paint and facade._leaf_w.material_override==paint,key+" painted doors")
			if not facade._joinery:
				check(paint.shader==facade.HOUSE and paint.get_shader_parameter("ink") is Texture2D and paint.get_shader_parameter("detail") is Texture2D,key+" facade paint and relief")
			if facade._unit>0:
				check(facade.get_parent().get_parent().has_meta("coast_label"),key+" name sign")
				check(facade.find_child("Exhibit",true,false)!=null,key+" unique display")
			if lot=="fc_safari_gate":
				var rear:=level.get_node_or_null("Doors/Door_fc_safari_gate_back") as Node3D
				check(facade._rear_gate.global_position.distance_to(rear.global_position)<.35 and facade._rear_door==rear,"safari return aligned")
				if args.has("gate"):
					await _shot("safari_rear",rear.global_position+Vector3(0.,.06,-1.272),180.,-2.)
					check(facade._rear_time>.985 and facade._time<.1,"rear open with front shut")
					check(game.event_zone(player)=="safari_zone","rear faces the park")
			var f: Vector3=facade.global_basis.get_scale()
			print("PORTAL ",key," ", nameplate," @ ",area.global_position," scale=",f," delta=",delta," open=",area.can_open())
			entrances+=1
			types[nameplate]=int(types.get(nameplate,0))+1
			covered[zone]=true
			if args.has(nameplate) and not types.has("seen_"+nameplate):
				types["seen_"+nameplate]=1
				var origin: Vector3=area.global_position+Vector3.UP*.075
				await _shot(nameplate+"_front",origin+Vector3(-.8,0,4.84),-8.,-8.)
				await _shot(nameplate+"_near",origin+Vector3(0,0,.959),0.,-1.)
				await _shot(nameplate+"_far",origin+Vector3(-5.,0.,10.6),-23.,-19.)
		for b in data.buildings:
			if not b.has("door"): continue
			if not doors.has(b.id):
				outside+=1
				print("LEGACY ",checkpoint,"/",b.id," ",b.model)
				var kind: String = load("res://scripts/coast/districts.gd").facades(zone,b)
				check(not zone in load("res://scripts/coast/districts.gd").EAST or kind=="",checkpoint+"/"+b.id+" expected "+kind)
		if args.has("doors") or args.has("streets"):
			for b in data.buildings:
				var source:String=String(b.model).get_file()
				if not b.has("door") or (not args.has("doors") and ((source.begins_with("block") and not b.id in ["mansion","shop_1_toys"]) or source.begins_with("house") or source=="pokecenter" and checkpoint!="vermilion")):continue
				var foot:Array=b.get("footprint",[b.pos[0]-2,b.pos[1]-1.75,4.,3.5])
				var entry := level.get_node_or_null("Doors/Door_"+b.id) as Node3D
				if not entry:continue
				var spot:=entry.global_position+Vector3.UP*.043
				if args.has("streets"):
					await _shot(checkpoint+"_"+b.id,spot+Vector3(0,0,4.14),.0,-4.)
				print("STREET ",checkpoint,"/",b.id," ",spot," ",foot)
		if checkpoint=="saffron_city" and args.has("lanes"):
			var shutters:=0
			for wall in get_nodes_in_group("fade_building"):
				if wall.has_meta("coast_label") and String(wall.name).begins_with("Shop"):shutters+=1
			check(shutters==91,"closed shops "+str(shutters))
			await _shot("lane_day",Vector3(493.06,.05,-279.57),8.,-5.)
			await _shot("lane_morning",Vector3(490.81,.05,-280.96),-33.,-8.)
			await _shot("lane_return",Vector3(487.51,.05,-281.52),159.,-6.)
			_time(false)
			await _shot("lane_dusk",Vector3(490.81,.05,-280.96),-33.,-8.)
		if checkpoint=="vermilion" and args.has("port"):
			await _shot("port_north",Vector3(458.5,.06,-67.3),180.,-15.)
			await _shot("port_pier",Vector3(458.5,.06,-56.3),180.,-4.)
			await _shot("port_door",Vector3(458.5,.06,-47.33),.0,-4.)
			_time(false)
			await _shot("port_night", Vector3(459.8,.06,-67.54),174.,-15.)
	keep=null
	var audio:=root.get_node_or_null("Audio")
	if audio:
		audio.stop_music(.09)
		audio.set_ambience("",.09)
	await create_timer(.45).timeout
	print("METRO_DONE failures=",errors," entrances=",entrances," other=",outside," types=",types," towns=",covered.size())
	await preload("compact.gd").settle(self)
	quit(errors)

func _time(day:bool)->void:
	clock_node.set_time(0,12 if day else 20,0)
	current_scene.get_node("TimeOfDay").apply_period("midday" if day else "night",0.)

func _shot(label:String,at:Vector3,yaw:=.0,pitch:=.0)->void:
	player.global_position=at
	player.reset_physics_interpolation()
	player.row=0 if yaw>100. else 3
	rig._user_yaw=yaw
	rig._user_pitch=pitch
	rig.snap()
	await create_timer(1.46).timeout
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	check(img.save_png(out.path_join(label+".png"))==OK,"save "+label)
	print("METRO ",label," pos=",player.global_position," calls=",int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))," vertices=",int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
