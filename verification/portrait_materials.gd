extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var passed := true
	var candidate := "--candidate" in OS.get_cmdline_user_args()
	# Swap only the two texture resources in this test process. Use the
	# imported game scene, keeping its skeleton, UVs and import settings.
	var keep_alive: Array[Texture2D] = []
	if candidate:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		state.handle_binary_image = GLTFState.HANDLE_BINARY_EMBED_AS_UNCOMPRESSED
		var path := ProjectSettings.globalize_path("res://../verification/round18-007-textures.glb")
		if doc.append_from_file(path, state) != OK or state.get_images().size() != 2:
			printerr("FAIL loading texture candidate")
			quit(1)
			return
		for i in 2:
			var texture: Texture2D = state.get_images()[i]
			var key := "Body1" if i == 0 else "Eye1"
			texture.take_over_path("res://assets/aipro_3d/kanto/7_pm0007_00_%s.jpg" % key)
			keep_alive.append(texture)
	for studio in [false, true]:
		var panel = load("res://scripts/ui/pokemon_model_preview.gd").new()
		panel.studio_portrait = studio
		panel.size = Vector2(360, 360)
		root.add_child(panel)
		if not panel.show_model("Squirtle"):
			quit(1)
			return
		await process_frame
		var found := {}
		for mesh: MeshInstance3D in panel._model.find_children("*", "MeshInstance3D", true, false):
			for idx in mesh.mesh.get_surface_count():
				var mat := mesh.get_active_material(idx)
				var tex: Texture2D
				var eye := false
				if studio and mat is StandardMaterial3D:
					tex = mat.albedo_texture
					eye = mat.metallic_specular > 0.5
				elif not studio and mat is ShaderMaterial:
					tex = mat.get_shader_parameter("albedo_tex")
					eye = mat.get_shader_parameter("is_eye") == true
				if tex == null or not tex.resource_path.contains("pm0007"):
					continue
				print("SURFACE studio=",studio," ",tex.resource_path," ",tex.get_size()," eye=",eye)
				found[tex.resource_path.contains("Eye1")] = eye
				var expected := Vector2(256, 256) if eye else Vector2(512, 256)
				passed = passed and tex.get_size() == expected * (2 if candidate else 1)
		passed = passed and found == {false:false,true:true} and panel.portrait_ready()
		panel.free()
	print("PASS portrait materials" if passed else "FAIL portrait materials")
	quit(0 if passed else 1)
