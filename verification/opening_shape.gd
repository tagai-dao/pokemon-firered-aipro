extends "close_check.gd"
## Sample the actual posed surfaces in the field rig's local space.
## Compare each vertex in 26 view directions. This expensive survey is
## done offline. The combat camera receives only the outermost samples.
var directions:=PackedVector3Array()

func _run()->void:
	out=opts[0]
	load("res://scripts/state/save_game.gd").enabled=false
	actor=load("res://scripts/aipro_model_visual.gd")
	var dex:=load("res://scripts/dex.gd")
	var names:={}
	for species in dex.all_species():
		var id:=int(dex.species(species).get("dex_no",0))
		if id>=1 and id<=151:names[id]=String(species)
	for x in [-1,0,1]:
		for y in [-1,0,1]:
			for z in [-1,0,1]:
				if x or y or z:directions.append(Vector3(x,y,z))
	take=true
	_build()
	stage.size=Vector2i(164,164)
	stage.msaa_3d=Viewport.MSAA_DISABLED
	var numbers:=PackedStringArray()
	var limit:=5
	for arg in opts:
		if arg.begins_with("only="):numbers=arg.substr(5).split(",")
		if arg.begins_with("samples="):limit=clampi(int(arg.substr(8)),1,10)
	for number in range(1,152):
		if numbers.size() and not str(number) in numbers:continue
		await _measure(number,names[number],limit)
	var file:=FileAccess.open(out.path_join("extrema.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(results)+"\n")
	file.close()
	print("COMPLETE silhouettes=",results.size()," failures=",failures)
	await preload("compact.gd").settle(self)
	quit(failures)

func _measure(id:int,label:String,limit:int)->void:
	var pawn:=CharacterBody3D.new()
	pawn.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	stage.add_child(pawn)
	var sprite:=Sprite3D.new()
	pawn.add_child(sprite)
	var visual:Node3D=actor.attach(sprite,label,1.,false,true)
	if not check(is_instance_valid(visual) and visual._model_ready,label,"load"):
		pawn.free()
		return
	visual.set_process(false)
	if visual._close_mesh:visual._close_mesh.choose(true)
	var motion:Node3D=visual._motion
	motion._phase=0.
	motion._idle_time=0.
	motion._fidget_timer=50.
	var edges:=PackedVector3Array()
	var scores:=PackedFloat32Array()
	edges.resize(directions.size())
	scores.resize(directions.size())
	scores.fill(-INF)
	var vertices:=0
	var lo:=Vector3.ONE*INF
	var hi:=-Vector3.ONE*INF
	for t in limit:
		for k in (8 if t==0 else 4):visual.pose(Vector3.BACK,&"Idle",.053)
		await process_frame
		RenderingServer.force_draw(false,.001)
		var inverse:=visual.global_transform.affine_inverse()
		for part:MeshInstance3D in motion.find_children("*","MeshInstance3D",true,false):
			if not part.is_visible_in_tree() or not part.mesh:continue
			var mesh:Mesh=part.bake_mesh_from_current_skeleton_pose() if part.skin else part.mesh
			if not mesh:continue
			var space:=inverse*part.global_transform
			for surface in mesh.get_surface_count():
				var points:PackedVector3Array=space*mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
				vertices+=points.size()
				for point in points:
					lo=lo.min(point)
					hi=hi.max(point)
				for i in directions.size():
					var axis:=directions[i]
					var prior:=scores[i]
					var choice:=edges[i]
					for point in points:
						var score:=point.dot(axis)
						if score>prior:
							prior=score
							choice=point
					edges[i]=choice
					scores[i]=prior
	var units:=[]
	if check(vertices>0 and hi.y>lo.y and lo.is_finite() and hi.is_finite(),label,"bounds"):
		for point in edges:
			var record:=[roundi(point.x*1000.),roundi(point.y*1000.),roundi(point.z*1000.)]
			if not record in units:units.append(record)
		results.append({"id":id,"name":label,"extrema":units,"vertices":vertices})
	print("HULL ",id," ",label," ",vertices," ",units.size()," ",lo," ",hi)
	pawn.free()
