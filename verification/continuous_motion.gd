extends SceneTree

## 30 Hz regression limits for the measured idle/walk/run sequence.
## These are continuity guardrails, not a visual-quality score.
const MAX_STEP_DEG := 35.0
const MAX_IDLE_WRAP_DEG := 2.0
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
	var frames := 0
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
		rig._phase = 0.0
		rig._soft_phase = 0.0
		rig._ear_phase = 0.0
		rig._idle_time = 0.0
		rig._fidget_timer = 100.0
		var previous := {}
		var peak := 0.0
		var worst := ""
		var seam := 0.0
		for i in 420:
			var clip := &"Idle" if i < 132 or i >= 360 else (&"Walk" if i < 222 or i >= 300 else &"Run")
			var before: float = rig._phase
			model.pose(Vector3(0,0,1), clip, 1.0/30)
			if model._animation != null and model._animation.has_animation(clip):
				model._animation.advance(1.0/30)
			check(rig.transform.is_finite(), name + " invalid root")
			for j in rig._joints:
				var q: Quaternion = rig._skeleton.get_bone_pose_rotation(j.index)
				check(q.is_normalized() and q.is_finite(),name+" invalid pose")
				var angle := rad_to_deg(q.angle_to(previous.get(j.index,q)))
				if i >= 30 and angle > peak:
					peak = angle
					worst = "%s@%d" % [j.role,i]
				if i < 132 and before > rig._phase:
					seam = maxf(seam, angle)
				previous[j.index] = q
			frames += 1
		check(not previous.is_empty(), name+" no tracked joints")
		check(peak <= MAX_STEP_DEG, name+" excessive rotation at "+worst)
		check(seam <= MAX_IDLE_WRAP_DEG, name+" idle loop jump")
		print("TRACE ",record.dex_no," ",peak," ",worst," ",seam)
		sprite.free()
	check(count == 151 and frames == 63420, "incomplete roster")
	print("TOTAL ",count," frames=",frames," failed=",failed)
	quit(1 if failed else 0)
