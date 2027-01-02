extends SceneTree
## From the repo root: godot --headless --fixed-fps 60 --path project --script ../verification/hero_motion.gd
## Optional: -- green for the other trainer.
## The checkpoint disables saving. Only the starting position is placed by the test.

const FPS := 60
const CONTACT_BAND := 0.025 # world units above the player's floor on this flat path
const SETTLE := 24 # skip the first 400 ms of each leg for steady-state statistics

var player: CharacterBody3D
var visual: Node3D
var anim: AnimationPlayer
var skeleton: Skeleton3D
var shoes: MeshInstance3D
var binds := PackedInt32Array()
var vertices: PackedVector3Array
var indices: PackedInt32Array
var weights: PackedFloat32Array
var left: int
var right: int
var hand_l: int
var hand_r: int
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> bool:
	if not ok:
		printerr("FAIL ", what)
		failures += 1
	return ok

func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _bind() -> bool:
	visual = player.find_child("AIPROModel", true, false)
	if not _check(visual != null and visual.is_visible_in_tree(), "visible 3D trainer"):
		return false
	anim = visual.find_child("AnimationPlayer", true, false)
	shoes = visual.find_child("*shoesSkin*", true, false)
	if not _check(anim != null and shoes != null and shoes.skin != null, "trainer animation and shoe mesh"):
		return false
	skeleton = shoes.get_node_or_null(shoes.skeleton)
	if not _check(skeleton != null, "shoe skeleton"):
		return false
	left = skeleton.find_bone("LFoot")
	right = skeleton.find_bone("RFoot")
	hand_l = skeleton.find_bone("LHand")
	hand_r = skeleton.find_bone("RHand")
	if not _check([left, right, hand_l, hand_r].min() >= 0, "paired hand and foot bones"):
		return false
	var arrays := shoes.mesh.surface_get_arrays(0)
	vertices = arrays[Mesh.ARRAY_VERTEX]
	indices = arrays[Mesh.ARRAY_BONES]
	weights = arrays[Mesh.ARRAY_WEIGHTS]
	for i in shoes.skin.get_bind_count():
		var bone := shoes.skin.get_bind_bone(i)
		if bone < 0:
			bone = skeleton.find_bone(shoes.skin.get_bind_name(i))
		if not _check(bone >= 0, "valid shoe bind"):
			return false
		binds.append(bone)
	return _check(vertices.size() > 0 and indices.size() == weights.size() and indices.size() >= vertices.size(), "weighted shoe surface")

# Evaluate the same skinning weights and bone transforms as the live mesh.
# Bone origins alone can move while the shoe rolls over a planted toe.
func _sole() -> PackedVector3Array:
	var poses: Array[Transform3D] = []
	for i in binds.size():
		poses.append(skeleton.get_bone_global_pose(binds[i]) * shoes.skin.get_bind_pose(i))
	var pts := PackedVector3Array()
	pts.resize(vertices.size())
	var stride := int(indices.size() / vertices.size())
	for i in vertices.size():
		var point := Vector3.ZERO
		for j in stride:
			var k := i * stride + j
			if weights[k] > 0.0:
				point += (poses[indices[k]] * vertices[i]) * weights[k]
		pts[i] = skeleton.to_global(point)
	return pts

func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()

func _joint(bone: int) -> Vector3:
	return skeleton.to_global(skeleton.get_bone_global_pose(bone).origin)

# Follow the same vertex in both poses. Return minimum sole height and
# horizontal travel, or -1 for travel if no vertex stayed near the floor.
func _support(before: PackedVector3Array, after: PackedVector3Array, prev_y: float, now_y: float) -> Vector2:
	var y := INF
	var index := -1
	var low := INF
	for i in after.size():
		low = minf(low, after[i].y - now_y)
		var top := maxf(before[i].y - prev_y, after[i].y - now_y)
		if top < y:
			y = top
			index = i
	return Vector2(low, _flat(after[index] - before[index]) if y <= CONTACT_BAND else -1.0)

func _leg(label: String, direction: Vector3, clip: StringName, frames: int) -> void:
	var origin := player.global_position
	var prev := origin
	var before := _sole()
	var target := atan2(direction.x, direction.z)
	var last_yaw := visual.global_rotation.y
	var aligned := 0
	var peak_turn := 0.0
	var spread := Vector2(INF, -INF)
	var contact := 0
	var slide := 0.0
	var travel := 0.0
	var cycles := 0.0
	var previous_phase := 0.0
	var playing := true
	var residual := 0.0
	var steps := 0
	var opposed := 0
	var backward := 0
	var drift := 0.0
	var first_dx := 0.0
	var poses: Array[Vector3] = []
	var floor_range := Vector2(INF, -INF)
	var airborne := 0
	var longest_air := 0
	var transition_travel := 0.0
	var transition_contact := 0
	for f in frames:
		await process_frame
		var here := player.global_position
		if f == 0:
			first_dx = (here - origin).dot(direction)
		drift = maxf(drift, _flat(here - origin))
		var yaw := visual.global_rotation.y
		var error := absf(rad_to_deg(angle_difference(yaw, target)))
		if error > 90.0:
			backward += 1
		peak_turn = maxf(peak_turn, absf(rad_to_deg(angle_difference(yaw, last_yaw))))
		if aligned == 0 and error < 10.0:
			aligned = f + 1
		playing = playing and anim.is_playing() and anim.current_animation == clip
		var phase := anim.current_animation_position / maxf(anim.current_animation_length, 0.001)
		var feet := _joint(left) - _joint(right)
		poses.append(feet)
		var after := _sole()
		var support := _support(before, after, prev.y, here.y)
		if f < SETTLE:
			if support.y >= 0.0:
				transition_contact += 1
				transition_travel += support.y
		else:
			cycles += wrapf(phase - previous_phase, -0.5, 0.5)
			var gap := feet.dot(direction)
			spread = Vector2(minf(spread.x, gap), maxf(spread.y, gap))
			if absf(gap) > 0.03:
				steps += 1
				var swing := (_joint(hand_l) - _joint(hand_r)).dot(direction)
				if gap * swing < 0:
					opposed += 1
			floor_range = Vector2(minf(floor_range.x, support.x), maxf(floor_range.y, support.x))
			airborne = airborne + 1 if support.x > CONTACT_BAND else 0
			longest_air = maxi(airborne, longest_air)
			if support.y >= 0.0:
				contact += 1
				slide += support.y
				travel += _flat(here - prev)
				residual = maxf(residual, support.y)
		previous_phase = phase
		last_yaw = yaw
		prev = here
		before = after
	var delta := player.global_position - origin
	var distance := delta.dot(direction)
	_check(playing and cycles > 0.05, label + " active advancing " + clip)
	_check(aligned > 0 and aligned <= 16 and peak_turn < 85.0 and backward <= 3, label + " smooth facing")
	_check(contact > 0, label + " measurable shoe contact")
	print("HERO ", label, " transition_frames=%d supported=%d shoe_travel=%.4f" % [SETTLE, transition_contact, transition_travel])
	if clip == &"Idle":
		var settled := 0
		for i in poses.size():
			if poses[i].distance_to(poses[-1]) > 0.01:
				settled = i + 1
		_check(drift < 0.001 and residual < 0.003 and settled <= SETTLE, label + " stopped root and settled soles")
		print("HERO ", label, " peak_drift=%.5f settle_frames=%d residual_per_frame=%.5f" % [drift, settled, residual])
	else:
		_check(first_dx > 0.0 and distance > 0.5 and _flat(delta - direction * distance) < 0.03, label + " keyboard displacement")
		_check(spread.x < -0.05 and spread.y > 0.05, label + " alternating feet")
		# Independent regression limits. A rig floating clear of the floor
		# must not pass by producing a tiny number of low-slip samples.
		_check(steps > 0 and opposed > steps * 0.85, label + " opposite arm and leg on >85% of separated poses")
		_check(slide < 0.15 * travel, label + " grounded sole moves less than 15% of body travel")
		_check(contact >= (frames - SETTLE) * (0.4 if clip == &"Walk" else 0.18), label + " sufficient support frames")
		_check(floor_range.x > -0.04, label + " no deep floor clipping")
		print("HERO ", label, " dx=%.4f first_dx=%.4f angle10_frames=%d backward=%d peak_turn_deg=%.2f gap=[%.3f,%.3f] opposed=%d/%d cycles=%.3f contact=%d/%d shoe_speed=%.3f slip_pct=%.1f" % [
				distance, first_dx, aligned, backward, peak_turn, spread.x, spread.y, opposed, steps, cycles, contact,
				frames - SETTLE, slide * FPS / maxi(1, contact), 100.0 * slide / maxf(0.001, travel)])
		print("HERO ", label, " low_sole_range=[%.4f,%.4f] max_air_frames=%d" % [floor_range.x, floor_range.y, longest_air])

func _run() -> void:
	var game = root.get_node("Game")
	root.get_node("Debug").save_slot = 0
	seed(5050)
	# Synchronously cache the real scene before the checkpoint's threaded load.
	var world := load("res://scenes/world/overworld.tscn") as PackedScene
	if not _check(world != null, "load overworld"):
		quit(1)
		return
	game.state.player_gender = "green" if OS.get_cmdline_user_args().has("green") else "red"
	await game.start_checkpoint("pallet")
	player = game.get_player()
	if not _check(player != null and player.controls_enabled, "controllable checkpoint player"):
		quit(1)
		return
	player.global_position = Vector3(-10.7, 0, -0.9)
	for i in FPS:
		await process_frame
	if not _check(absf(player.get_process_delta_time() - 1.0 / FPS) < 0.0001, "use --fixed-fps 60") or not _bind():
		quit(1)
		return
	var resting_y := INF
	for pt in _sole():
		resting_y = minf(resting_y, pt.y)
	print("HERO ", game.state.player_gender, " mesh=", shoes.name, " vertices=", vertices.size(), " resting_y=", resting_y)
	_check(absf(resting_y - player.global_position.y) < 0.08, "sole near the ground")
	_check(anim.current_animation == &"Idle", "initial idle")
	_key(KEY_RIGHT, true)
	await _leg("walk", Vector3.RIGHT, &"Walk", 112)
	_key(KEY_RIGHT, false)
	await _leg("stop", Vector3.RIGHT, &"Idle", 42)
	_key(KEY_LEFT, true)
	await _leg("restart", Vector3.LEFT, &"Walk", 90)
	_key(KEY_LEFT, false)
	_key(KEY_RIGHT, true)
	await _leg("reverse", Vector3.RIGHT, &"Walk", 90)
	_key(KEY_RIGHT, false)
	_key(KEY_SHIFT, true)
	_key(KEY_LEFT, true)
	await _leg("run", Vector3.LEFT, &"Run", 66)
	_key(KEY_SHIFT, false)
	_key(KEY_LEFT, false)
	await _leg("brake", Vector3.LEFT, &"Idle", 42)
	print("HERO motion failures=", failures)
	await preload("compact.gd").settle(self)
	quit(1 if failures else 0)
