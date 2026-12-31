extends "book.gd"
## Synthetic profiles only. Each browser invocation uses a clean, temporary
## user data directory. "source" uses the previous local Web package to create
## the three files. "restore" opens identical bytes through the new SaveGame.
const SITES:=["pallet","celadon_game_corner","indigo_plateau"]
const MARKER:="coast_restore_test"
const BADGES:=["boulder","cascade","thunder","rainbow","soul","marsh","volcano","earth"]
const EARNED:=[0,3,8]

func _items(actual:Dictionary,expected:Dictionary)->bool:
	if actual.size()!=expected.size():return false
	for item in expected:
		if int(actual.get(item,-1))!=int(expected[item]):return false
	return true

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var source:=args.has("source")
	if source==args.has("restore"):
		check(false,"choose source or restore")
		quit(1)
		return
	game=root.get_node("Game")
	var saves=load("res://scripts/state/save_game.gd")
	saves.enabled=false
	saves.legacy_path=""
	saves.path="user://coast-upgrade.json"
	var dbg:=root.get_node("Debug")
	dbg.no_encounters=true
	dbg.no_trainers=true
	dbg.fps_on=false
	TranslationServer.set_locale("zh_CN")
	seed(39417)
	var records:=[]
	var stamps:=[]
	for i in 3:
		var dest:String=saves.slot_path(i)
		check(not FileAccess.file_exists(dest),"isolated slot "+str(i))
		if source:continue
		var from_path:="res://verification/carry%d.json"%i
		if not FileAccess.file_exists(from_path):
			check(false,"synthetic snapshot "+str(i))
			quit(1)
			return
		var payload:=FileAccess.get_file_as_bytes(from_path)
		var f:=FileAccess.open(dest,FileAccess.WRITE)
		f.store_buffer(payload)
		f.close()
		stamps.append(FileAccess.get_sha256(dest))
		check(stamps[i]==FileAccess.get_sha256(from_path),"unchanged import "+str(i))
	for i in 3:
		var key:String=SITES[i]
		var name:="QA-%d"%i
		var value:=5813+241*i
		saves.set_slot(i)
		var dest:String=saves.slot_path(i)
		if source:
			if not game.CHECKPOINTS.has(key):
				check(false,"missing checkpoint "+key)
				continue
			await game.start_checkpoint(key)
			await create_timer(.72).timeout
			saves.enabled=false
			saves.set_slot(i)
			game.state.player_name=name
			game.state.money=value
			game.state.add_item("potion",3+i)
			# The debug checkpoints only set the story flags. Give these
			# synthetic slots the corresponding badge list before saving.
			game.state.badges.clear()
			for b in EARNED[i]:
				check(bool(game.state.flags.get(BADGES[b]+"_badge",false)),"story badge "+BADGES[b])
				game.state.badges.append(BADGES[b])
			if i==2:game.state.add_item("tm03",1)
			game.state.flags[MARKER]=key
			check(saves.save_now(),"create "+key)
			var f:=FileAccess.open(out.path_join("carry%d.json"%i),FileAccess.WRITE)
			f.store_buffer(FileAccess.get_file_as_bytes(dest))
			f.close()
		var before:Dictionary=saves.peek_slot(i)
		if before.is_empty():
			check(false,"read "+key)
			continue
		var state:Dictionary=before.state
		check(state.get("player_name")==name and int(state.get("money",-1))==value and state.flags.get(MARKER)==key and
			int(before.get("aipro_slot",-1))==i,"synthetic identity "+key)
		if not source:
			game.state.player_name="cleared"
			game.state.money=0
			if not await saves.restore():
				check(false,"restore "+key)
				continue
			saves.enabled=false
			await create_timer(.57).timeout
		var d:Dictionary=game.state.to_dict()
		check(d.player_name==name and int(d.money)==value and d.flags.get(MARKER)==key,"name and money "+key)
		check(d.badges==state.badges and d.badges==BADGES.slice(0,EARNED[i]) and d.party.size()==state.party.size() and not d.party.is_empty(),"progress "+key)
		var roster:=[]
		for j in d.party.size():
			var mon:Dictionary=d.party[j]
			if j>=state.party.size():break
			var original:Dictionary=state.party[j]
			check(mon.species==original.species and int(mon.level)==int(original.level) and int(mon.hp)==int(original.hp),
				"party "+key+" "+str(j))
			roster.append([mon.species,int(mon.level),int(mon.hp)])
		# Only slot 1 qualifies for the existing, one-off Cascade Badge
		# compensation. Slot 0 has no badge and slot 2 already has TM03.
		var expected:Dictionary=state.bag.duplicate()
		var old_tm:=int(expected.get("tm03",0))
		check(old_tm==(1 if i==2 else 0) and not state.flags.get("tm03_retro",false),"initial TM03 "+key)
		if not source and i==1:expected["tm03"]=1
		var next_tm:=int(d.bag.get("tm03",0))
		check(_items(d.bag,expected) and int(d.bag.get("potion",0))>=3+i,"items "+key)
		if not source:check(bool(d.flags.get("tm03_retro",false))==(i>0),"compensation flag "+key)
		var flags_ok:=true
		for flag in state.flags:
			if not d.flags.has(flag) or d.flags[flag]!=state.flags[flag]:flags_ok=false
		check(flags_ok,"existing story flags "+key)
		var saved_at:=Vector3(float(before.pos[0]),float(before.pos[1]),float(before.pos[2]))
		var at:Vector3=game.get_player().global_position
		var drift:=at.distance_to(saved_at)
		var scene:String=current_scene.scene_file_path
		check(scene==before.scene and drift<.15,"world "+key+" drift="+str(drift))
		var digest:=FileAccess.get_sha256(dest)
		if not source:
			check(digest==stamps[i],"original slot retained "+key)
			check(saves.save_now(),"resave "+key)
			var renewed:Dictionary=saves.peek_slot(i)
			check(renewed.state.player_name==name and renewed.state.flags.get(MARKER)==key and
				int(renewed.aipro_slot)==i and int(renewed.state.money)==value,"resave readback "+key)
			check(_items(renewed.state.bag,expected),"resaved inventory "+key)
			check(await saves.restore(),"second restore "+key)
			saves.enabled=false
			var again:Dictionary=game.state.to_dict()
			check(_items(again.bag,expected) and again.badges==state.badges and again.player_name==name and
				int(again.money)==value and again.party.size()==roster.size() and again.flags.get(MARKER)==key,
				"no duplicate on reload "+key)
			if i==1:
				# Simulate using the item. Once claimed, even a now-empty slot
				# must not get a second TM on the next load.
				check(game.state.remove_item("tm03",1),"use compensated item")
				check(saves.save_now(),"save after use")
				check(await saves.restore(),"restore after use")
				saves.enabled=false
				check(game.state.item_count("tm03")==0 and game.state.flags.get("tm03_retro",false),"no reissue after use")
			for j in range(i+1,3):
				check(FileAccess.get_sha256(saves.slot_path(j))==stamps[j],"other slot unchanged "+str(j))
		if not source:
			await create_timer(.48).timeout
			check(game.get_player().global_position.distance_to(saved_at)<.15 and current_scene.scene_file_path==scene,
				"second position "+key)
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_webp(out.path_join(key+".webp"),true,.932)!=OK:
			check(false,"capture "+key)
		records.append({"slot":i,"site":key,"scene":scene,"drift":drift,"team":roster,"badges":d.badges.size(),
			"tm03Before":old_tm,"tm03After":next_tm,"tm03Final":game.state.item_count("tm03"),
			"items":state.bag.size(),"flags":state.flags.size(),"money":value,
			"sourceSchema":int(before.get("save_schema",0)),"sourceVersion":str(before.get("game_version","")),
			"sha256":digest})
		print("UPGRADE ",key," slot=",i," team=",roster.size()," drift=",drift," hash=",digest)
	check(records.size()==3 and not saves.enabled,"three synthetic slots")
	var file:=FileAccess.open(out.path_join("slots.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(records)+"\n")
	file.close()
	await preload("compact.gd").settle(self)
	print("UPGRADE_DONE role=","source" if source else "restore"," slots=",records.size()," failures=",errors)
	quit(1 if errors else 0)
