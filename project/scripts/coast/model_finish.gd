extends RefCounted
## Generated with art/coast/roundover.gd from this project's original rigs.
## Only swap a complete set of matching geometry. Keep live materials local.
static func apply(model: Node3D) -> bool:
	if not model.scene_file_path.contains("/kanto/"):return false
	var id := model.scene_file_path.get_file().get_basename().to_int()
	if id not in [132,149,150]:return false
	var parts := model.find_children("*","MeshInstance3D",true,false)
	var selected: Array[ArrayMesh] = []
	for part: MeshInstance3D in parts:
		var src := part.mesh as ArrayMesh
		if not src or src.get_surface_count()!=1 or src.get_blend_shape_count()>0:return false
		var path := "res://assets/coast/bindings/%d_%s.res" % [id,part.name]
		if not ResourceLoader.exists(path):return false
		var m := load(path) as ArrayMesh
		if m==null or m.get_meta("src_vertices",0)!=src.surface_get_array_len(0) or m.get_meta("src_indices",0)!=src.surface_get_array_index_len(0):return false
		var mat := part.get_active_material(0)
		if mat==null or mat.resource_name!=String(m.get_meta("src_material","")):return false
		selected.append(m)
	for i in parts.size():
		var mat:Material=parts[i].get_active_material(0)
		parts[i].mesh=selected[i]
		parts[i].set_surface_override_material(0,mat)
	return true
