extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var scene := load("res://scenes/npc.tscn") as PackedScene
	var phases := {}
	var actors := []
	for i in 8:
		var actor = scene.instantiate()
		actor.model_override = "lets_go_camper"
		actor.position.x = i * 2.0
		root.add_child(actor)
		actor.set_physics_process(false)
		actor.set_process(false)
		actors.append(actor)
		var visual = actor._field_visual
		var anim: AnimationPlayer = visual._animation
		anim.advance(0.0)
		var phase := anim.current_animation_position / anim.current_animation_length
		if anim.current_animation != "Idle" or not is_equal_approx(phase, visual._idle_phase):
			printerr("Wrong initial phase ", i, " ", phase, " expected ", visual._idle_phase)
			quit(1)
			return
		phases[int(phase * 32)] = true
	if phases.size() < 5:
		printerr("Idle phases clustered ", phases)
		quit(1)
		return
	for actor in actors:
		var visual = actor._field_visual
		var anim: AnimationPlayer = visual._animation
		for frame in 30:
			actor.position.z += 0.035
			actor._pose_field_visual(1.0 / 60.0, true)
			anim.advance(1.0 / 60.0)
		if anim.current_animation != "Walk":
			quit(1)
			return
		actor._pose_field_visual(1.0 / 60.0, false)
		anim.advance(0.0)
		if anim.current_animation != "Idle" or not is_equal_approx(anim.current_animation_position / anim.current_animation_length, visual._idle_phase):
			quit(1)
			return
		actor.free()
	print("TRAINER GROUP PASS actors=8 phase bins=", phases.size(), " idle-walk-idle")
	quit()
