extends SceneTree
## Run from the repository root:
## godot --headless --fixed-fps 60 --path project --script ../verification/companion_motion.gd
## Optional arguments after -- are "short" (reverse as Shift is pressed),
## "green" (alternate trainer), "trace" (positions), and Pikachu or Rhyhorn/Tauros/Vaporeon/Flareon.
## Contact here means the lowest sampled foot vertex lies within 3 cm of
## the actor's floor anchor on this flat route. Slip is the mean horizontal
## speed of that vertex during contact. Planted slip excludes touchdown frames
## where the point was still airborne in the previous frame.

const FPS := 60.0
const BAND := 0.03

var failed := false


func expect(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ", label)
		failed = true


func _initialize() -> void:
	call_deferred("run")


func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


# Work with vertices rather than bone pivots (the ankle is above the shoe sole).
# Keep the binding indices and weights to compare the same point across frames.
func joint_name(skel: Skeleton3D, index: int) -> String:
	return String(skel.get_bone_name(index)).split(" ", false)[-1]


func joint_index(skel: Skeleton3D, label: String) -> int:
	for i in skel.get_bone_count():
		if joint_name(skel, i) == label:
			return i
	return -1


func foot_vertices(model: Node3D, skel: Skeleton3D) -> Array:
	var surfaces := []
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not mesh.is_visible_in_tree() or not mesh.skin or mesh.get_node(mesh.skeleton) != skel:
			continue
		var bone_ids := PackedInt32Array()
		var feet := []
		for i in mesh.skin.get_bind_count():
			var bone := mesh.skin.get_bind_bone(i)
			if bone < 0:
				bone = skel.find_bone(mesh.skin.get_bind_name(i))
			bone_ids.append(bone)
			if bone >= 0 and joint_name(skel, bone) in ["StepLeft","StepRight","HindLeft","HindRight","LFoot", "RFoot", "LToe", "RToe", "LToeA", "LToeB", "LToeC", "RToeA", "RToeB", "RToeC"]:
				feet.append(i)
		for s in mesh.mesh.get_surface_count():
			var a := mesh.mesh.surface_get_arrays(s)
			var vertices: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var bones = a[Mesh.ARRAY_BONES]
			var weights = a[Mesh.ARRAY_WEIGHTS]
			if bones == null or weights == null:
				continue
			var stride := int(bones.size() / vertices.size())
			var points := []
			for v in vertices.size():
				var binds := PackedInt32Array()
				var factors := PackedFloat32Array()
				var foot := false
				for k in stride:
					var j := v * stride + k
					if weights[j] <= 0:
						continue
					binds.append(bones[j])
					factors.append(weights[j])
					if bones[j] in feet:
						foot = true
				if foot:
					points.append([vertices[v], binds, factors])
			if not points.is_empty():
				surfaces.append([mesh, bone_ids, points])
	return surfaces


func sample(actor, rig: Dictionary) -> Dictionary:
	var skel: Skeleton3D = rig.skeleton
	var model = actor._model_visual
	var current := PackedVector3Array()
	var low := INF
	var index := -1
	for surface in rig.surfaces:
		var mesh: MeshInstance3D = surface[0]
		var transforms: Array[Transform3D] = []
		for i in surface[1].size():
			transforms.append(mesh.global_transform * skel.get_bone_global_pose(surface[1][i]) * mesh.skin.get_bind_pose(i))
		for point in surface[2]:
			var pos := Vector3.ZERO
			for k in point[1].size():
				pos += (transforms[point[1][k]] * point[0]) * point[2][k]
			if pos.y < low:
				low = pos.y
				index = current.size()
			current.append(pos)
	var velocity: Vector3 = (actor.global_position - rig.previous) * FPS
	velocity.y = 0.0
	var sole_velocity: Vector3 = (current[index] - rig.points[index]) * FPS if not rig.points.is_empty() else Vector3.ZERO
	var planted: bool = not rig.points.is_empty() and absf(rig.points[index].y - rig.previous.y) <= BAND
	sole_velocity.y = 0.0
	rig.previous = actor.global_position
	rig.points = current
	var heading: Vector3 = Vector3.BACK.rotated(Vector3.UP, model._heading)
	var phase: float = model._motion._phase
	var clip := str(model._clip)
	if not clip.is_empty() and model._animation:
		phase = TAU * model._animation.current_animation_position / maxf(0.001, model._animation.current_animation_length)
	else:
		clip = "procedural"
	var result := {"speed": velocity.length(), "height": low - actor.global_position.y,
		"slip": sole_velocity.length(), "alignment": heading.dot(velocity.normalized()),
		"phase": phase, "clip": clip, "planted": planted}
	if rig.quad:
		result.quad = true
		return result
	for bone in ["LFoot", "RFoot", "LHand", "RHand"]:
		var offset: Vector3 = skel.to_global(skel.get_bone_global_pose(joint_index(skel, bone)).origin) - actor.global_position
		result[bone] = offset.dot(heading)
	return result


func report(label: String, frames: Array) -> float:
	if frames[0].get("quad", false):
		var contacts := 0
		var drift := 0.0
		var travel := 0.0
		var bottom := INF
		for f in frames:
			bottom = minf(bottom,f.height)
			if f.planted and absf(f.height)<=BAND:
				contacts += 1
				drift += f.slip
				travel += f.speed
		print("PAWS ",label," contacts=",contacts,"/",frames.size()," bottom=",bottom," slip_mps=",drift/maxi(1,contacts)," speed=",travel/maxi(1,contacts))
		expect(contacts > 0 and bottom > -0.05, label + " paw contact")
		# Use the same 0.5 m/s drift threshold reported for bipeds below.
		expect(drift <= 0.5 * contacts, label + " mean planted paw drift exceeds 0.5 m/s")
		return 0.0
	var clips := {}
	var contact := 0
	var slip := 0.0
	var planted := 0
	var sustained := 0.0
	var backwards := 0
	var drifts := 0
	var speed := 0.0
	var phase := 0.0
	var heights := []
	var low := INF
	var high := -INF
	var min_hand := INF
	var max_hand := -INF
	var opposite := 0
	var active := 0
	for i in frames.size():
		var f: Dictionary = frames[i]
		clips[f.clip] = clips.get(f.clip, 0) + 1
		if f.speed > 1.0 and f.alignment < -0.5:
			backwards += 1
		speed += f.speed
		heights.append(f.height)
		if absf(f.height) <= BAND:
			contact += 1
			slip += f.slip
			drifts += int(f.slip > 0.5)
			if f.planted:
				planted += 1
				sustained += f.slip
		if i > 0:
			phase += angle_difference(frames[i - 1].phase, f.phase)
		low = minf(low, f.LFoot - f.RFoot)
		high = maxf(high, f.LFoot - f.RFoot)
		min_hand = minf(min_hand, f.LHand - f.RHand)
		max_hand = maxf(max_hand, f.LHand - f.RHand)
		if absf(f.LFoot - f.RFoot) > 0.02:
			active += 1
			opposite += int((f.LFoot - f.RFoot) * (f.LHand - f.RHand) < 0.0)
	heights.sort()
	var n := frames.size()
	var cadence := phase * FPS / (n - 1)
	var slip_text := "%.3f m/s" % (slip / contact) if contact > 0 else "n/a"
	var planted_text := "%.3f m/s" % (sustained / planted) if planted > 0 else "n/a"
	print("%s frames=%d clips=%s speed=%.3f m/s backwards=%d phase=%.2f rad/s feet=%.3f..%.3f hands=%.3f..%.3f opposite=%d/%d sole[min,median,max]=%.3f,%.3f,%.3f m contact=%d drift=%d slip=%s planted=%d planted_slip=%s" % [
		label, n, clips, speed / n, backwards, cadence, low, high, min_hand, max_hand, opposite, active,
		heights[0], heights[n / 2], heights[-1], contact, drifts, slip_text, planted, planted_text])
	expect(contact > 0 and heights[0] > -0.05, label + " makes ground contact without severe clipping")
	if label.ends_with("stop"):
		expect(speed / n < 0.1, label + " comes to rest")
	else:
		expect(speed / n > 2.0 and backwards <= 2, label + " travels facing forward")
		expect(low < -0.02 and high > 0.02, label + " alternates feet")
		expect(min_hand < 0 and max_hand > 0, label + " alternates arms")
		expect(active > 0 and opposite >= active * 0.8, label + " swings opposite hand and foot together")
	return cadence


func transition_report(label: String, frames: Array) -> void:
	var contact := 0
	var sustained := 0
	var drift := 0.0
	var peak := 0.0
	for f in frames:
		if absf(f.height) <= BAND:
			contact += 1
			if f.planted:
				sustained += 1
				drift += f.slip / FPS
				peak = maxf(peak, f.slip)
	print("%s frames=%d contact=%d sustained=%d sole_travel=%.3f m peak=%.3f m/s" % [
		label, frames.size(), contact, sustained, drift, peak])
	expect(sustained > 0 and is_finite(drift), label + " has measurable support")
	# Fixed 60 Hz routes only. These ceilings detect regressions, not visual quality.
	if OS.get_cmdline_user_args().has("Pikachu") and label.begins_with("companion "):
		var ceiling := 0.58 if label.ends_with("turn_in") else 0.24
		expect(drift <= ceiling, label + " exceeds support travel budget")


func run() -> void:
	var game = root.get_node("Game")
	var debug = root.get_node("Debug")
	debug.no_trainers = true
	debug.no_encounters = true
	debug.fps_on = false
	debug.save_slot = 0
	seed(5151)
	var args := OS.get_cmdline_user_args()
	game.state.player_gender = "green" if args.has("green") else "red"
	var world := load("res://scenes/world/overworld.tscn") as PackedScene
	if world == null:
		printerr("Cannot load companion test scene")
		quit(1)
		return
	await game.start_checkpoint("pallet")
	root.get_node("Clock").set_time(0, 12, 0)
	var player = game.get_player()
	# The lab's rear wall reaches z=-0.98. Use the clear east-west lane
	# through the same plaza for the full run and return with both colliders.
	player.global_position = Vector3(-10.7, 0, -2.28)
	for arg in args:
		if not arg.begins_with("--") and arg not in ["green", "short", "trace"]:
			game.party[0] = load("res://scripts/stats/mon.gd").create(arg, 5)
			game.party[0].owner = "player"
	var buddy = await game.send_out(0, player.global_position + Vector3.LEFT)
	if not is_instance_valid(buddy):
		printerr("No companion available")
		quit(1)
		return
	for i in 60:
		await process_frame
	var actors := [player, buddy]
	var rigs := []
	for actor in actors:
		var model = actor._model_visual
		var skeletons: Array = model.find_children("*", "Skeleton3D", true, false) if is_instance_valid(model) else []
		if not is_instance_valid(model) or skeletons.is_empty():
			printerr("Missing rig for ", actor.name)
			quit(1)
			return
		var skel := skeletons[0] as Skeleton3D
		print("RIG ", model._motion.get_child(0).scene_file_path, " bones=", skel.get_bone_count(), " height=", model.display_height)
		var surfaces := foot_vertices(model, skel)
		var quad := ["StepLeft","StepRight","HindLeft","HindRight"].all(func(b): return joint_index(skel,b)>=0)
		if surfaces.is_empty() or (not quad and ["LHand", "RHand", "LFoot", "RFoot"].any(func(b): return joint_index(skel, b) < 0)):
			printerr("Missing paired foot and hand or step and hind joints")
			quit(1)
			return
		rigs.append({"quad":quad, "skeleton": skel, "surfaces": surfaces, "points": PackedVector3Array(), "previous": actor.global_position})
		sample(actor, rigs[-1])
	var traces := [[], []]
	var reverse_at := 120 if args.has("short") else 225
	var stop_at := 190 if args.has("short") else 330
	var min_distance := INF
	var pushed := 0
	var lag := 0.0
	key(KEY_RIGHT, true)
	for i in stop_at + 110:
		if i == 120:
			key(KEY_SHIFT, true)
		if i == reverse_at:
			key(KEY_RIGHT, false)
			key(KEY_LEFT, true)
		if i == stop_at:
			key(KEY_LEFT, false)
			key(KEY_SHIFT, false)
		await process_frame
		for j in actors.size():
			traces[j].append(sample(actors[j], rigs[j]))
		if i >= reverse_at and i < stop_at:
			min_distance = minf(min_distance, player.global_position.distance_to(buddy.global_position))
			if absf(buddy.velocity.x) < 0.1 and traces[1][-1].speed > 5.0:
				pushed += 1
			lag = buddy.global_position.x - player.global_position.x
		if args.has("trace") and (i % 15 == 0 or i in [119, reverse_at - 1, stop_at - 1]):
			print("frame ", i, " player=", player.global_position, " buddy=", buddy.global_position, " velocity=", buddy.velocity.x, " facing=", buddy.facing.x, " sprint=", buddy.combat.sprinting)
	print("turn minimum_distance=%.3f m pushed_frames=%d final_lag=%.3f m" % [min_distance, pushed, lag])
	expect(pushed <= 1 and lag > 0.5, "turn avoids pushing the companion ahead of the trainer")
	for j in actors.size():
		var label := "trainer" if j == 0 else "companion"
		var walk := report(label + " walk", traces[j].slice(45, 120))
		if reverse_at > 120:
			var run_cadence := report(label + " run", traces[j].slice(165, reverse_at))
			if not rigs[j].quad: expect(run_cadence > walk, label + " cadence increases while running")
		transition_report(label + " turn_in", traces[j].slice(reverse_at, reverse_at + 30))
		report(label + " reverse", traces[j].slice(reverse_at + 30, stop_at))
		transition_report(label + " braking", traces[j].slice(stop_at, stop_at + 60))
		report(label + " stop", traces[j].slice(stop_at + 60))
	if not failed:
		print("PASS walk, run, reverse and stop")
	unload_current_scene()
	await process_frame
	await load("res://scripts/async_assets.gd").release_abandoned()
	await preload("compact.gd").settle(self)
	quit(1 if failed else 0)
