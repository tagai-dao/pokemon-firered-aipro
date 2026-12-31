extends SceneTree
## Read the entrance clearances and local dimensions used by the builder.
func _initialize()->void:
	call_deferred("_run")

func _run()->void:
	var holder:=Node3D.new()
	root.add_child(holder)
	var props:=load("res://scripts/world/props.gd")
	var districts:=load("res://scripts/coast/districts.gd")
	for district in districts.CAMERA:
		if district in districts.TOWNS:continue
		var map:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/"+district+".json"))
		for b in map.get("buildings",[]):
			var inst:Node3D=props.place(holder,b.model,Vector3.ZERO,{"scale":b.get("scale",5.),"rot":b.get("rot",0.),"collide":"box"})
			if not inst:continue
			var inv:=Transform3D(inst.global_basis.orthonormalized(),inst.global_position).affine_inverse()
			var box:=AABB()
			for mi:MeshInstance3D in props.meshes(inst):
				var extent: AABB=(inv*mi.global_transform)*mi.get_aabb()
				box=extent if not box.has_volume() else box.merge(extent)
			print("LOT ",district," ",b.id," center=",box.get_center().snapped(Vector3.ONE*.01)," extent=",box.size.snapped(Vector3.ONE*.01)," entry=",b.get("door_dx",0.))
			inst.free()
	print("COAST_SIZE_DONE")
	quit()
