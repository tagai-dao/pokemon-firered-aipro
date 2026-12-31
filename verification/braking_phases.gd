extends "companion_motion.gd"
## Sample the real skinned sole at different points in the gait cycle.
## A random per-instance phase used to make the U-turn regression intermittent.
class Walker extends CharacterBody3D:
	var _model_visual

func run() -> void:
	var walker := Walker.new()
	root.add_child(walker)
	walker.add_to_group("companion")
	var sprite := Sprite3D.new()
	walker.add_child(sprite)
	var visual = load("res://scripts/aipro_model_visual.gd").attach(sprite, "Pikachu", .7905, false, true)
	walker._model_visual = visual
	var skel = visual.find_children("*", "Skeleton3D", true, false)[0]
	var rig := {"quad":false, "skeleton":skel, "surfaces":foot_vertices(visual,skel), "points":PackedVector3Array(), "previous":Vector3.ZERO}
	var worst := 0.0
	for offset in 48:
		var motion = visual._motion
		motion._phase = TAU * offset / 48.
		motion._fidget_timer = 5.0
		for i in 40:
			walker.position.x -= 7. / FPS
			visual.pose(Vector3.LEFT, &"Run", 1. / FPS)
		sample(walker,rig)
		var travel := 0.0
		var contact := 0
		var peak := 0.0
		for i in 60:
			visual.pose(Vector3.LEFT.rotated(Vector3.UP, PI / 3.), &"Idle", 1. / FPS)
			var f := sample(walker, rig)
			peak = maxf(peak, f.height)
			if f.planted and absf(f.height) <= BAND:
				travel += f.slip / FPS
				contact += 1
		worst = maxf(worst,travel)
		print("BRAKING phase=",offset," support=",contact," drift=",travel)
		expect(contact >= 36 and travel <= .24 and peak < .15 and absf(motion._landing_lift) < .001,"foot support at phase " + str(offset))
	walker.free()
	await preload("compact.gd").settle(self)
	print("BRAKING_DONE phases=48 failed=",failed," worst=",worst)
	quit(int(failed))
