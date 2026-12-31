extends "live_activities.gd"
## Only the full relay reaches the water and flight legs.
func _run()->void:
	_boot()
	var spec:Dictionary=game.CHECKPOINTS.route19_surf.duplicate(true)
	spec.party=[["Lapras",54],["Squirtle",36]]
	game._apply_checkpoint(spec)
	var name:="route_23" if not args.has("east") else "route_3"
	await motion.go_to(WORLD,ROADS[name],true,.086)
	_time(16)
	visitor=game.get_player()
	await _arrival(name)
	await shot(name,2.86)
	var zone:Node=get_first_node_in_group("zone_streamer").loaded[name]
	var groups:=zone.find_children("Windbreak","Node3D",true,false)
	for group in groups:
		var count:=0
		for i in group._current.size():
			if group._conifer[i]:
				count+=1
				var active:bool=group._current[i]==0
				check(active==group._originals[i].visible,"same tree never visible at two distances")
		print("PINETREES ",count," middle=",group._groups[1].visible_instance_count," far=",group._groups[3].visible_instance_count)
	prove(name,zone,PackedStringArray(["fir_0","fir_1","fir_2"]))
	check(audit.made.has("fir_2"),"far pine")
	if args.has("race"):
		if not await _dial():
			await _end()
			return
		await key(KEY_R)
		await shot("gate",.79)
		var race:=get_first_node_in_group("coast_race")
		if check(is_instance_valid(race),"race"):
			await key(KEY_ENTER)
			for mark:float in [560.,924.]:
				for frame in 1390:
					if race.track.distance>mark:break
					await process_frame
				print("RACE_M ",race.track.distance)
				check(race.track.distance>mark,"race "+str(mark))
				var key_name:="skimmer" if mark<700. else "kite_wings"
				await shot("leg-"+key_name,.18)
				prove("regatta_"+str(int(mark)),race,PackedStringArray([key_name]))
				check(audit.made.has(key_name),key_name)
			race.close()
			await create_timer(1.3).timeout
			if has_group("raised_watch"):await key(KEY_I)
			await create_timer(.86).timeout
			check(not paused and not game.menu_open and visitor.controls_enabled,"back to the pass")
	await _end()
