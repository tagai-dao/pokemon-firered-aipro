extends SceneTree
## Run with a renderer. Bake actual animated vertices, including the tail tip.

var failed := false

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("CHECK FAILED: ", label)
		failed = true

func run() -> void:
	var model_visual = load("res://scripts/aipro_model_visual.gd")
	var sprites = load("res://scripts/pokemon_sprites.gd")
	var species: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/species.json"))
	var count := 0
	var minimum := INF
	for name in species:
		var record: Variant = species[name]
		if not record is Dictionary or int(record.get("dex_no", 0)) != 112:
			continue
		var sprite := Sprite3D.new()
		root.add_child(sprite)
		var target: float = model_visual.pokemon_height(name, sprites.spec(name).visible_m)
		var model: Node3D = model_visual.attach(sprite, name, target)
		check(is_instance_valid(model), "load model for " + name)
		if not is_instance_valid(model):
			check(false, name + " missing")
			sprite.free()
			continue
		count += 1
		model.set_enabled(true)
		var rig = model._motion
		rig._phase = 0
		for i in 36:
			model.pose(Vector3(0.48,0,1), &"Walk",0.033,-1.0)
			await process_frame
			RenderingServer.force_draw()
			var low := 999.0
			for part: MeshInstance3D in rig.find_children("*","MeshInstance3D",true,false):
				if part.skin == null: continue
				var mesh := part.bake_mesh_from_current_skeleton_pose()
				if mesh == null: continue
				for s in mesh.get_surface_count():
					for vertex in mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
						low = minf(low,(part.global_transform*vertex).y)
			check(low >= -0.001 and low < 0.1 * target, "ground clearance frame %d: %f" % [i, low])
			minimum = minf(minimum, low)
		sprite.free()
	check(count == 1, "expected one dex 112 rig")
	print("GROUND minimum ", minimum, " failed=", failed)
	quit(1 if failed else 0)
