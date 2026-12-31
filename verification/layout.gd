extends "book.gd"
## Exercise the unscaled hit targets and the relief viewport after resizing
## the window. Use a small presentation surface and change the render target.
const GEOMETRIES := [
	Vector2i(1440,900), Vector2i(1280,960), Vector2i(1680,720),
	Vector2i(960,600), Vector2i(1280,720)
]


func _size(extent:Vector2i) -> void:
	root.content_scale_size=extent
	for step in 6:await process_frame
	await RenderingServer.frame_post_draw
	var canvas:=Vector2(extent)
	var frame:Rect2=book.get_global_rect()
	var expected:=minf(canvas.x/1280.,canvas.y/720.)
	print("COAST_FIT ",extent," ",frame," factor=",book.frame_ratio)
	check(root.get_texture().get_size().is_equal_approx(canvas),"render "+str(extent))
	check(absf(book.frame_ratio-expected)<.002,"scale "+str(extent))
	check(frame.get_center().distance_to(canvas*.5)<.7,"centred "+str(extent))
	check(Rect2(Vector2(-.6,-.6),canvas+Vector2(1.2,1.2)).encloses(frame),"fits "+str(extent))


func _run() -> void:
	out=OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	root.content_scale_size=Vector2i(1280,720)
	game=root.get_node("Game")
	seed(1703)
	load("res://scripts/aipro_preview.gd").open(root,"coast")
	for n in 110:
		book=get_first_node_in_group("travel_book")
		if book:break
		await process_frame
	if not book or not book.visible:
		push_error("Missing book")
		quit(1)
		return
	await create_timer(.82).timeout
	var paper:=book
	await _size(GEOMETRIES[0])
	await point(Vector2(248,70))
	check(book.index==14,"field page")
	await point(Vector2(826,77),true)
	check(book._rental==1,"flight chosen")
	await snap("book-desktop")
	await point(Vector2(363,78))
	book=get_first_node_in_group("coast_atlas")
	if not book:
		push_error("Missing atlas after resize")
		quit(2)
		return
	check(book.rental==1,"atlas preserves flight mode")
	for ride_type in [0,1,2]:
		var label:String=book.Tour.Trails.map_tip(3,ride_type)
		check(label.contains(["乘龙","快龙","风速狗"][ride_type]),"water card "+str(ride_type))
	for idx in GEOMETRIES.size():
		await _size(GEOMETRIES[idx])
		var prev:int=book.index
		await point(Vector2(1204,131),idx%2==1)
		check(book.index==prev+1,"point to next station "+str(idx))
		await snap("atlas-"+str(idx))
		var field:=Rect2(book.position+book.FIELD.position*book.frame_ratio,book.FIELD.size*book.frame_ratio)
		var drawn:Rect2=book._holder.get_global_rect()
		check(field.position.distance_to(drawn.position)<1.2 and field.end.distance_to(drawn.end)<1.2,"relief aligns")
		check(book.markers.size()>0 and book._wild,"labels present")
		for key_id in book.markers:
			var at:Vector2=book.markers[key_id].get_center()
			check(book._at(at)==book.PIN+key_id,"pin "+str(key_id))
	await _size(GEOMETRIES[2])
	await point(Vector2(1181,45),true)
	book=paper
	check(not has_group("coast_atlas") and paper.index==14+GEOMETRIES.size(),"map selection kept")
	await _size(GEOMETRIES[3])
	await point(Vector2(256,75),true)
	check(book.index==0,"back to home")
	await snap("book-small")
	check(not load("res://scripts/state/save_game.gd").enabled,"no saves")
	print("COAST_LAYOUT_DONE ratios=",GEOMETRIES.size()," failures=",errors)
	await preload("compact.gd").settle(self)
	quit(1 if errors else 0)
