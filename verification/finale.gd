extends "league_story_072.gd"
## Run the existing league story test with a real renderer, and sample the
## unmodified story cameras. The battle still uses the test's fast damage.
var args:=OS.get_cmdline_user_args()
var saved:Dictionary={}
var step:=0
var battle_started:=false
var receipts:=0
var film:RefCounted
var testing:=false
var sample:=0
var hall_frame:=0
var finished_pose:=false

func _initialize()->void:
	ProjectSettings.set_setting("aipro/league_online_enabled",false)
	preload("compact.gd").configure(root)
	call_deferred("_run")

func _run()->void:
	game=root.get_node("Game")
	battle=root.get_node("Battle")
	story=root.get_node("Story")
	var debug:=root.get_node("Debug")
	debug.auto_dialog=true
	debug.auto_test_party=false
	debug.no_encounters=true
	debug.no_trainers=true
	debug.fps_on=false
	debug.recording=true
	TranslationServer.set_locale("zh_CN")
	battle.autopilot=true
	var save:=load("res://scripts/state/save_game.gd")
	var scratch:=str(args[0]).path_join("blank")
	if not scratch.is_absolute_path() or DirAccess.make_dir_recursive_absolute(scratch)!=OK:
		printerr("Test requires an absolute output directory")
		quit(1)
		return
	save.path=scratch.path_join("profile.json")
	save.set_slot(0)
	if FileAccess.file_exists(save.path):
		printerr("Use a fresh folder for test saves")
		quit(1)
		return
	save.legacy_path=""
	save._platform_done=true
	save.enabled=false
	await game.start_checkpoint("league_final")
	save.enabled=false
	var money:int=game.state.money
	var transit:=root.get_node("Transitions")
	RenderingServer.frame_post_draw.connect(_capture)
	await transit.go_to("res://scenes/interiors/indigo_plateau_interiors.tscn","ip_arena_in",true)
	testing=true
	var elapsed:=.0
	var ok:=false
	while elapsed<180.:
		await process_frame
		elapsed+=root.get_process_delta_time()
		battle_started=battle_started or battle.in_battle
		if game.flags.get("league_champion",false) and not story.running and not transit.busy():
			var hof:Array=game.flags.get("hall_of_fame",[])
			ok=battle_started and hof.size()==1 and hof[0].team.size()==6 and game.state.money>money and not game.flags.get("league_running",false) and fallback_frames==0
			if "hall" in args:ok=ok and receipts>=7
			await create_timer(1.247).timeout
			_grab("reception")
			print("LEAGUE members=",hof[0].team.size()," reaction=",receipts," seconds=",elapsed," fallback=",fallback_frames)
			break
	testing=false
	RenderingServer.frame_post_draw.disconnect(_capture)
	if "reload" in args and ok:
		var expected:int=game.state.money
		var slot:String=save.slot_path(save.slot)
		ok=slot.begins_with(scratch+"/") and save.save_now() and FileAccess.file_exists(slot)
		if ok:
			game.flags.erase("hall_of_fame")
			game.flags.erase("league_champion")
			game.state.money=0
			ok=await save.restore()
			save.enabled=false
			await create_timer(1.5).timeout
			var restored:Array=game.flags.get("hall_of_fame",[])
			ok=ok and restored.size()==1 and restored[0].team.size()==6 and game.flags.get("league_champion",false) and game.state.money==expected and not game.flags.get("league_running",false)
			_grab("restored")
		print("RELOAD ",ok," path=",slot," cash=",expected," increase=",expected-money)
	print("COMPLETE story=",ok," frames=",frames," samples=",sample)
	await preload("compact.gd").settle(self)
	quit(0 if ok else 1)

func _capture()->void:
	if not testing:return
	if step==Engine.get_process_frames():return
	step=Engine.get_process_frames()
	sample+=1
	if sample%10==0 and "motion" in args:_grab("time-%04d"%sample)
	var hall=current_scene.get_node_or_null("Laureates")
	if is_instance_valid(hall):
		var view=hall.get("_hall")
		# Keep the original presentation time per companion. Drive only
		# dialogue outside the ceremony and confirm after the team pose.
		if "ceremony" in args:
			root.get_node("Debug").auto_dialog=is_instance_valid(view)
			if is_instance_valid(view) and view.lineup and view.age>4.2 and not finished_pose:
				finished_pose=true
				call_deferred("_confirm_team")
		if is_instance_valid(view) and "album" in args and hall_frame<920:
			hall_frame+=1
			_grab("lineup-%04d"%hall_frame)
		if is_instance_valid(view) and view.age>.466:
			var id:="team" if view.lineup else "solo%d"%view.index
			if not saved.has(id):
				print("REGISTRATION ",id," at frame ",hall_frame)
				receipts+=1
				_grab(id)

func _confirm_team()->void:
	for down in [true,false]:
		var event:=InputEventAction.new()
		event.action="ui_accept"
		event.pressed=down
		Input.parse_input_event(event)
		await process_frame

func _grab(id:String)->void:
	var img:=root.get_texture().get_image()
	img.save_webp(str(args[0]).path_join(id+".webp"),true,.945)
	saved[id]=true
