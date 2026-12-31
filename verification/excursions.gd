extends "book.gd"
## Check the actual book + atlas and visit every native spawn. Nothing is
## written to a party, achievement, or storage file on disk.
var trip_total:=0
var source:Script
var options:PackedStringArray

func _run()->void:
	options=OS.get_cmdline_user_args()
	out=options[0]
	DirAccess.make_dir_recursive_absolute(out)
	game=root.get_node("Game")
	source=load("res://scripts/coast/itinerary.gd")
	seed(1703)
	load("res://scripts/aipro_preview.gd").open(root,"coast")
	for i in 150:
		book=get_first_node_in_group("travel_book")
		if book:break
		await process_frame
	if not book:
		check(false,"mount book")
		quit(1)
		return
	var entries:Array=source.Trails.LIST
	var base:int=source.FIELD_START
	var total:int=entries.size()
	check(base==source.STOPS.size() and total==32,"list sizes")
	var ids:={}
	for k in total:
		var id:String=entries[k][0]
		check(not ids.has(id) and source.Trails.PIN_DATA.has(id),"pin "+id)
		check(ResourceLoader.exists(source.card_path(base+k)),"image "+id)
		ids[id]=true
	await snap("itinerary")
	await key(KEY_N)
	check(book.index==base and book._first()==base and book._photo,"key to field")
	await snap("excursions")
	await point(Vector2(170,129.5+37.*10.),true)
	check(book.index==base+10,"touch entry")
	await pad(JOY_BUTTON_BACK)
	check(book.index==0,"back to original")
	await point(Vector2(257,77))
	check(book.index==base+10,"last leaf retained")
	for i in 11:await key(KEY_UP)
	check(book.index==base+total-1 and book._first()==base+total-14,"scroll to bottom")
	await snap("last")
	await key(KEY_DOWN)
	await key(KEY_G)
	var parent:=book
	book=get_first_node_in_group("coast_atlas")
	if not book:
		check(false,"field map")
		quit(1)
		return
	await snap("excursion-map")
	check(book.board.points.size()==32 and book.index==0 and book._wild,"map set")
	for i:int in book.markers:
		var pt:Vector2=book.markers[i].get_center()
		check(book._at(pt)==book.PIN+i,"pin "+str(i))
	await key(KEY_N)
	check(not book._wild and book.board.points.size()==14,"return to coast")
	await point(Vector2(1012,47),true)
	check(book._wild and book.board.points.size()==32,"flip to trails")
	await key(KEY_F)
	await snap("excursion-detail")
	await key(KEY_E)
	await key(KEY_E)
	await key(KEY_E)
	await key(KEY_G)
	book=parent
	check(book.index==base and book.actor==3 and not has_group("coast_atlas"),"return with character")
	var to_visit:Array=[]
	for k in total:
		if "all" in options or entries[k][0] in options:to_visit.append(k)
	if to_visit.is_empty():to_visit=[0,3,4]
	var original:RefCounted
	for k:int in to_visit:
		var id:String=entries[k][0]
		if not book.visible:
			await key(KEY_M)
			check(book.visible,"reopen")
		if not book.visible:break
		var pick:=k+base
		if book.index!=pick:
			while book.index!=pick:
				await key(KEY_DOWN)
				if not book.visible or book._loading:break
		var via_map:=trip_total==0
		if via_map:await key(KEY_G)
		print("TRAIL_LOAD ",id," slot=",pick)
		await key(KEY_S)
		if not await wait_for_field(id):break
		trip_total+=1
		var player:Node3D=game.get_player()
		var marker:Vector3=player.global_position
		var marine:bool=id in source.Trails.SEA
		var riding:=String(game.party[0].species)=="Lapras"
		if not original:original=book._before_guest if marine else game.party[0]
		check(book.here==pick and book.index==pick and marker.y>-.77,"place "+id)
		check(riding==marine and game.flags.get("soul_badge",false)==marine,"crew "+id)
		if not marine:check(game.party[0]==original,"returned "+id)
		check(player.controls_enabled and not game.is_busy() and game.is_out(0),"field controls "+id)
		if "pics" in options or k<5:await snap("walk-"+id)
		print("TRAIL_OK ",id," ",game.event_zone(player)," ",marker," crew=",game.party[0].species)
		if id=="rt_19":
			# Use the public ride action, not a forced mount, after turning.
			player.face_toward(game.companions[0].global_position)
			for f in 3:await physics_frame
			Input.action_press("ride")
			await physics_frame
			await physics_frame
			Input.action_release("ride")
			await create_timer(.31).timeout
			check(player.riding_slot()==0,"ride key")
			if player.riding_slot()==0:
				player.debug_move=Vector2.DOWN
				for f in 141:
					await create_timer(.05).timeout
					if player.global_position.z>165.:break
				player.debug_move=Vector2.ZERO
				check(player.mount and player.mount.water_contact(),"ride through shallows")
				await snap("surfing")
	if not book.visible:await key(KEY_M)
	check(trip_total==to_visit.size(),"all arrivals "+str(trip_total))
	if book.visible:
		await key(KEY_N)
		check(book.index==0,"home section")
		await key(KEY_S)
		if await wait_for_field("home"):
			check(original==game.party[0] and not game.flags.get("soul_badge",false),"party restored")
			check(book._stamp.size()==trip_total+1,"stamps")
			await key(KEY_M)
			await key(KEY_G)
			var atlas:=get_first_node_in_group("coast_atlas")
			if atlas:
				check(atlas.visits.size()==1 and atlas.here==0,"coast marks")
				await key(KEY_N)
				check(atlas.visits.size()==trip_total and atlas.here==-1,"trail marks")
				await key(KEY_G)
			else:check(false,"stamp map")
	print("COAST_TRAILS_DONE arrivals=",trip_total," failures=",errors)
	await book.finish_preview()
	var end:=Time.get_ticks_msec()+274
	while Time.get_ticks_msec()<end:
		OS.delay_msec(6)
		await process_frame
	quit(errors)
