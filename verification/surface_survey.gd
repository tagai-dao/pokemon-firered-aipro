extends SceneTree
func _initialize()->void:
	var rootdir:="res://assets/aipro_3d/"
	var subjects:=[]
	for file in DirAccess.get_files_at(rootdir):
		if file.begins_with("lets_go_") and file.ends_with(".glb"):subjects.append(file.get_basename())
	for i in range(1,152):subjects.append("kanto/"+str(i))
	var data:={}
	for id:String in subjects:
		var path:=rootdir+id+".glb"
		if not ResourceLoader.exists(path):continue
		var actor:Node3D=(load(path) as PackedScene).instantiate()
		var skels:=actor.find_children("*","Skeleton3D",true,false)
		var bones:=PackedStringArray()
		if skels.size()>0:
			var sk:Skeleton3D=skels[0]
			for i in sk.get_bone_count():bones.append(sk.get_bone_name(i))
		var surfaces:=[]
		var tris:=0
		var vertices:=0
		for part:MeshInstance3D in actor.find_children("*","MeshInstance3D",true,false):
			if not part.mesh:continue
			for idx in part.mesh.get_surface_count():
				var a:=part.mesh.surface_get_arrays(idx)
				var m:=part.get_active_material(idx)
				var n:=PackedStringArray()
				for j in a.size():
					if a[j]!=null:n.append(str(j))
				var uvw:=String(m.resource_name) if m else ""
				var tv:int=part.mesh.surface_get_array_len(idx)
				var ti:=int(part.mesh.surface_get_array_index_len(idx)/3.)
				surfaces.append([part.name,idx,uvw,tv,ti,",".join(n),part.mesh.get_blend_shape_count(),str(part.get_aabb().size)])
				vertices+=tv
				tris+=ti
		data[id]={"bones":bones,"parts":surfaces,"faces":tris,"vertices":vertices}
		actor.free()
	var log:=FileAccess.open(OS.get_cmdline_user_args()[0].path_join("cast.json"),FileAccess.WRITE)
	log.store_string(JSON.stringify(data,"\t"))
	log.close()
	print("CAST ",data.size())
	quit()
