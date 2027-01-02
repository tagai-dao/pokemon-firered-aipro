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
	_reverse(walker, rig)
	_stop_mid_turn(walker)
	walker.free()
	await preload("compact.gd").settle(self)
	print("BRAKING_DONE phases=48 failed=",failed," worst=",worst)
	quit(int(failed))


# Exercise the abrupt direction change of the side-by-side follower on a
# flat lane. Sweep gait phase before the turn, independent of instance IDs.
func _reverse(walker: Walker, rig: Dictionary) -> void:
	var visual = walker._model_visual
	var motion = visual._motion
	var worst := 0.0
	var max_step := 0.0
	var min_support := 30
	var max_height := 0.0
	var max_yaw := 0.0
	for approach in [4.0, 7.0]:
		var clip := &"Walk" if approach < 5.0 else &"Run"
		for phase in 48:
			walker.position = Vector3.ZERO
			motion._fidget_timer = 5.0
			for i in 54:
				if i == 41:
					motion._phase = TAU * phase / 48.0
				walker.position.x += approach / FPS
				visual.pose(Vector3.RIGHT, clip, 1.0 / FPS)
			sample(walker, rig)
			# The moving formation in walking_pair.gd approaches the new
			# shoulder at 4.34 / s after its target reverses at 7 m/s.
			var speed: float = 7.0 - 4.34 * (0.72 + (approach + 7.0) * (0.043 - 1.0 / FPS))
			var travel := 0.0
			var support := 0
			for i in 30:
				var before: float = visual._heading
				walker.position.x -= speed / FPS
				visual.pose(Vector3.LEFT, &"Run" if speed > 5.0 else &"Walk", 1.0 / FPS)
				var f := sample(walker, rig)
				max_yaw = maxf(max_yaw, absf(angle_difference(before, visual._heading)))
				max_height = maxf(max_height, f.height)
				# Bound the actual displacement even while the foot is raised.
				max_step = maxf(max_step, f.slip / FPS)
				if f.planted and absf(f.height) <= BAND:
					support += 1
					travel += f.slip / FPS
				if i == 5:
					expect(f.alignment > 0.8, "facing the return direction")
				speed += (7.0 - speed) * 4.34 / FPS
			worst = maxf(worst, travel)
			min_support = mini(min_support, support)
			expect(travel <= 0.58, "pivot support travel at phase " + str(phase))
	expect(min_support >= 12 and max_height < 0.11, "short pivot with sustained ground contact")
	expect(max_step < 0.23 and max_yaw < PI / 4, "no single-frame foot or heading jump")
	print("PIVOT_DONE phases=96 worst=", worst, " max_step=", max_step, " max_yaw_deg=",
			rad_to_deg(max_yaw), " min_support=", min_support, " max_height=", max_height)


func _stop_mid_turn(walker: Walker) -> void:
	var visual = walker._model_visual
	for stop_at in [1, 3, 6, 10]:
		for i in 42:
			walker.position.x += 7.0 / FPS
			visual.pose(Vector3.RIGHT, &"Run", 1.0 / FPS)
		var previous := 0.0
		var descending := false
		var lifted := false
		for i in 30:
			if i < stop_at:
				walker.position.x -= 7.0 / FPS
				visual.pose(Vector3.LEFT, &"Run", 1.0 / FPS)
			else:
				visual.pose(Vector3.LEFT, &"Idle", 1.0 / FPS)
			var lift: float = visual._motion._landing_lift
			if lift > 0.001:
				lifted = true
			if lift < previous - 0.001:
				descending = true
			expect(not descending or lift <= previous + 0.001, "stopping mid-turn cannot trigger a second landing")
			previous = lift
		expect(lifted and descending and previous < 0.001, "settled after an interrupted turn")
	print("PIVOT_STOP cases=4")
