extends SceneTree
## Measure the projected, skinned silhouettes in the wrist renderer at 16
## angles. Use 'capture' for the reference data, otherwise check real framing
## at intermediate angles, with breathing, foot motion and the greeting.
const ANGLES:=16
var failures:=0
func _initialize()->void:call_deferred("_run")

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	var out:=args[0]
	var capture:=args.has("capture")
	var summit:=args.has("summit")
	var gesture:=args.has("gesture")
	var sweep:=args.has("sweep")
	var edge:=10000
	DirAccess.make_dir_recursive_absolute(out)
	load("res://scripts/state/save_game.gd").enabled=false
	var dex = load("res://scripts/dex.gd")
	var names := {}
	for species in dex.all_species():
		var id := int(dex.species(species).get("dex_no",0))
		if id >= 1 and id <= 151:names[id]=String(species)
	var view = load("res://scripts/coast/projection.gd").new()
	root.add_child(view)
	view.size=Vector2(218,218)
	view.pose_facing=Vector3.BACK
	view.set_process(false)
	var data:={}
	var clips:={}
	var small:={}
	var count:=0
	var total:=0
	for id in range(1,152):
		if not (args.has("all") or args.has(str(id))):continue
		if not names.has(id) or not view.show_model(names[id]):
			print("FAIL ",id)
			failures+=1
			continue
		for i in 180:
			if view.portrait_ready():break
			await process_frame
		if not view.portrait_ready():
			print("TIMEOUT ",id)
			failures+=1
			continue
		view._turn=0.
		view.pose_clip=&"Idle"
		for i in 5:
			view._process(1./24.)
			await process_frame
		var model=view._model
		var camera:Camera3D=view._stage.get_camera_3d()
		model.expression.change(0)
		var seq:=[]
		var series_edge:=10000
		var peak:=0.
		var minimum:=1.
		var cycles:=6 if args.has("range") else (2 if args.has("long") or summit else 1)
		if gesture:cycles=3
		if sweep:cycles=48
		for i in ANGLES*cycles:
			var angle:=TAU*((float(i)+(.0 if capture else .5+float(i/ANGLES)*.5))/ANGLES)
			view._turn=angle
			model._heading=angle
			if args.has("attack"):view.pose_clip=&"Attack" if i%8<6 else &"Idle"
			if args.has("range"):view.pose_clip=&"Attack" if (i>=55 and (i-55)%13<9) else &"Idle"
			var row:=floori(i/float(ANGLES))
			var variant:=-1
			if summit:variant=0 if row==0 else 1
			if gesture:variant=row+1
			if sweep:variant=floori(row/12.)
			# Drive the animation clock, never the camera or measured vertices.
			# At the wrap, allow the skeleton to finish moving into position.
			var warm:bool=(args.has("settle") or sweep) and i%ANGLES==0 and variant>=0
			for j in (9 if warm else 1):
				if variant>=0:
					model._motion._fidget_kind=[1,2,2,3][variant]
					model._motion._fidget_t=([.14,.61][variant] if summit else [.14,.58,.58,.233][variant])
					if gesture or sweep:model._motion._idle_time=.45 if variant==1 else 1.45
					if sweep:
						# Hold 12 independent wag or wing phases at each bearing.
						var phase:=TAU*(float(row%12)+(.0 if capture else .5))/12.
						if args.has("vary"):model._motion._idle_time+=float(row%12)*2.
						model._motion._phase=phase
						model._motion._ear_phase=phase
						model._motion._soft_phase=phase
				view._process(1./24.)
			if capture:
				camera.size=5.9
				var center:=Vector3(0.,.58,0.)
				camera.look_at_from_position(center+Vector3(0.,.49,4.),center)
			await RenderingServer.frame_post_draw
			var image:Image=view._stage.get_texture().get_image()
			var box:=image.get_used_rect()
			var w:=float(image.get_width())
			var h:=float(image.get_height())
			var scale:=camera.size/h
			var ext:=maxf(box.size.x/w,box.size.y/h)
			minimum=minf(minimum,ext)
			peak=maxf(peak,ext)
			var margin:=mini(mini(box.position.x,box.position.y),mini(image.get_width()-box.end.x,image.get_height()-box.end.y))
			edge=mini(edge,margin)
			series_edge=mini(series_edge,margin)
			if args.has("album") and i<ANGLES and i%4==0:
				if image.save_png(out.path_join("turn-%03d-%02d.png"%[id,i]))!=OK:
					print("FAIL saving portrait ",id," ",i)
					failures+=1
			if margin<8:print("CLOSE_EDGE ",id," ",i," margin=",margin," bounds=",box)
			# The tilt can lean either way. Keep both directions viewed head on
			# so the review can compare like poses even on another idle seed.
			if args.has("sides") and sweep and not capture and id==44 and (variant==1 or variant==2) and is_zero_approx(sin(angle/2.)):
				if image.save_png(out.path_join("tilt-%02d.png"%row))!=OK:
					print("FAIL saving tilt ",id," ",i)
					failures+=1
			if args.has("sample") and summit and id==44 and i==31:
				if image.save_png(out.path_join("bloom.png"))!=OK:
					print("FAIL saving tilt ",id," ",i)
					failures+=1
			if args.has("sample") and id==54 and i in [13,15,29,93]:
				image.save_png(out.path_join("pose-%02d.png"%i))
			if box.size.x==0 or box.size.y==0:
				print("EMPTY ",id," ",i)
				failures+=1
			elif min(box.position.x,box.position.y,w-box.end.x,h-box.end.y)<1:
				if not clips.has(id):clips[id]=[]
				clips[id].append(i)
				if clips[id].size()<=1:image.save_png(out+"/clip%03d.png"%id)
			seq.append([snappedf((box.get_center().x-w*.5)*scale,.001),snappedf((h*.5-box.get_center().y)*scale,.001),snappedf(box.size.x*scale,.001),snappedf(box.size.y*scale,.001)])
			count+=1
			await process_frame
		data[names[id]]=seq
		if minimum<.495:small[id]=snappedf(minimum,.01)
		print("LENS ",id," ",names[id]," span ",snappedf(peak,.001)," min ",snappedf(minimum,.001)," margin ",series_edge)
		total+=1
	var record:=FileAccess.open(out+"/silhouettes.json",FileAccess.WRITE)
	record.store_string(JSON.stringify(data))
	record.close()
	print("LENS_MIN_MARGIN ",edge)
	print("LENS_CLIPPED ",clips)
	print("LENS_SMALL ",small)
	view.queue_free()
	for i in 5:await process_frame
	print("COAST_LENS_DONE models=",total," frames=",count," clipped=",clips.size()," failures=",failures)
	quit(1 if failures or clips.size() else 0)
