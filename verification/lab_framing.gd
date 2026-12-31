extends "live_activities.gd"
## The final camera transform from the lab rival's exit. The painted valley
## must be visible through the windows and invisible from behind the set.
func _run()->void:
	_boot()
	var flags:={"starter_chosen":true,"oak_stopped":true,"night_prologue_done":true,"rival_battle_done":true}
	game.flags.merge(flags,true)
	await motion.go_to(BASE+"pallet_town_interiors.tscn","lab",true,.15)
	_time(13)
	visitor=game.get_player()
	var room:Node3D=get_first_node_in_group("coast_gallery")
	var rig:Node3D=game.get_camera_rig()
	visitor.global_position=room.to_global(Vector3(-3.776,.005,1.354))
	motion.reset_interp(visitor)
	rig.snap()
	await create_timer(1.1).timeout
	_silent()
	await process_frame
	var cam:=root.get_camera_3d()
	var landscape:StandardMaterial3D=room._landscape
	# Shader variants are queued. Prepare both before freezing the scene.
	var two_sided:=landscape.duplicate() as StandardMaterial3D
	two_sided.cull_mode=BaseMaterial3D.CULL_DISABLED
	two_sided.get_rid()
	await process_frame
	await process_frame
	var old:=cam.global_transform
	var fov:=cam.fov
	var near:=cam.near
	var screens:Array=[]
	for child in room.get_children():
		if child is MeshInstance3D and child.material_override==landscape:screens.append(child)
	check(screens.size()==4,"four scenic panels")
	for spec in [
			["door",Vector3(.232,5.,15.546),Vector3(.232,.0,6.886)],
			["handoff",Vector3(-.764,3.019,12.849),Vector3(-.764,1.,5.51)],
			["window",Vector3(1.6,1.55,-.73),Vector3(.59,3.9,-8.)],
			["gallery",Vector3(0.,4.84,-3.88),Vector3(3.5,4.56,-7.)]]:
		var label:String=spec[0]
		cam.look_at_from_position(room.to_global(spec[1]),room.to_global(spec[2]))
		cam.fov=39.0
		cam.near=.035
		cam.force_update_transform()
		RenderingServer.camera_set_transform(cam.get_camera_rid(),cam.global_transform)
		var normal:Image=audit._take(root)
		for s in screens:s.material_override=two_sided
		var baseline:Image=audit._take(root)
		for s in screens:s.material_override=landscape
		for s in screens:s.hide()
		var missing:Image=audit._take(root)
		for s in screens:s.show()
		var restored:Image=audit._take(root)
		var a:=normal.get_data()
		var b:=baseline.get_data()
		var c:=missing.get_data()
		var d:=restored.get_data()
		var reverse:=0
		var seen:=0
		for k in range(0,a.size(),4):
			if absi(a[k]-d[k])>4:continue
			if absi(a[k]-b[k])>12:reverse+=1
			if absi(a[k]-c[k])>12:seen+=1
		print("CYCLORAMA ",label," blocked before=",reverse," visible scenery=",seen," size=",normal.get_size())
		if label=="door":check(reverse>normal.get_width()*normal.get_height()*.6,"recovered door view")
		else:check(reverse<normal.get_width()*normal.get_height()*.02,"retained inside "+label)
		if label=="window" or label=="gallery":check(seen>60,"panel still visible "+label)
		normal.save_webp(out.path_join(label+".webp"),true,.967)
		if label=="door":baseline.save_webp(out.path_join(label+"-before.webp"),true,.967)
	cam.global_transform=old
	cam.fov=fov
	cam.near=near
	await _end()
