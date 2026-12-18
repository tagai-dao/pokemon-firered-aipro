extends SceneTree

func _initialize():
	var manifest := ProjectSettings.globalize_path("res://").path_join("../tools/animation/optimized.json")
	var rows: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(manifest))
	assert(not rows.is_empty())
	for item in rows:
		var path: String = "res://assets/aipro_3d/" + item
		assert(FileAccess.get_sha256(path) == rows[item][2], path)
		var packed := load(path) as PackedScene
		assert(packed != null, path)
		var scene := packed.instantiate()
		var meshes := scene.find_children("*", "MeshInstance3D", true, false)
		if scene is MeshInstance3D:
			meshes.append(scene)
		assert(not meshes.is_empty(), path)
		if item == "kanto/136.glb":
			var body := scene.find_child("Object_86_baked", true, false) as MeshInstance3D
			assert(body and body.mesh.get_aabb().position.y >= -0.001, path)
		var fire := {}
		for node in meshes:
			var mesh := (node as MeshInstance3D).mesh
			assert(mesh and mesh.get_surface_count() > 0, path)
			assert(mesh.get_aabb().is_finite(), path)
			for i in mesh.get_surface_count():
				var mat := mesh.surface_get_material(i) as BaseMaterial3D
				if mat and mat.resource_name.begins_with("Fire") and item in ["kanto/78.glb","kanto/126.glb"]:
					assert(mat.albedo_texture == null and mat.albedo_color.r > 0.9, path)
					assert(mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED, path)
					fire[mat.resource_name] = true
		if item in ["kanto/78.glb","kanto/126.glb"]:
			assert(fire.size() == 2, path)
		scene.free()
	print("PASS Godot imports ", rows.size())
	quit()
