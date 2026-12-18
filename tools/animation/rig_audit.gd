extends SceneTree
# Offline diagnostics. Inspect existing imported assets with production pose code.
var output: String
var visual
var stream: FileAccess

func _initialize():
	call_deferred("run")

func run():
	output = OS.get_cmdline_user_args()[0]
	visual = load("res://scripts/aipro_model_visual.gd")
	var roster := FileAccess.open("res://../tools/animation/roster-review.csv", FileAccess.READ)
	if not roster:
		roster = FileAccess.open(ProjectSettings.globalize_path("res://")+"../tools/animation/roster-review.csv", FileAccess.READ)
	roster.get_csv_line()
	while not roster.eof_reached():
		var row := roster.get_csv_line()
		if row.size()<3: continue
		var id := int(row[0])
		if OS.get_cmdline_user_args().size()>1 and id!=int(OS.get_cmdline_user_args()[1]): continue
		inspect(id,row[1].get_file(),row[2])
	quit()

func inspect(id:int,file:String,species:String):
	var actor := CharacterBody3D.new()
	root.add_child(actor)
	actor.add_to_group("companion")
	var sprite := Sprite3D.new()
	actor.add_child(sprite)
	var path := "res://assets/aipro_3d/"+("kanto/" if id<=151 else "")+file
	var flight := file=="dragonite_flight.glb"
	var rig
	var model
	var mode := "production"
	if flight:
		rig=load("res://scripts/mount_rig.gd").new()
		assert(rig.setup("Dragonite"))
		actor.add_child(rig)
		model=rig._dragon
	else:
		var edition := ""
		if file=="lets_go_collector_pikachu.glb":
			species="Pikachu"
			edition="ash"
		if file=="lets_go_collector_articuno.glb":
			species="Articuno"
			edition="fossil"
		if file=="lets_go_pikachu.glb": species="Pikachu"
		if file=="lets_go_partner_eevee.glb": species="Eevee"
		rig=visual.attach(sprite,species,1.0,false,true,edition)
		if not rig or rig._motion.get_child(0).scene_file_path!=path:
			if rig: rig.free()
			mode="direct"
			rig=visual.new()
			rig._trainer_gait=id>153 and file!="pidgey.glb"
			rig._motion_profile=&"ground"
			rig._setup(sprite,path,1.0,species in visual.WINGED,id<=151,file.begins_with("lets_go_"),0)
			rig.set_enabled(true)
		model=rig._motion.get_child(0)
		assert(model.scene_file_path==path and rig._enabled,path)
	var parts=[]
	var clips=["Idle","Walk","Run","Swipe","Lunge","Cast","Hurt","IdleReturn"]
	if flight: clips=["Fly"]
	elif rig._trainer_gait: clips=["Idle","Walk","Run","IdleReturn"]
	stream=FileAccess.open(output+"/%d.bin"%id,FileAccess.WRITE)
	stream.store_line(JSON.stringify([id,path,mode,clips]))
	for mesh in model.find_children("*","MeshInstance3D",true,false):
		if not mesh.mesh or not mesh.is_visible_in_tree():continue
		var sk=mesh.get_node_or_null(mesh.skeleton) if mesh.skin else null
		var binds=[]
		if sk:
			for j in mesh.skin.get_bind_count():
				var bone=mesh.skin.get_bind_bone(j)
				if bone<0: bone=sk.find_bone(mesh.skin.get_bind_name(j))
				assert(bone>=0)
				binds.append([bone,mesh.skin.get_bind_pose(j)])
		for j in mesh.mesh.get_surface_count():
			var a=mesh.mesh.surface_get_arrays(j)
			if mesh.mesh.surface_get_primitive_type(j)!=Mesh.PRIMITIVE_TRIANGLES:continue
			var points:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
			var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX]!=null else PackedInt32Array(range(points.size()))
			var skin=sk!=null and a[Mesh.ARRAY_BONES]!=null
			var count=binds.size() if skin else 0
			stream.store_line(JSON.stringify([str(mesh.name),j,points.size(),idx.size(),count,a[Mesh.ARRAY_BONES].size()/points.size() if skin else 0]))
			stream.store_buffer(points.to_byte_array())
			stream.store_buffer(idx.to_byte_array())
			if skin:
				stream.store_buffer(a[Mesh.ARRAY_BONES].to_byte_array())
				stream.store_buffer(a[Mesh.ARRAY_WEIGHTS].to_byte_array())
			parts.append([mesh,sk,binds if skin else []])
	stream.store_line("[]")
	assert(parts.size()>0,path)
	for label in clips:
		var clip=label if label!="IdleReturn" else "Idle"
		var combat=clip in ["Swipe","Lunge","Cast","Hurt"]
		for f in 31:
			if flight:rig.tick(1.0/30,Vector3.BACK,true)
			else:
				if clip in ["Walk","Run"]:actor.position.z+=(0.04 if clip=="Walk" else 0.08)
				rig.pose(Vector3.BACK,clip,1.0/30,f/30.0 if combat else -1.0)
				if rig._animation:rig._animation.advance(1.0/30)
			if f%5:continue
			var inv=actor.global_transform.affine_inverse()
			var matrices=PackedFloat32Array()
			for part in parts:
				if part[2].is_empty():
					append_matrix(matrices,inv*part[0].global_transform)
				else:
					var base=inv*part[1].global_transform
					for pair in part[2]:
						append_matrix(matrices,base*part[1].get_bone_global_pose(pair[0])*pair[1])
			stream.store_buffer(matrices.to_byte_array())
	stream.close()
	actor.free()
	print("SAMPLED ",id," ",mode)

func append_matrix(values:PackedFloat32Array,t:Transform3D):
	for v in [t.basis.x,t.basis.y,t.basis.z,t.origin]:
		values.append(v.x)
		values.append(v.y)
		values.append(v.z)
