extends "book.gd"
## Raw lit terrain and the 14 regional views. Does not enter the game.
var table:Node3D
var view:SubViewport


func _run()->void:
	var args:=OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	load("res://scripts/state/save_game.gd").enabled=false
	view=SubViewport.new()
	view.own_world_3d=true
	view.size=Vector2i(1440,918)
	view.msaa_3d=Viewport.MSAA_2X
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	table=load("res://scripts/coast/atlas_stage.gd").new()
	view.add_child(table)
	table.setup(0)
	for i in 4:await process_frame
	check(table._surfaces.size()==9 and table._waves!=null,"board")
	for hour in 3:
		table.hour=hour
		await capture("wide"+str(hour))
	table.hour=0
	table.bearing=0.
	table.tilt=1.388
	await capture("overhead")
	for i in 14:
		table.bearing=-.214
		table.detail(i)
		await capture("location%02d"%i)
	table.zoom=.211
	table.tilt=.41
	table.bearing=.384
	for i in [0,6,7,8,9,11,12,13]:
		table.to_point(i)
		await capture("model%02d"%i)
	view.queue_free()
	await process_frame
	print("COAST_BOARD_DONE failures=",errors)
	quit(1 if errors else 0)


func capture(label:String)->void:
	table.update_board(.531,true)
	for t in 3:await process_frame
	await RenderingServer.frame_post_draw
	var img:=view.get_texture().get_image()
	if img.save_png(out.path_join(label+".png"))!=OK:errors+=1
