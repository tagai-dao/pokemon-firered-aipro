extends Node3D
## Maps original movement and combat states to rigs whose GLBs have no matching clip.

var _skeleton: Skeleton3D
var _joints: Array[Dictionary] = []
var _profile: StringName
var _winged := false
var _quadruped := false
var _phase := 0.0
var _idle_time := 0.0
var _personality_seed := 0.0
var _fidget_timer := 4.0
var _fidget_kind := 0 # 0=none, 1=happy_hop, 2=curious_cock, 3=ear_chirp
var _fidget_t := 0.0
var _active := false
var _stride_weight := 0.0


func bind(model: Node3D, winged: bool, profile := &"ground") -> void:
	_profile = profile
	_winged = winged
	# Unique per-instance personality offset so nearby wild Pokemon never move in robotic lockstep.
	_personality_seed = fposmod(float(get_instance_id() % 997) * 0.6180339, 1.0)
	_idle_time = _personality_seed * TAU * 7.0
	_phase = _personality_seed * TAU
	_fidget_timer = 2.5 + _personality_seed * 4.5
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	_skeleton = skeletons[0] as Skeleton3D
	var skeleton_to_model := global_basis.inverse() * _skeleton.global_basis
	for index in _skeleton.get_bone_count():
		var parts := _skeleton.get_bone_name(index).to_lower().split(" ", false)
		if parts.is_empty():
			continue
		var bone := String(parts[-1])
		# Some GLBs append a unique node index to every joint.
		if bone.contains("_") and bone.get_slice("_", bone.get_slice_count("_") - 1).is_valid_int():
			bone = bone.left(bone.rfind("_"))
		bone = bone.replace("left_", "l").replace("right_", "r").replace("_", "")
		var role := ""
		var side := -1.0 if bone.begins_with("r") else 1.0
		var axis := Vector3.RIGHT
		var segment := maxi(1, bone.to_int())
		if bone in ["lthigh", "rthigh"]:
			role = "leg"
		elif bone in ["lforearm", "rforearm"]:
			role = "elbow"
		elif bone in ["lleg", "rleg"]:
			role = "knee"
		elif bone in ["lfoot", "rfoot"]:
			role = "foot"
		elif bone in ["larm", "rarm", "larm01", "rarm01"]:
			role = "wing" if _winged else "arm"
		elif bone.begins_with("lwing") or bone.begins_with("rwing"):
			role = "wing"
		elif "tail" in bone and not bone.begins_with("end"):
			role = "tail"
			axis = Vector3.UP
		elif bone in ["lear", "rear", "lear1", "rear1", "lear2", "rear2"]:
			role = "ear"
			axis = Vector3.BACK
		elif bone in ["spine", "spine1", "spine01"]:
			role = "chest"
		elif bone in ["jaw", "lowerjaw"]:
			role = "jaw"
		elif bone in ["head", "neck"]:
			role = "head"
		if role == "wing":
			axis = Vector3.BACK
		if role.is_empty():
			continue
		var basis := (skeleton_to_model * _skeleton.get_bone_global_rest(index).basis).orthonormalized()
		var neutral := _skeleton.get_bone_pose_rotation(index)
		# These biped rigs are bound with their arms held out for skinning.
		if _profile in [&"partner_mouse", &"biped"] and role == "arm":
			var elbow := _skeleton.find_bone("LForeArm" if side > 0 else "RForeArm")
			if elbow >= 0:
				var limb := _skeleton.get_bone_global_rest(elbow).origin - _skeleton.get_bone_global_rest(index).origin
				var direction := (skeleton_to_model * limb).normalized()
				var lower := Quaternion(direction, direction.slerp(Vector3.DOWN, 0.52 if _profile == &"partner_mouse" else 0.63).normalized())
				var frame := basis.get_rotation_quaternion()
				neutral = neutral * frame.inverse() * lower * frame
		_joints.append({
			"index": index, "role": role, "side": side,
			"axis": basis.inverse() * axis,
			"axis_x": (basis.inverse() * Vector3.RIGHT).normalized(),
			"axis_y": (basis.inverse() * Vector3.UP).normalized(),
			"axis_z": (basis.inverse() * Vector3.BACK).normalized(),
			"neutral": neutral, "segment": segment,
			"rest": _skeleton.get_bone_pose_rotation(index),
			"current": _skeleton.get_bone_pose_rotation(index),
		})
	var has_arm := false
	var has_leg := false
	for j in _joints:
		if j.role == "arm":
			has_arm = true
		elif j.role == "leg":
			has_leg = true
	_quadruped = _profile == &"ground" and not _winged and has_arm and has_leg


func clear_pose() -> void:
	if not _active:
		return
	_active = false
	_stride_weight = 0.0
	position = Vector3.ZERO
	rotation = Vector3.ZERO
	scale = Vector3.ONE
	for joint in _joints:
		joint.current = joint.rest
		_skeleton.set_bone_pose_rotation(joint.index, joint.rest)


# Wind-up (anticipation) -> explosive strike -> damped recovery curve in [-0.35, 1.0].
func _attack_curve(t: float) -> float:
	if t < 0.24:
		var u := t / 0.24
		return -0.32 * sin(u * PI)
	elif t < 0.56:
		var u := (t - 0.24) / 0.32
		return sin(u * PI * 0.5)
	else:
		var u := (t - 0.56) / 0.44
		return cos(u * PI * 0.5) * exp(-1.6 * u)


func update_pose(clip: StringName, delta: float, progress: float) -> void:
	_active = true
	var running := clip == &"Run"
	var moving := running or clip == &"Walk"
	var flying := clip == &"Fly"
	var striking := clip in [&"Attack", &"Swipe", &"Lunge", &"Cast"]
	var hurting := clip == &"Hurt"
	var speed := 15.5 if running else (9.5 if moving else (12.5 if flying else 3.2))
	_phase = fposmod(_phase + delta * speed, TAU)
	_idle_time = fposmod(_idle_time + delta, TAU * 100.0)
	# Organic ecological idle fidgets (playful hop, curious head-cock, ear twitch & chirp).
	var fidget_hop := 0.0
	var fidget_cock := 0.0
	var fidget_chirp := 0.0
	if not moving and not striking and not hurting:
		if _fidget_kind == 0:
			_fidget_timer -= delta
			if _fidget_timer <= 0.0:
				var pick := int(floor(fposmod(_idle_time * 3.17 + _personality_seed * 13.0, 3.0))) + 1
				_fidget_kind = pick
				_fidget_t = 0.0
				_fidget_timer = 4.2 + fposmod(_idle_time * 1.73 + _personality_seed * 7.0, 4.8)
		else:
			_fidget_t += delta
			if _fidget_kind == 1:
				# Cute energetic double-hop with excited wing/tail flutter (~0.75s).
				var u := _fidget_t / 0.75
				if u >= 1.0:
					_fidget_kind = 0
				else:
					fidget_hop = absf(sin(u * TAU)) * (1.0 - 0.35 * u)
			elif _fidget_kind == 2:
				# Curious animal head-cock & hold (~1.35s).
				var u := _fidget_t / 1.35
				if u >= 1.0:
					_fidget_kind = 0
				else:
					var hold := smoothstep(0.0, 0.22, u) * (1.0 - smoothstep(0.75, 1.0, u))
					var dir_s := 1.0 if fposmod(_idle_time, 2.0) > 1.0 else -1.0
					fidget_cock = hold * dir_s
			else:
				# Quick playful ear-perk & chirp (~0.55s).
				var u := _fidget_t / 0.55
				if u >= 1.0:
					_fidget_kind = 0
				else:
					fidget_chirp = sin(u * PI)
	else:
		_fidget_kind = 0
	var wave := sin(_phase)
	var diag_wave := sin(_phase + PI * 0.85)
	_stride_weight = lerpf(_stride_weight, 1.0 if moving else 0.0, 1.0 - exp(-14.0 * delta))
	var t := clampf(progress, 0.0, 1.0)
	var attack_envelope := _attack_curve(t) if striking else 0.0
	var impact := maxf(0.0, attack_envelope) if striking else sin(t * PI)
	var accent := attack_envelope if striking else sin(PI * pow(t, 0.65))
	var root_blend := 1.0 - exp(-18.0 * delta)
	var target_pos := Vector3.ZERO
	var target_rot := Vector3.ZERO
	var stretch_y := 1.0
	var hop := wave * wave * (0.095 if running else 0.044) if moving else (0.008 * (1.0 + sin(_idle_time * 2.4)) + fidget_hop * 0.14)
	target_pos.y = hop + (wave * 0.065 if flying else 0.0)
	target_rot.x = 0.22 * accent if striking else (-0.28 * impact if hurting else (0.06 if running else -fidget_hop * 0.08))
	target_rot.z = (0.032 if _quadruped else 0.048) * wave * _stride_weight + (sin(_idle_time * 1.1) * 0.022 * (1.0 - _stride_weight)) + fidget_cock * 0.09
	# Expressive volume-preserving elastic squash & stretch.
	if striking:
		stretch_y = 1.0 + 0.095 * accent
	elif hurting:
		stretch_y = 1.0 - 0.10 * impact
	elif moving:
		stretch_y = 1.0 + (0.045 if running else 0.024) * cos(2.0 * _phase) * _stride_weight
	else:
		stretch_y = 1.0 + sin(_idle_time * 2.4) * 0.022 + fidget_hop * 0.085
	match _profile:
		&"hover":
			target_pos.y = 0.028 * (1.0 + wave)
			target_rot.z = 0.036 * sin(_phase - 0.5)
		&"swim":
			target_pos.y = 0.012 * (1.0 + wave)
			target_rot.y = 0.045 * wave * (1.0 + _stride_weight)
		&"slither":
			target_pos.y = 0.0
			target_pos.x = 0.028 * wave * _stride_weight
			target_rot.y = 0.095 * sin(_phase - 0.4) * _stride_weight
	# The visual faces +Z. Offsets are local to the mesh, outside the hitbox.
	match clip:
		&"Swipe":
			target_rot.y = 0.52 * sin(TAU * t) * maxf(0.25, absf(accent))
			target_rot.z = 0.14 * accent
			target_pos.z = 0.12 * accent
		&"Lunge":
			target_rot.x = 0.36 * accent
			target_pos.z = 0.24 * accent
		&"Cast":
			target_rot.x = -0.24 * accent
			target_pos.z = -0.08 * accent
		&"Hurt":
			target_pos.z = -0.16 * accent
			target_rot.z = -0.13 * accent
	if _joints.is_empty() and moving and _profile == &"ground":
		# Baked single-mesh species carry their weight over the planted side.
		var swing := wave * _stride_weight
		target_pos.x = 0.045 * swing
		target_rot.z = 0.095 * swing
		target_rot.x = 0.055 * cos(2.0 * _phase) * _stride_weight
		stretch_y = 1.0 - 0.035 * cos(2.0 * _phase) * _stride_weight
	position = position.lerp(target_pos, root_blend)
	rotation = rotation.lerp(target_rot, root_blend)
	var inv_xz := 1.0 / sqrt(clampf(stretch_y, 0.82, 1.22))
	scale = scale.lerp(Vector3(inv_xz, stretch_y, inv_xz), root_blend)
	var bone_blend := 1.0 - exp(-(22.0 if striking or hurting else 16.0) * delta)
	for joint in _joints:
		var amount := 0.0
		var stride := wave * float(joint.side)
		var front_stride := (diag_wave if _quadruped else -wave) * float(joint.side)
		var lag := float(joint.segment - 1)
		var rot_q := Quaternion.IDENTITY
		match joint.role:
			"leg":
				amount = stride * (0.82 if running else 0.48) * _stride_weight
				rot_q = Quaternion(joint.axis, amount)
			"knee":
				amount = maxf(0.0, -stride) * (0.92 if running else 0.56) * _stride_weight
				rot_q = Quaternion(joint.axis, amount)
			"foot":
				amount = -0.26 * maxf(0.0, -stride) * _stride_weight
				rot_q = Quaternion(joint.axis, amount)
			"elbow":
				amount = -0.28 * maxf(0.0, -front_stride) * _stride_weight - 0.22 * impact
				rot_q = Quaternion(joint.axis, amount)
			"arm":
				if _quadruped:
					amount = front_stride * (0.74 if running else 0.46) * _stride_weight - 0.28 * accent
				else:
					amount = front_stride * (0.64 if running else 0.42) * _stride_weight - 0.38 * accent
				if clip == &"Swipe":
					amount += float(joint.side) * 1.10 * accent
				rot_q = Quaternion(joint.axis, amount)
			"wing":
				var flap_amp := 0.54 if flying else (0.28 if moving else (0.11 + fidget_hop * 0.36))
				var flap_phase := _phase - lag * 0.38
				var z_ang := float(joint.side) * sin(flap_phase) * flap_amp / (1.0 + lag * 0.65)
				var x_twist := cos(flap_phase) * (0.22 if flying else 0.08) / (1.0 + lag * 0.5)
				if _profile == &"collector_bird":
					var flap := 0.42 if flying or moving else 0.18
					z_ang = float(joint.side) * (sin(_phase - lag * 0.55) * flap + (0.44 if striking else -0.32 if hurting else 0.0) * accent)
				rot_q = Quaternion(joint.axis_z, z_ang) * Quaternion(joint.axis_x, x_twist)
			"tail":
				# Expressive 3D figure-8 tail wag!
				var tail_amp := (0.28 if running else (0.22 if moving else (0.14 + fidget_hop * 0.16)))
				var yaw_t := sin(_phase - lag * 0.48) * tail_amp / (1.0 + lag * 0.20)
				var pitch_t := sin(2.0 * _phase - lag * 0.6) * (tail_amp * 0.45) / (1.0 + lag * 0.22) + (0.18 * accent if striking else 0.0)
				rot_q = Quaternion(joint.axis_y, yaw_t) * Quaternion(joint.axis_x, pitch_t)
			"ear":
				var ear_bounce := (0.12 if running else 0.075) * sin(_phase * (1.0 if moving else 0.6) - lag * 0.45 + joint.side)
				amount = float(joint.side) * (0.22 * impact + ear_bounce + fidget_chirp * 0.24)
				rot_q = Quaternion(joint.axis, amount)
			"chest":
				var breath := sin(_idle_time * 2.4) * 0.045 * (1.0 - _stride_weight)
				var pitch_c := (0.045 if moving else 0.0) * wave + breath - 0.18 * accent
				var yaw_c := sin(_phase) * 0.085 * _stride_weight
				rot_q = Quaternion(joint.axis_x, pitch_c) * Quaternion(joint.axis_y, yaw_c)
			"jaw":
				amount = 0.54 * maxf(0.0, accent) if clip == &"Cast" else (0.08 * maxf(0.0, wave) if running else (0.03 * maxf(0.0, sin(_idle_time * 2.4)) + fidget_chirp * 0.28))
				rot_q = Quaternion(joint.axis, amount)
			"head":
				# Curious alive head-look & playful cocked tilt in Idle; dynamic pitch in combat/run.
				var idle_w := 1.0 - _stride_weight
				var glance_y := (sin(_idle_time * 0.72) * 0.16 + sin(_idle_time * 1.35) * 0.06) * idle_w + fidget_cock * 0.22
				var tilt_z := sin(_idle_time * 0.52) * 0.075 * idle_w + fidget_cock * 0.28
				var pitch_h := -0.16 * accent + sin(_phase - 0.52) * (0.055 if moving else 0.038)
				rot_q = Quaternion(joint.axis_x, pitch_h) * Quaternion(joint.axis_y, glance_y) * Quaternion(joint.axis_z, tilt_z)
		var target_q: Quaternion = (joint.neutral * rot_q).normalized()
		joint.current = (joint.current as Quaternion).slerp(target_q, bone_blend).normalized()
		_skeleton.set_bone_pose_rotation(joint.index, joint.current)
