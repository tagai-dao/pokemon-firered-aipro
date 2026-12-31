extends "live_world.gd"
## Use the real wild battle and send-out flow. Reproducible shots of a
## standing pair, approach, arena, switching and return to exploration.
var hero:Node3D
var battle:Node
var held:Node
var camera:Node3D
var frame:=0
var capturing:=false
var attack:="water_gun"
var hit_count:=0
var protected_frames:=0
var clipped_frames:=0
var outcome:=""
var seen:={}
var _last:=-1
var movie_frame:=0
var cleared:=0
var streams:=0
var distinct_ends:=0

func photo(label:String,wait:=.0)->void:
	if wait>0:await create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	var src:=root.get_texture().get_image()
	var path:=out.path_join(label+".webp")
	check(src.save_webp(path,true,.963)==OK,label)
	print("FIELD_VIEW ",label," ",hero.global_position if is_instance_valid(hero) else Vector3.ZERO)

func _screen()->void:
	if capturing:
		frame+=1
		if is_instance_valid(camera._cropped_observer):cleared+=1
		if args.has("movie") and Engine.get_process_frames()!=_last:
			_last=Engine.get_process_frames()
			movie_frame+=1
			var take:=root.get_texture().get_image()
			check(take.save_webp(out.path_join("take-%04d.webp"%movie_frame),true,.954)==OK,"record")
		if "hose" in args:
			for jet in get_nodes_in_group("water_jet"):
				if not jet.visible or not jet.mesh or jet.mesh.get_surface_count()<1:continue
				streams+=1
				var eye:=root.get_camera_3d()
				var p:=eye.unproject_position(jet.source).round()
				var q:=eye.unproject_position(jet.tip).round()
				var art:=jet.get_parent()
				if p.distance_to(q)>16:distinct_ends+=1
				if streams<15:print("JET ",movie_frame," joint=",jet.source_joint," source=",p," tip=",q," d=",jet.tip.distance_to(art._world))
				check(jet.tip.is_equal_approx(art._world),"jet follows projectile")
				check(root.get_visible_rect().has_point(p),"nozzle in frame")
				if is_instance_valid(art.anchor) and is_instance_valid(art.anchor.user):
					var origin:Vector3=art.anchor.user.global_position
					check(jet.source.distance_to(origin)<art.caster_h*1.72+.26,"nozzle near caster")
					if "jaw" in args:check("Jaw" in jet.source_joint,"using jaw bone")
		for stream in get_nodes_in_group("encounter_sparks"):
			if not stream.visible or stream.mesh.get_surface_count()<1:continue
			for e in stream._events:
				var kind:String=e.kind+"."+e.type
				seen[kind]=int(seen.get(kind,0))+1
		if args.has("plates") and battle.in_battle and not battle._intro:
			var layout=game.get_hud().battle_hud
			if not layout._silhouettes.is_empty() and layout.is_visible_in_tree():
				protected_frames+=1
				var clash:=false
				for card in [layout._player_card,layout._foe_card,layout._ally_card]:
					if not card.is_visible_in_tree():continue
					for rect:Rect2 in layout._silhouettes:
						if card.get_global_rect().intersects(rect.grow(-4.)):
							if clipped_frames<4:print("CLIP ",frame," ",card.get_global_rect()," ",rect)
							clash=true
				if clash:clipped_frames+=1
		if args.has("track") and frame%6==2:
			var cam:=root.get_camera_3d()
			var foe:=_projection(held,cam)
			var lead:=_projection(battle.partner,cam)
			var h:Vector2=cam.unproject_position(hero.global_position)
			print("F ",frame," ",snappedf(Engine.time_scale,.01)," pos=",cam.global_position.snapped(Vector3.ONE*.01)," focus=",camera.global_position.snapped(Vector3.ONE*.01)," tilt=",snappedf(-cam.rotation_degrees.x,.1)," yaw=",snappedf(camera.rotation_degrees.y,.1)," fov=",snappedf(cam.fov,.1)," h=",h.round()," w=",foe," a=",lead," picking=",battle._picking)
		if args.has("motion") and frame%6==2:
			var img:=root.get_texture().get_image()
			img.resize(576,324,Image.INTERPOLATE_BILINEAR)
			img.save_webp(out.path_join("move-%04d.webp"%frame),true,.9)

func _projection(body:Node3D,lens:Camera3D)->String:
	if not is_instance_valid(body) or not body.is_inside_tree():return "-"
	var head:Vector3=body.model_nameplate_anchor()
	var a:=lens.unproject_position(head)
	var b:=lens.unproject_position(body.global_position)
	return "%s%s %s h%d"%[str(body.global_position.snapped(Vector3.ONE*.01)),str(b.round()),"in" if lens.is_position_in_frustum(head) else "out",int(b.y-a.y)]

func _hit(user:Node,other:Node,info:Dictionary)->void:
	hit_count+=1
	print("CONTACT ",frame," ",user.species," -> ",other.species," ",info)
	# GPU captures are made after drawing, callbacks can arrive between
	# frames. Keep the last completed image number separate from event time.
	if capturing and args.has("movie"):
		print("MOVIE_EVENT hit ",frame," ",movie_frame)

func _run()->void:
	_boot()
	battle=root.get_node("Battle")
	root.get_node("Debug").auto_dialog=true
	root.get_node("Debug").recording=false
	seed(1705)
	var player_species:="Blastoise"
	var opponent:="Pidgeot"
	var spawn:="start"
	var hour:=12
	for option in args:
		if option.begins_with("lead="):player_species=option.get_slice("=",1)
		if option.begins_with("opponent="):opponent=option.get_slice("=",1)
		if option.begins_with("spawn="):spawn=option.get_slice("=",1)
		if option.begins_with("hour="):hour=int(option.get_slice("=",1))
	game.state.reset_new_game()
	game.state.add_starter(player_species,62)
	game.state.set_trainer_level(20)
	game.party.append(load("res://scripts/stats/mon.gd").create("Machamp",60))
	game.flags["has_pokedex"]=true
	game.flags["starter_chosen"]=true
	game.flags["rival_battle_done"]=true
	await motion.go_to(WORLD,spawn,true,.148)
	_time(hour)
	if args.has("settled"):
		var sun:=get_first_node_in_group("time_of_day")
		if sun:
			var phase:String=root.get_node("Clock").period()
			sun.apply_period(phase,0.)
			print("SUN ",hour," ",phase)
	if args.has("low"):
		root.get_node("Settings").quality=0
		root.get_node("Settings").apply_quality()
	hero=game.get_player()
	camera=game.get_camera_rig()
	await photo("field-arrival",2.66)
	if args.has("buddy"):
		await game.send_out(0,hero.global_position+Vector3(-1.32,0.,.23))
		await photo("pair",1.13)
	print("PARTY ",game.party.size()," followers ",game.companions.keys()," position ",hero.global_position)
	camera._user_zoom=-1.08
	camera._user_yaw=-29.
	camera._user_pitch=-6.1
	camera.snap()
	await photo("field-close",.684)
	camera.center_orbit()
	camera.snap()
	if args.has("fieldonly"):
		await _end()
		return
	var at:Vector3=hero.global_position+Vector3.RIGHT
	await load("res://scripts/pokemon_sprites.gd").prepare_species(opponent)
	held=root.get_node("Encounters").spawn_creature({"species":opponent,"level":59},current_scene,at)
	held.peace_timer=10.0
	root.get_node("Moves").hit_landed.connect(_hit)
	RenderingServer.frame_post_draw.connect(_screen)
	capturing=true
	game.battle_ended.connect(func(result):outcome=str(result))
	await battle.start_battle(held)
	print("ACTIVE ",battle.in_battle," ",frame)
	if not check(battle.in_battle,"cannot start"):
		await _end()
		return
	held.hold_attacks(36.)
	if args.has("dummy"):
		held.mode=held.Mode.DUMMY
		held.combat.dummy_style=0
		held.ai_uses_moves=false
	await photo("stance",1.76)
	if args.has("attack"):
		var striker:Node=battle.partner
		for a in args:
			if a.begins_with("attack="):attack=a.get_slice("=",1)
		held.hold_attacks(30.)
		striker.facing=striker.global_position.direction_to(held.global_position)
		var ready:bool=root.get_node("Moves").use(striker,attack)
		print("CAST ",frame," ",attack," ",ready)
		if capturing and args.has("movie"):
			print("MOVIE_EVENT cast ",frame," ",movie_frame)
		await photo("strike",.167)
		await photo("finish",.341)
		await photo("ready",.833)
		check(ready,"move released")
	if args.has("plates"):
		print("PROTECTED ",protected_frames," CLIPPED ",clipped_frames)
		check(protected_frames > 0 and clipped_frames==0, "plates clear bodies")
	await photo("field-battle",1.36)
	if args.has("win") or battle._ending or not battle.in_battle or not is_instance_valid(held) or not held.alive():
		for i in 180:
			if not outcome.is_empty():break
			if args.has("win") and i%10==0 and is_instance_valid(held) and held.alive() and not battle._ending and is_instance_valid(battle.partner):
				battle.partner.facing=battle.partner.global_position.direction_to(held.global_position)
				if root.get_node("Moves").use(battle.partner,attack):
					print("FOLLOWUP ",frame," ",attack)
			await create_timer(.12).timeout
		check(outcome=="won","victory")
		await photo("victory",.44)
	elif not args.has("short"):
		if is_instance_valid(held) and not args.has("live"):held.ai_uses_moves=false
		if battle._switching:await create_timer(.94).timeout
		if not is_instance_valid(battle.partner) or battle.partner.species!="Machamp":
			await battle._switch_fighter(1)
		check(is_instance_valid(battle.partner) and battle.partner.species=="Machamp","switch")
		await photo("switch",1.14)
	if outcome.is_empty():await battle.end_battle("fled")
	await photo("return",2.63)
	check(not battle.in_battle and hero.controls_enabled,"returned controls")
	check(get_nodes_in_group("encounter_sparks").is_empty(),"effect cleanup")
	capturing=false
	print("OBSERVER cropped=",cleared," restored=",hero._model_visual._motion.is_visible_in_tree())
	check(hero._model_visual._motion.is_visible_in_tree() and not is_instance_valid(camera._cropped_observer),"restored trainer")
	print("OUTCOME ",outcome," CONTACTS ",hit_count," FRAMES ",seen)
	if args.has("hose"):
		check(streams>=2 and distinct_ends>0,"live nozzle and visible trail")
		check(get_nodes_in_group("water_jet").is_empty(),"jet cleaned up")
		print("JET_PROOF ",streams," clear=",distinct_ends)
	if args.has("impact"):
		check(hit_count>0 and seen.keys().any(func(label:String):return label.begins_with("spray.")),"visible hit")
	check(not seen.is_empty() or args.has("buddy"),"combat visuals")
	RenderingServer.frame_post_draw.disconnect(_screen)
	await _end()
