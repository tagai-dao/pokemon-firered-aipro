extends "metro.gd"
## The same water, badges and ledges a player uses, with no save or story writes.
var guide:Script
const BEACHES:={"route_19":"r19_start","route_20":"r20_roger","route_21":"r21_isle"}
var totals:=Vector3i.ZERO

func _run()->void:
	args=OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	TranslationServer.set_locale("zh_CN")
	game=root.get_node("Game")
	load("res://scripts/state/save_game.gd").enabled=false
	var dbg:=root.get_node("Debug")
	dbg.no_encounters=true
	dbg.no_trainers=true
	dbg.fps_on=false
	dbg.recording=true
	seed(1703)
	var motion:=root.get_node("Transitions")
	guide=load("res://scripts/coast/itinerary.gd")
	var keep:=load(guide.WORLD)
	guide.select_avatar(3)
	game._apply_checkpoint(game.CHECKPOINTS.route19_surf)
	for id:String in BEACHES:
		await motion.go_to(guide.WORLD,BEACHES[id],true,.093)
		await create_timer(.72).timeout
		player=game.get_player()
		rig=game.get_camera_rig()
		game.get_hud().set_overworld_hud_visible(false)
		for card in get_nodes_in_group("place_name_card"):
			card.elapsed=-1.
			card.pending_id=""
			card.hide()
		var zone:Node=get_first_node_in_group("zone_streamer").loaded.get(id)
		check(is_instance_valid(zone),"zone "+id)
		if not zone:continue
		var group:=zone.get_node_or_null("World/_Generated/Props")
		if not group:
			push_error("Missing props "+id)
			errors+=1
			continue
		var counts:Vector3i=group.get_meta("coast_tide",Vector3i.ZERO)
		var spec:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/"+id+".json"))
		var beams:=group.find_child("WaterGold",true,false) as MultiMeshInstance3D
		check(beams and beams.multimesh.instance_count==counts.z,id+" water reflections")
		var foam:=group.get_node_or_null("foam") as MultiMeshInstance3D
		var sources:Array=spec.props.filter(func(p):return p.get("water_decor",false) and not p.has("collide"))
		var offing:=get_first_node_in_group("coast_offing")
		check(get_nodes_in_group("coast_offing").size()==1 and offing and offing.get_child_count()==39,id+" single offshore layer")
		check(counts.x==sources.size() and counts.y>0 and counts.z>0,id+" distribution")
		check(foam and foam.multimesh.instance_count==counts.x,id+" wakes")
		if foam and foam.multimesh.instance_count==sources.size():
			for i in sources.size():
				var row:Dictionary=sources[i]
				var pos:=Vector3(row.pos[0],float(row.foam_y)+.019,row.pos[1])
				var live:=foam.multimesh.get_instance_transform(i).origin
				check(pos.distance_to(live)<.002,id+" drift #"+str(i))
		totals+=counts
		print("LAGOON ",id," ",counts," / ",sources.size())
		if id=="route_19":await _ride()
		else:
			await _picture(id+"-day",178.,-3.5,2.26,0)
			await _picture(id+"-night",178.,-3.5,2.26,2)
			await _picture(id+"-dusk",92.,-4.8,2.53,1)
		game.get_hud().set_overworld_hud_visible(true)
	check(totals.x==493 and totals.y==39 and totals.z==14,"total "+str(totals))
	for kind in ["AudioStreamPlayer","AudioStreamPlayer2D","AudioStreamPlayer3D"]:
		for node in root.find_children("*",kind,true,false):node.stop()
	root.get_node("Audio").stop_music(.05)
	root.get_node("Audio").set_ambience("",.05)
	await create_timer(.49).timeout
	keep=null
	print("COAST_LAGOON_DONE ",totals," failures=",errors)
	await preload("compact.gd").settle(self)
	quit(errors)

func _picture(id:String,yaw:float,pitch:float,zoom:float,phase:int)->void:
	guide.set_hour(phase)
	rig._user_yaw=yaw
	rig._user_pitch=pitch
	rig._user_zoom=zoom
	rig.snap()
	await create_timer(.39).timeout
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(out.path_join(id+".png"))==OK,id+" render")

func _ride()->void:
	await _picture("01-shore",165.,-7.8,2.36,0)
	var baseline:int=player.collision_mask
	check(player.mount_up(0),"boarding")
	player.debug_move=Vector2.DOWN
	var wake_seen:=false
	for j in 120:
		await create_timer(.05).timeout
		if player.mount and player.mount.water_contact():
			var wake:=player.mount.get_node_or_null("SurfWake") as MultiMeshInstance3D
			if wake and wake.multimesh.visible_instance_count>=3:wake_seen=true
			if wake_seen and player.global_position.z>166.:break
	player.debug_move=Vector2.ZERO
	print("RIDE at ",player.global_position," wake ",wake_seen)
	check(wake_seen and player.riding_slot()==0 and player.mount.uses_model(),"surf at sea")
	await _picture("02-ride",154.,-1.87,2.09,0)
	var lamp:=player.mount.gear.find_child("SaddleLamp",true,false) as OmniLight3D
	check(lamp and not lamp.is_visible_in_tree(),"lamp off during day")
	await _picture("02-ferry",258.,-9.8,-.684,0)
	await _picture("02-cliffs",227.,-11.1,.69,1)
	await _picture("03-moon",213.,-1.5,2.42,2)
	check(lamp and lamp.is_visible_in_tree() and lamp.light_energy>.6,"lamp lit at night")
	await _picture("03-night",58.,-6.4,-.61,2)
	await _picture("03-light",256.,-9.89,-.382,2)
	await _picture("04-west",-34.,-7.,2.27,0)
	player.debug_move=Vector2.UP
	for j in 104:
		await create_timer(.05).timeout
		if player.global_position.z<158.44:break
	player.debug_move=Vector2.ZERO
	await create_timer(.29).timeout
	print("RETURN at ",player.global_position)
	check(player.mount and player.shore_hop_reach(player.global_position,player.nearest_dry(player.global_position.x,player.global_position.z)),"shore in reach")
	player.dismount()
	await create_timer(.82).timeout
	check(player.global_position.z<157.99 and player._ground_at(player.global_position.x,player.global_position.z) and not player.hopping,"landfall")
	check(player.riding_slot()==-1 and player.mount==null and player.collision_mask==baseline,"land dismount")
	await _picture("05-land",13.,-4.7,2.74,1)
