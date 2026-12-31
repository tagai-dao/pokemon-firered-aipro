extends "live_activities.gd"
## Measure the visible silhouette in the actual presentation viewport. The
## mask is temporary and used only for sizing. Always restore camera layers
## before recording an illustration of a card or party.
const MASK := 1<<17
var stage:SubViewport
var lens:Camera3D
var show:SubViewportContainer
var report:={}
var fit:=false
var labels:={}
var zoom:=false

func _run()->void:
	ProjectSettings.set_setting("aipro/league_online_enabled",false)
	_boot()
	fit=args.has("size")
	zoom=not args.has("quick")
	var dex:=load("res://scripts/dex.gd")
	for species in dex.all_species():
		var n:=int(dex.species(species).get("dex_no",0))
		if n>=1 and n<=151:labels[n]=str(species)
	var order:=range(1,152)
	for arg in args:
		if arg.begins_with("only="):
			order.clear()
			for num in arg.substr(5).split(","):order.append(int(num))
	var chunk:=0
	while chunk<order.size():
		var batch:Array=order.slice(chunk,mini(chunk+6,order.size()))
		await _cast(batch)
		var record:=FileAccess.open(out.path_join("bounds.json"),FileAccess.WRITE)
		record.store_string(JSON.stringify(report,"\t")+"\n")
		record.close()
		chunk+=batch.size()
	print("PODIUM ",report.size()," / ",order.size()," failures=",errors)
	await _end()

func _cast(ids:Array)->void:
	var setup:Dictionary=game.CHECKPOINTS.league_final.duplicate(true)
	setup.party=[]
	for id in ids:
		setup.party.append([labels[id],61])
	game._apply_checkpoint(setup)
	show=load("res://scripts/coast/honour_stage.gd").new()
	show.nominal=fit or args.has("nominal")
	root.add_child(show)
	if not check(show.setup(game.state.party.duplicate()),"hall load "+str(ids)):
		show.free()
		return
	show.set_process(false)
	stage=show.stage
	lens=show.camera
	lens.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	lens.attributes=null
	if fit:
		show.stretch=false
		stage.size=Vector2i(364,292)
		lens.projection=Camera3D.PROJECTION_ORTHOGONAL
		lens.size=3.78
	else:
		stage.msaa_3d=Viewport.MSAA_DISABLED
	await process_frame
	for i in ids.size():
		var id:int=ids[i]
		var actor:Node3D=show.rigs[i]
		show.reveal(i)
		var r:=Rect2i()
		var masks:=[]
		_flag(actor,true)
		for t:float in ([.02,.43,1.32,2.064,2.57,3.178] if zoom else [.116,1.81,3.027]):
			show.age=t
			show._process(.028)
			if fit:
				var slot:Node3D=show.seats[i]
				slot.scale=Vector3.ONE
				slot.position=Vector3.ZERO
				slot.rotation.y=lerpf(.331,-.312,t/3.18)
				lens.look_at_from_position(Vector3(.0,1.265,6.42),Vector3(0.,.586,0.))
			await process_frame
			var box:=_silhouette()
			if check(box.has_area(),"mask "+str(id)):
				r=r.merge(box) if r.has_area() else box
				masks.append(_coords(box))
		_flag(actor,false)
		var data:={"name":str(labels[id]),"frames":masks,"bounds":_coords(r)}
		if fit:
			var step:=lens.size/float(stage.size.y)
			var center:=Vector2(stage.size)*.5
			data.measure=[roundi((r.position.x-center.x)*step*1000.),roundi((r.end.x-center.x)*step*1000.),roundi((center.y-r.position.y)*step*1000.+586.),roundi((center.y-r.end.y)*step*1000.+586.)]
		else:
			data.safe=r.position.x>8 and r.position.y>6 and r.end.x<stage.size.x*.598 and r.end.y<stage.size.y-8
			if not data.safe:print("CROP ",id," ",r)
			show.age=1.149
			show._process(.024)
			_capture("award-%03d"%id)
		report[str(id)]=data
		print("PORTRAIT ",id," ",labels[id]," ",data.get("measure",data.bounds))
	if not fit:
		show.reveal(-1)
		show.age=1.159
		show._process(.039)
		await process_frame
		_capture("team-%03d"%ids[0])
		for i in ids.size():
			var rig:Node3D=show.rigs[i]
			_flag(rig,true)
			var r:=_silhouette()
			report[str(ids[i])]["group"]=_coords(r)
			check(r.has_area(),"party "+str(ids[i]))
			_flag(rig,false)
	show.free()
	await process_frame

func _coords(r:Rect2i)->Array:
	return [r.position.x,r.position.y,r.end.x,r.end.y]

func _flag(rig:Node3D,active:bool)->void:
	for part:MeshInstance3D in rig.get_node("Motion").find_children("*","MeshInstance3D",true,false):
		if active:part.layers|=MASK
		else:part.layers&=~MASK

func _silhouette()->Rect2i:
	var keep:=lens.cull_mask
	lens.cull_mask=MASK
	stage.transparent_bg=true
	lens.reset_physics_interpolation()
	lens.force_update_transform()
	RenderingServer.force_draw(false,.001)
	var src:=stage.get_texture().get_image()
	var rect:=src.get_used_rect()
	lens.cull_mask=keep
	stage.transparent_bg=false
	return rect

func _capture(id:String)->void:
	show.label.elapsed=1.
	show.label.queue_redraw()
	RenderingServer.force_draw(false,.0001)
	var src:=root.get_texture().get_image()
	check(src.save_webp(out.path_join(id+".webp"),true,.934)==OK,id)
