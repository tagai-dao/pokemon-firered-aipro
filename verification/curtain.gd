extends "live_activities.gd"
## The HUD can update independently of the 3D background. Check that the
## actual player is still in the rendered buffer after leaving a watch app.
var pieces:=[]
func _run()->void:
	_boot()
	var spec:Dictionary=game.CHECKPOINTS.route19_surf.duplicate(true)
	spec.party=[["Lapras",54],["Squirtle",36],["Eevee",31]]
	game._apply_checkpoint(spec)
	await motion.go_to(WORLD,"vm_north",true,.12)
	visitor=game.get_player()
	_time(17)
	await create_timer(1.88).timeout
	for m:MeshInstance3D in visitor._model_visual._motion.find_children("*","MeshInstance3D",true,false):
		if m.is_visible_in_tree() and m.layers&root.get_camera_3d().cull_mask:pieces.append([m])
	_view("before")
	if args.has("pause"):await _pause_view("pause")
	for page in ["watch","garden","race","map","closet"]:
		if page!="watch" and not page in args:continue
		var dial:=await _dial()
		if not dial:break
		match page:
			"watch":await key(KEY_I)
			"garden":await key(KEY_C)
			"race":await key(KEY_R)
			"map":await point(dial,dial._tile(4))
			"closet":await key(KEY_U)
		await create_timer(1.12).timeout
		if page!="watch":
			if page=="race":
				var relay:=get_first_node_in_group("coast_race")
				if check(relay!=null,"active race"):relay.close()
			elif page=="map":await key(KEY_A)
			else:await key(KEY_ESCAPE)
			await create_timer(.92).timeout
			if has_group("raised_watch"):
				await key(KEY_I)
				await create_timer(.71).timeout
		check(not game.menu_open and not paused and not has_group("raised_watch"),"field return "+page)
		var rig:Node3D=game.get_camera_rig()
		rig._user_yaw+=19.6
		rig.snap()
		await create_timer(.39).timeout
		if not _view(page):break
	if args.has("pause"):await _pause_view("again")
	await _end()

func _pause_view(label:String)->void:
	var panel:Control=game.get_hud().pause_menu
	if not check(panel.can_open(),"can enter "+label):return
	panel.open()
	await create_timer(.83).timeout
	check(panel._scrim.is_visible_in_tree(),"visible scrim "+label)
	panel.close()
	await create_timer(.41).timeout
	var camera:Node3D=game.get_camera_rig()
	camera._user_yaw-=17.3
	camera.snap()
	await create_timer(.27).timeout
	_view(label)

func _view(label:String)->bool:
	var result:Dictionary=audit._step(root,pieces)
	result.normal.save_webp(out.path_join(label+".webp"),true,.942)
	print("REPAINT ",label," pixels=",result.count," lens=",root.get_camera_3d().global_position)
	if check(result.count>60,label+" visible player"):return true
	for layer:CanvasLayer in root.find_children("*","CanvasLayer",true,false):
		if layer.get_viewport()!=root or not layer.visible:continue
		layer.hide()
		var hidden:Dictionary=audit._step(root,pieces)
		layer.show()
		var restored:Dictionary=audit._step(root,pieces)
		print("LAYER ",layer.get_path()," removed=",hidden.count," restored=",restored.count)
		if hidden.count>60:
			hidden.normal.save_webp(out.path_join(label+"-bare.webp"),true,.944)
			if layer==game.get_hud():
				for item in layer.get_children():
					if not item is CanvasItem or not item.is_visible_in_tree():continue
					item.hide()
					var sub:Dictionary=audit._step(root,pieces)
					item.show()
					if sub.count>60:print("HUD_BLOCK ",item.get_path())
	return false
