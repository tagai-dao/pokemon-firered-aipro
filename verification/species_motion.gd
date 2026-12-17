extends SceneTree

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
	var animated := 0
	for name in species:
		var record: Variant = species[name]
		if not record is Dictionary or int(record.get("dex_no", 0)) not in range(1, 152):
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
		if rig._skeleton != null and rig._skeleton.name == &"FieldSkeleton":
			verify_skin(rig._skeleton, name)
		var changed := {}
		var roles := {}
		for pose in [&"Idle", &"Walk", &"Run", &"Attack", &"Hurt"]:
			var start := {}
			var motion := false
			for frame in 24:
				model.pose(Vector3.FORWARD, pose, 1.0 / 30, frame / 23.0 if pose in [&"Attack", &"Hurt"] else -1.0)
				if model._animation != null and model._animation.has_animation(pose):
					model._animation.advance(1.0 / 30)
				check(rig.transform.is_finite(), name + " nonfinite root")
				for j in rig._joints:
					var q: Quaternion = rig._skeleton.get_bone_pose_rotation(j.index)
					if frame == 0:
						start[j.index] = q
					elif absf(q.dot(start[j.index])) < 0.999999:
						motion = true
					check(q.is_finite() and q.is_normalized(), name + " invalid rotation")
					if q.angle_to(j.rest) > 0.002 and not changed.has(j.index):
						changed[j.index] = true
						roles[j.role] = roles.get(j.role, 0) + 1
			if not rig._joints.is_empty():
				check(motion, name + " static " + str(pose))
		var dex := int(record.dex_no)
		var expected := {51:["head",3],68:["arm",4],72:["feeler",12],73:["feeler",50],84:["head",2],132:["arm",2],145:["wing",2]}
		if expected.has(dex):
			var e: Array = expected[dex]
			check(roles.get(e[0],0) >= e[1], name + " " + str(roles))
		if dex in [1,6,9,68]:
			check(rig._quadruped == (dex == 1), name + " gait")
		if not changed.is_empty():
			animated += 1
		print("POSE ",dex," ",changed.size()," ",roles)
		# Native clips own the skeleton until the AnimationPlayer releases it.
		if model._animation != null and model._animation.has_animation(&"Hurt"):
			check(model._clip == &"Hurt", name + " native clip")
			model._animation.stop()
			rig.update_pose(&"Idle", 1.0 / 30, -1.0)
		rig.clear_pose()
		for j in rig._joints:
			check(absf(rig._skeleton.get_bone_pose_rotation(j.index).dot(j.rest)) > 0.999999, name + " failed restore")
		sprite.free()
	check(count == 151, "species count")
	check(animated == 151, "joint motion coverage")
	print("TOTAL ",count," animated=",animated," failed=",failed)
	quit(1 if failed else 0)

func verify_skin(sk: Skeleton3D, label: String) -> void:
	var asset := sk.get_parent()
	var original: Node = load(asset.scene_file_path).instantiate()
	preload("res://scripts/field_skin.gd").prepare(original)
	asset.add_child(original)
	original.transform = Transform3D.IDENTITY
	var originals := original.find_children("*","MeshInstance3D",true,false)
	var parts := sk.find_children("*","MeshInstance3D",true,false)
	check(parts.size()==originals.size(), label+" parts")
	var max_error := 0.0
	var total := 0
	for k in parts.size():
		var part := parts[k] as MeshInstance3D
		var source := originals[k] as MeshInstance3D
		check(part.mesh.get_surface_count()==source.mesh.get_surface_count(),label+" surfaces")
		var skin := part.skin
		check(skin != null and part.get_node(part.skeleton)==sk,label+" skin")
		if not skin:
			continue
		var transforms := []
		for b in skin.get_bind_count():
			transforms.append(part.global_transform * sk.get_bone_global_rest(b) * skin.get_bind_pose(b))
		for s in part.mesh.get_surface_count():
			var a := part.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var original_points: PackedVector3Array = source.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			check(v.size()==source.mesh.surface_get_array_len(s),label+" vertex count")
			for j in v.size():
				var pos := Vector3.ZERO
				var sum := 0.0
				for w in 4:
					var index := j*4+w
					var weight: float = a[Mesh.ARRAY_WEIGHTS][index]
					sum += weight
					if weight>0:
						pos += (transforms[a[Mesh.ARRAY_BONES][index]] * v[j])*weight
				if absf(sum-1.0)>0.0001:
					check(false,label+" weight sum")
					break
				max_error = maxf(max_error,pos.distance_to(source.global_transform*original_points[j]))
				total += 1
	print("SKIN ",label," vertices=",total," max_error=",max_error)
	check(total>0 and max_error<0.001,label+" rest error")
	original.free()
