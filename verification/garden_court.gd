extends "book.gd"
## Inspect the detached play court through the game's actual perspective lens.
## The wrist test separately exercises pause, controls, export and return.
var court:Node3D
var args:PackedStringArray
var viewport:SubViewport
var count:=0
var knocks:=0

func _run()->void:
	args=OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	game=root.get_node("Game")
	load("res://scripts/state/save_game.gd").enabled=false
	TranslationServer.set_locale("zh_CN")
	game._apply_checkpoint(game.CHECKPOINTS.pallet)
	load("res://scripts/coast/itinerary.gd").prepare_party()
	viewport=SubViewport.new()
	viewport.own_world_3d=true
	viewport.msaa_3d=Viewport.MSAA_2X
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	viewport.size=Vector2i(1280,720)
	root.add_child(viewport)
	court=load("res://scripts/coast/garden_play.gd").new()
	viewport.add_child(court)
	court.setup(3)
	court.returned.connect(func(_n:int):count+=1)
	court.heard.connect(func(s:String,_k:float):
		if s=="bounce":knocks+=1)
	for k in 13:await process_frame
	for k in 6:
		court.select(k)
		for f in 9:await process_frame
		check(court.ready_for_play and court.rig.visible,"model "+str(k))
		await image("first%d"%k)
	court.select(3)
	for k in 3:
		court.change_period(k)
		await create_timer(1.022).timeout
		for side in 8:
			court.yaw=side*PI/4.
			for t in 7:await process_frame
			await image("view%d_%d"%[k,side])
	court.change_period(0)
	court.home()
	await create_timer(.933).timeout
	for k in (1 if args.has("draft") else 6):
		court.select(1 if args.has("draft") else k)
		var prior:int=court.score
		court.launch(court.auto_aim())
		var peak:=.0
		for f in 142:
			await process_frame
			peak=maxf(peak,court.orb.position.y)
			var p:Vector3=court.orb.position
			if p.y<court.RADIUS-.0001 or Vector2(p.x,p.z).length()>court.LIMIT+.003:
				check(false,"ball bounds "+str(p)+" frame "+str(f))
				break
			if f%7==0 and f<93:await image("throw%d_%03d"%[k,f])
			if court.state==court.State.READY:break
		check(court.score==prior+1 and peak>.751 and court.state==court.State.READY,"return %d"%k)
	check(count==court.score and knocks>=count,"scoring events and bounces")
	court.pose_mode(true)
	court.select(4)
	for i in 8:
		court.yaw=i*TAU/8.
		for t in 9:await process_frame
		await image("sitting%d"%i)
	viewport.queue_free()
	for i in 3:await process_frame
	print("COAST_COURT_DONE failures=",errors)
	quit(1 if errors else 0)


func image(label:String)->void:
	await RenderingServer.frame_post_draw
	if viewport.get_texture().get_image().save_png(out.path_join(label+".png"))!=OK:errors+=1
