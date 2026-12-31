extends "live_activities.gd"
## Dynamic subjects. Test inside the client cameras with ordinary controls.
var Path:Script
var rig:Node3D

func _run()->void:
	_boot()
	Path=load("res://scripts/coast/headland.gd")
	var spec:Dictionary=game.CHECKPOINTS.route19_surf.duplicate(true)
	spec.party=[["Dragonite",54],["Squirtle",36]]
	spec.flags.append("volcano_badge")
	game._apply_checkpoint(spec)
	if args.has("pack"):
		await motion.go_to(WORLD,"start",true,.106,true)
		await setup("pallet_town")
		await _pack()
	if args.has("loft"):
		await motion.go_to(BASE+"pallet_town_interiors.tscn","bedroom",true,.12,true)
		await setup("bedroom")
		await document("bedroom",current_scene,["loft","bedroll","canteen"])
	if args.has("coast") or args.has("race") or args.has("floral"):
		await motion.go_to(WORLD,"cape_gate",true,.106,true)
		await setup("windward_cape")
		if args.has("coast") or args.has("floral"):await _hike()
		if args.has("race"):await _round()
	if args.has("ocean"):
		await motion.go_to(WORLD,"r21_isle",true,.106,true)
		await setup("route_21")
		await _flight()
	await _end()

func setup(place:String)->void:
	_time()
	visitor=game.get_player()
	rig=game.get_camera_rig()
	await create_timer(2.8).timeout
	await _arrival(place)

func document(label:String,scope:Node,only:Array,delay:=.17)->void:
	if delay>0:await create_timer(delay).timeout
	await RenderingServer.frame_post_draw
	if not check(is_instance_valid(scope),"scope "+label):return
	audit.pose={"actor":str(visitor.global_position),"zone":game.event_zone(visitor),"heading":rig.field_heading(),"pitch":rig._user_pitch,"zoom":rig._user_zoom}
	audit.scan(label,scope,true,PackedStringArray(only))

func look(from:Vector3,at:Vector3,zoom:float,tilt:=.0)->void:
	visitor.global_position=from
	visitor.velocity=Vector3.ZERO
	motion.reset_interp(visitor)
	var eye:Vector3=from-at
	rig._user_yaw=wrapf(rad_to_deg(atan2(eye.x,eye.z))-rig._yaw_off,-180.,180.)
	rig._user_pitch=clampf(tilt,-23.,43.)
	rig._user_zoom=zoom
	rig.snap()

# At the house door a bottle can be smaller than 70 pixels. Walk outside
# and circle the same back pack at the player's closest wheel setting.
func _pack()->void:
	var kit:=visitor.get_node_or_null("FieldKit")
	if not check(is_instance_valid(kit) and is_instance_valid(kit._flask) and is_instance_valid(kit._bedroll),"kit anchors"):return
	var needed:=["bedroll","canteen","tidewatch"]
	get_tree_hud(false)
	for yaw:float in [163.,-164.,134.,-132.,39.,-48.,87.,-89.,0.]:
		rig._user_yaw=yaw
		rig._user_pitch=-6.3
		rig._user_zoom=-1.25
		rig.snap()
		await document("pallet_town",visitor,needed,.74)
		needed=needed.filter(func(id):return not audit.made.has(id))
		if needed.is_empty():break
	get_tree_hud(true)
	check(audit.made.has("canteen") and audit.made.has("bedroll"),"bottle and bedroll on backpack")

func _hike()->void:
	var cape:=get_first_node_in_group("coast_cape")
	get_tree_hud(false)
	for species in (3 if args.has("all_wings") else 1):
		await _butterfly(cape,species)
	if not args.has("floral"):await _flock(cape)
	get_tree_hud(true)

func _butterfly(cape:Node,species:int)->void:
	var label:="butterfly_"+str(species)
	for i in range(species, cape._insects.size(), 3):
		if audit.made.has(label):break
		var near:Node3D=cape._insects[i]
		var location:Vector3=near.get_meta("perch")
		var road:Vector3=Path.road(location.x-.79)
		look(road,location,-1.179,1.4)
		rig._user_yaw=wrapf(rig._user_yaw+18.,-180.,180.)
		rig.snap()
		await document("butterfly_path",cape,["butterfly_0","butterfly_1","butterfly_2"],.39)
		for n in 4:
			if audit.made.has(label):break
			await document("butterfly_path",cape,[label],.187)
		await shot("perch"+str(i),.02)

func _flock(cape:Node)->void:
	for x:float in [65.,77.,94.,106.,53.,88.]:
		if audit.made.has("flight_feathers") and audit.made.has("skylark"):break
		var road:Vector3=Path.road(x)
		var best:=INF
		var chosen:Node3D
		for bird:Node3D in cape._birds:
			var gap:Vector3=bird.global_position-road
			var angle:=rad_to_deg(asin(gap.y/gap.length()))
			var loss:=absf(angle-19.)+.28*gap.length()
			if loss<best:
				best=loss
				chosen=bird
		look(road,chosen.global_position,-1.1,-22.99)
		await document("cape_summit",cape,["skylark","flight_feathers"],.344)
		await shot("flock"+str(int(x)),.02)

func get_tree_hud(active:bool)->void:
	if not active:_silent()
	else:game.get_hud().show()

func _round()->void:
	await create_timer(1.).timeout
	if not await _dial():return
	await key(KEY_C)
	await create_timer(1.31).timeout
	var room:=get_first_node_in_group("coast_garden")
	if not check(is_instance_valid(room),"garden"):return
	for turn:Vector2 in [Vector2(.46,.61),Vector2(.79,-.2),Vector2(.53,.49),Vector2(.27,-.44)]:
		room.court.orbit(turn)
		room.court.dolly(1.26)
		await document("garden_pond",room,["garden_koi"],1.17)
		if audit.made.has("garden_koi"):break
	await shot("fish",.03)
	await key(KEY_ESCAPE)
	await create_timer(1.16).timeout
	if not await _dial():return
	await key(KEY_R)
	await create_timer(1.02).timeout
	var race:=get_first_node_in_group("coast_race")
	if not check(is_instance_valid(race),"relay"):return
	await key(KEY_ENTER)
	for metres:int in [68,93,130,187,277,354,399,425,547,655,693,760,819,929,1076]:
		var needed:=["course_barrier","course_buoy","moon_bridge","oriole","signal_tower"].filter(func(key):return not audit.made.has(key))
		if needed.is_empty():break
		for n in 306:
			if race.track.distance>=float(metres):break
			await process_frame
		print("RACE_M ",race.track.distance)
		await document("regatta_"+str(metres),race,needed,.0)
	race.close()
	await create_timer(1.41).timeout
	if has_group("raised_watch"):await key(KEY_I)
	await create_timer(.9).timeout
	check(not paused and not game.menu_open and visitor.controls_enabled,"left race")

func _flight()->void:
	var sea:=get_first_node_in_group("coast_offing")
	if not check(is_instance_valid(sea),"offshore scenery"):return
	if not check(visitor.mount_up(0),"mount"):return
	await create_timer(1.72).timeout
	check(visitor.mount.air,"flying")
	get_tree_hud(false)
	for angle in [-109.,-131.,-76.,-57.,58.,81.,110.,129.]:
		rig._user_yaw=angle
		rig._user_pitch=-7.9
		rig._user_zoom=1.
		rig.snap()
		await document("route_21_flight",sea,["outer_town","outer_keep","outer_junk","outer_pines"],.65)
		await shot("fly"+str(int(angle)),.01)
		if audit.made.has("outer_town") and audit.made.has("outer_keep") and audit.made.has("outer_junk") and audit.made.has("outer_pines"):break
	get_tree_hud(true)
