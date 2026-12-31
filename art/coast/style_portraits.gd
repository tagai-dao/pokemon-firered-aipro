extends SceneTree
## Generate the four wardrobe thumbnails from the shipped rigs and materials.
## Run the real renderer with --path project --script ../art/coast/style_portraits.gd
## and pass a scratch directory after -- to keep the full resolution portraits.
const DEST := "res://assets/coast/style"

func _initialize()->void:
	preload("../../verification/compact.gd").configure(root)
	call_deferred("_make")

func _make()->void:
	var args:=OS.get_cmdline_user_args()
	var folder:=args[0] if not args.is_empty() else ""
	if folder.begins_with("-") or folder=="compact":folder=""
	var keys:=load("res://scripts/coast/travel_style.gd").KEYS as Array
	var view:Control=load("res://scripts/coast/wardrobe.gd").new()
	root.add_child(view)
	view._near=true
	view._zoom=1.
	view._heading=-.179
	view._desired=-.179
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DEST))
	for i in keys.size():
		view._choose(i)
		for j in 120:
			if view._available():break
			await process_frame
		if not view._available():
			push_error("Missing field model: "+keys[i])
			quit(1)
			return
		view.rig.expression.change(0)
		view.rig.expression.pose=0
		for n in 6:await process_frame
		await RenderingServer.frame_post_draw
		var raw:Image=view.stage.get_texture().get_image()
		raw.convert(Image.FORMAT_RGBA8)
		if not folder.is_empty():raw.save_png(folder.path_join(keys[i]+".png"))
		var d:=360 if i!=1 else 386
		var mid:=Vector2i(raw.get_width()/2,[222,237,222,222][i])
		var im:=raw.get_region(Rect2i(mid-Vector2i(d/2,d/2),Vector2i(d,d)))
		var edge:=float(d)*.467
		for y in d:
			for x in d:
				var c:=im.get_pixel(x,y)
				var dist:=Vector2(x+.5,y+.5).distance_to(Vector2(d,d)*.5)
				c.a*=1.-smoothstep(edge-1.,edge+1.,dist)
				im.set_pixel(x,y,c)
		im.fix_alpha_edges()
		im.resize(164,164,Image.INTERPOLATE_LANCZOS)
		im.fix_alpha_edges()
		if im.get_used_rect().size.x<92 or im.save_webp(DEST.path_join(keys[i]+".webp"),true,.988)!=OK:
			push_error("Empty portrait: "+keys[i])
			quit(1)
			return
		print("PORTRAIT ",keys[i]," ",im.get_used_rect())
	view.queue_free()
	await process_frame
	await preload("../../verification/compact.gd").settle(self)
	quit(0)
