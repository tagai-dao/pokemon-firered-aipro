extends SceneTree
## Normal scene loads (no aipro_preview, no travel book). Test-only cameras
## are fitted to the existing nodes, without spawning stand-in models.
const WORLD:="res://scenes/world/overworld.tscn"
const ROADS:=preload("wayside.gd").TOUR
const TOWNS:=preload("metro.gd").TOWNS
const COAST:={"windward_cape":"cape_gate","route_21":"r21_isle","route_19":"r19_start","route_20":"r20_entrance","route_1":"r1_south","route_4":"r4_camp","route_10":"r10_plaza","viridian_forest":"vf_mid"}
const BASE:="res://scenes/interiors/"
var args := OS.get_cmdline_user_args()
var game:Node
var motion:Node
var out:String
var errors:=0
var keep:PackedScene
var scene_assets:Dictionary={}
var audit:=preload("in_scene.gd").new()

func _initialize()->void:
	preload("compact.gd").configure(root)
	call_deferred("_run")

func check(ok:bool,label:String)->bool:
	if not ok:
		errors+=1
		push_error("LIVE "+label)
	return ok

func _silent()->void:
	game.get_hud().hide()
	for card in get_nodes_in_group("place_name_card"):
		card.elapsed=-1.
		card.pending_id=""
		card.hide()

func _boot()->void:
	out=args[0]
	root.content_scale_size=Vector2i(960,540) if not args.has("hd") else Vector2i(1280,720)
	game=root.get_node("Game")
	motion=root.get_node("Transitions")
	TranslationServer.set_locale("zh_CN")
	load("res://scripts/state/save_game.gd").enabled=false
	var dbg:=root.get_node("Debug")
	dbg.no_encounters=true
	dbg.no_trainers=true
	dbg.auto_test_party=false
	dbg.fps_on=false
	dbg.recording=true
	seed(1703)
	keep=load(WORLD)
	audit.setup(self,out)
	game._apply_checkpoint(game.CHECKPOINTS.pallet)

func _time(hour:=12)->void:
	root.get_node("Clock").set_time(0,hour,0)

func _run()->void:
	_boot()
	if args.has("towns") or args.has("all"):
		for entry:String in TOWNS:
			if not _want(TOWNS[entry]):continue
			print("TRIP ",entry)
			await game.start_checkpoint(entry)
			await _outside(TOWNS[entry])
	for region in ["coast","roads"]:
		if not (args.has(region) or args.has("all")):continue
		var locations:=COAST if region=="coast" else ROADS
		for place:String in locations:
			if not _want(place):continue
			print("WALK ",place)
			await motion.go_to(WORLD,locations[place],true,.106)
			await _outside(place)
	if args.has("rooms") or args.has("all"):await _rooms()
	if args.has("shops") or args.has("all"):await _shops()
	await _end()

func _want(zone:String)->bool:
	for a in args:
		if a.begins_with("place="):return zone in a.get_slice("=",1).split(",")
	return true

func _outside(place:String)->void:
	_time(19 if place=="vermilion_city" else 12)
	await create_timer(1.936).timeout
	_silent()
	await process_frame
	var streamer:=get_first_node_in_group("zone_streamer")
	var zone:Node=streamer.loaded.get(place) if streamer else null
	if not check(is_instance_valid(zone),"unloaded "+place):return
	await _arrival(place)
	audit.scan(place,zone)
	if place=="pallet_town":
		audit.scan(place,game.get_player(),true)
		audit.scan(place,game.get_player())
	if place in ["route_21","route_19"]:
		audit.scan(place,get_first_node_in_group("coast_offing"))
	if place=="windward_cape":
		audit.scan(place,get_first_node_in_group("coast_cape"))
	game.get_hud().show()

func _arrival(place:String)->void:
	check(not has_group("travel_book") and not game.flags.has("aipro_preview_trainer"),"preview leak")
	var player:Node3D=game.get_player()
	print("AT ",place," ",player.global_position," ",game.event_zone(player))
	if args.has("overview"):
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_webp(out.path_join(place+"-approach.webp"),true,.92)

func _rooms()->void:
	var rooms:={"pallet_town":["player_house","bedroom","rival_house","lab"],
	"viridian_city":["vc_center_in","vc_mart_in"],"fuchsia":["fc_safari_in"]}
	for building:String in rooms:
		var path:=BASE+building+"_interiors.tscn"
		scene_assets[path]=load(path)
		for entry:String in rooms[building]:
			if not _want(entry):continue
			print("ENTER ",entry)
			await motion.go_to(path,entry,true,.16)
			await _inside(entry)

func _shops()->void:
	var floor:=BASE+"celadon_blocks_interiors.tscn"
	scene_assets[floor]=load(floor)
	var entered:=false
	for unit in range(1,19):
		var spawn:="b%02d_1f_in"%unit
		if not _want(spawn):continue
		print("SHOP ",spawn)
		if not entered:
			await motion.go_to(floor,spawn,true,.16)
			entered=true
		else:
			current_scene.prepare_arrival(spawn)
			var marker:=current_scene.find_child(spawn,true,false) as Marker3D
			if not check(is_instance_valid(marker),"no "+spawn):break
			var hero:Node3D=game.get_player()
			hero.global_position=marker.global_position
			motion.reset_interp(hero)
			hero.row=3
			game.get_camera_rig().snap()
		await _inside(spawn,"Block_b%02d_1F"%unit)

func _inside(entry:String,room_key:="")->void:
	_time()
	await create_timer(.946).timeout
	_silent()
	await process_frame
	await _arrival(entry)
	var room:=current_scene.get_node_or_null(room_key) if room_key!="" else current_scene
	if check(is_instance_valid(room),"room "+entry):
		audit.scan(entry,room)
	game.get_hud().show()

func _end()->void:
	check(not load("res://scripts/state/save_game.gd").enabled,"save on")
	print("COMPLETE visible=",audit.counts.size()," captured=",audit.made.size()," failures=",errors)
	scene_assets.clear()
	keep=null
	await preload("compact.gd").settle(self)
	quit(errors)
