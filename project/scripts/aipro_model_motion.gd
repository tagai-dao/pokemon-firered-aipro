extends Node3D
## Maps original movement and combat states to rigs whose GLBs have no matching clip.

var _skeleton: Skeleton3D
var _joints: Array[Dictionary] = []
var _profile: StringName
var _winged := false
var _quadruped := false
var _heavy_tail := false
var _secondary_dex := 0
var _species_id := 0
var _boxing := false
var _hoofed := false
var _stance_opening := 0.0
var _field_dex := 0
const Sole := preload("res://scripts/coast/sole_contact.gd")
var _support: Sole
var _phase := 0.0
# Fractional-frequency secondary motion must not reset on a stride boundary.
var _soft_phase := 0.0
var _ear_phase := 0.0
var _idle_time := 0.0
var _personality_seed := 0.0
var _fidget_timer := 4.0
var _fidget_kind := 0 # 0=none, 1=happy_hop, 2=curious_cock, 3=ear_chirp
var _fidget_t := 0.0
var _active := false
var _stride_weight := 0.0

# The lower-body solver uses the imported proportions in the model's frame.
class Leg:
	var thigh: int
	var shin: int
	var foot: int
	var upper: Vector3
	var lower: Vector3
	var ankle: Vector3
	var thigh_rest: Quaternion
	var shin_rest: Quaternion
	var foot_rest: Quaternion
	var planted := false
	var anchor := Vector3.ZERO
	var turn_offset := Vector3.ZERO

var _legs: Array[Leg] = []
var _cycles: AnimationPlayer
var _leg_length := 0.0
var _travel := 0.0
var _step_phase := 0.0
var _step_weight := 0.0
var _stepping := false
var _paw_anchors := {}
var _paw_release := {}
var _drive := 0.0
var _load_pitch := 0.0
var _paw_pivot := 0.0
var _paw_heading := 0.0
var _cycle_distance := 1.10
const PIVOT_SECS := 0.20
var _pivot_time := 0.0
const GATHER_SECS := .27
var _landing_time := 0.0
var _landing_lift := 0.0
var _step_scale := 1.0
var _heel := 0.0
var _toe := 0.0
var _stance_z := 0.0
var _swing_pitch := 0.0
var _webbed_feet := false


# Analytic two-stage response to changes in gait. A constant speed has no
# residual pitch, while braking naturally produces the opposite transient.
func _transfer_load(target: float, delta: float) -> float:
	if delta > 0.25:
		_drive = target
		_load_pitch = 0.0
	else:
		var decay := exp(-12.0 * delta)
		var gap := target - _drive
		_load_pitch = (_load_pitch + gap * 12.0 * delta) * decay
		_drive = target - gap * decay
	return 0.12 * _load_pitch


# Keep corrections in world space through lift-off. Fade before midswing.
func _support_offset(index: int, paw: Vector3, phase: float, pivot: float) -> Vector3:
	if absf(phase) <= 0.25 and pivot < 0.25:
		if not _paw_anchors.has(index):
			_paw_anchors[index] = paw
		var correction: Vector3 = _paw_anchors[index] - paw
		# A warp must not pull a planted foot back toward the previous tile.
		if correction.slide(Vector3.UP).length_squared() > 0.36:
			_paw_anchors[index] = paw
			_paw_release.erase(index)
			return Vector3.ZERO
		var offset := correction.slide(Vector3.UP).limit_length(0.14) * (1.0 - smoothstep(0.1, 0.25, pivot))
		_paw_release[index] = offset
		return offset
	_paw_anchors.erase(index)
	if phase > 0.25 and phase < 0.45 and pivot < 0.25:
		return _paw_release.get(index, Vector3.ZERO) * (1.0 - smoothstep(0.25, 0.45, phase))
	_paw_release.erase(index)
	return Vector3.ZERO

# 054 has numbered joints and attaches each foot directly to the thigh.
# Use the roles resolved by bind() so the export prefixes don't matter.
func bind_webbed_feet() -> bool:
	if not _skeleton:
		return false
	var frame := global_transform.affine_inverse() * _skeleton.global_transform
	for joint in _joints:
		if joint.role != "foot":
			continue
		var leg := Leg.new()
		leg.foot = joint.index
		leg.thigh = _skeleton.get_bone_parent(leg.foot)
		if leg.thigh < 0 or not String(_skeleton.get_bone_name(leg.thigh)).ends_with("Thigh"):
			return false
		var hip := frame * _skeleton.get_bone_global_rest(leg.thigh)
		var foot := frame * _skeleton.get_bone_global_rest(leg.foot)
		leg.upper = foot.origin - hip.origin
		if leg.upper.length() < 0.001:
			return false
		leg.ankle = foot.origin
		leg.thigh_rest = hip.basis.get_rotation_quaternion()
		leg.foot_rest = foot.basis.get_rotation_quaternion()
		if joint.side > 0:
			_legs.push_front(leg)
		else:
			_legs.append(leg)
	if _legs.size() != 2:
		return false
	_webbed_feet = true
	# Heel and toe are measured from the ankle at the lowest sole vertices.
	_heel = -0.076935
	_toe = 0.217062
	_stance_z = 0.018
	_step_scale = 0.96
	_swing_pitch = -0.25
	return true


func bind_legs() -> bool:
	if not _skeleton:
		return false
	var frame := global_transform.affine_inverse() * _skeleton.global_transform
	for side in ["L", "R"]:
		var leg := Leg.new()
		leg.thigh = _skeleton.find_bone(side + "Thigh")
		leg.shin = _skeleton.find_bone(side + "Leg")
		leg.foot = _skeleton.find_bone(side + "Foot")
		if mini(leg.thigh, mini(leg.shin, leg.foot)) < 0:
			return false
		var hip := frame * _skeleton.get_bone_global_rest(leg.thigh)
		var knee := frame * _skeleton.get_bone_global_rest(leg.shin)
		var foot := frame * _skeleton.get_bone_global_rest(leg.foot)
		leg.upper = knee.origin - hip.origin
		leg.lower = foot.origin - knee.origin
		if minf(leg.upper.length(), leg.lower.length()) < 0.001:
			return false
		leg.ankle = foot.origin
		leg.thigh_rest = hip.basis.get_rotation_quaternion()
		leg.shin_rest = knee.basis.get_rotation_quaternion()
		leg.foot_rest = foot.basis.get_rotation_quaternion()
		_legs.append(leg)
	_leg_length = _legs[0].upper.length() + _legs[0].lower.length()
	return true


func bind_trainer(player: AnimationPlayer) -> bool:
	if not player.has_animation(&"Walk") or not player.has_animation(&"Run") or not bind_legs():
		return false
	_cycles = player
	_cycles.mixer_applied.connect(_place_feet)
	_cycles.mixer_applied.connect(_counter_swing)
	return true


# A compact heel can pivot quickly without sweeping a long contact arc.
func compact_pivot() -> bool:
	return _toe > 0.0 and absf(_heel) < 0.2 * _toe


# A running companion can reverse direction in one physics tick. Gather
# the paws for a short pivot instead of dragging the heel through a U-turn.
func turning_step(yaw_error: float) -> bool:
	if _pivot_time <= 0.0 and _step_weight > 0.85 and absf(yaw_error) > 0.6 * PI:
		_pivot_time = PIVOT_SECS
	return _pivot_time > 0.0


func bind_short_legs(heel: float, toe: float, stance_z: float, step_scale: float, swing_pitch: float,
		sole_depth := 0.0, sole_pitch := 0.0) -> bool:
	if not bind_legs():
		return false
	# Some fitted rigs stand on the tips of their toes in the bind pose.
	# Level their soles for the step solver only, leaving the skeleton intact.
	if sole_depth > 0.0:
		for leg in _legs:
			leg.ankle.y = sole_depth
			leg.foot_rest = Quaternion(Vector3.RIGHT, sole_pitch) * leg.foot_rest
	_heel = heel
	_toe = toe
	_stance_z = stance_z
	_step_scale = step_scale
	_swing_pitch = swing_pitch
	return true


# Travel per cycle in leg lengths. Shorten the stride at analog speeds and
# allow an airborne interval at running speed instead of speeding up forever.
func trainer_cadence(clip: StringName, speed: float, delta: float) -> void:
	_look_time += delta
	_stepping = clip in [&"Walk", &"Run"]
	if not _stepping:
		_cycles.speed_scale = 1.0
		_step_weight = move_toward(_step_weight, 0.0, delta * 8.0) if clip == &"Idle" else 0.0
		return
	var rate := speed / (_leg_length * global_basis.get_scale().y)
	var frequency := clampf(rate / (1.2 + 0.32 * rate), 0.8, 2.65)
	_travel = minf(rate / frequency, 6.0)
	_step_weight = move_toward(_step_weight, 1.0, delta * 12.0)
	_cycles.speed_scale = frequency * _cycles.get_animation(clip).length


var _swing_base := {}
var _swing_out := {}
var _look_time := 0.0

func _counter_swing() -> void:
	if _cycles.current_animation not in ["Walk","Run","Idle"]:
		return
	var w := _step_weight
	var swing := sin(TAU * _step_phase - 0.20) * w
	var glance := smoothstep(0.58, 0.95, sin(_look_time * 1.7))
	for j in _joints:
		var axis: Vector3 = j.axis_x
		var angle := 0.0
		match j.role:
			"arm": angle = float(j.side) * -0.21 * swing
			"elbow": angle = -0.19 * w - 0.075 * swing * float(j.side)
			"chest":
				axis = j.axis_y
				angle = -0.070 * swing + 0.055 * glance
			"head":
				axis = j.axis_y
				angle = -0.04 * swing + 0.115 * glance
			_: continue
		var base := _skeleton.get_bone_pose_rotation(j.index)
		if _swing_out.has(j.index) and base.is_equal_approx(_swing_out[j.index]):
			base = _swing_base[j.index]
		_swing_base[j.index] = base
		var pose := (base * Quaternion(axis,angle)).normalized()
		_swing_out[j.index] = pose
		_skeleton.set_bone_pose_rotation(j.index, pose)

func _place_feet() -> void:
	if _step_weight <= 0.0:
		return
	if _stepping:
		_step_phase = _cycles.current_animation_position / _cycles.current_animation_length
	# Work in a level, forward-facing frame so banking does not tilt the floor.
	var visual := get_parent() as Node3D
	var tilt := Basis(Vector3.UP, -visual.rotation.y) * visual.basis.orthonormalized()
	var frame := Transform3D(tilt, Vector3.ZERO) * (visual.global_transform.affine_inverse() * _skeleton.global_transform)
	var stride := smoothstep(1.9, 4.9, _travel)
	var reach := minf(_travel * 0.25, 0.39)
	var support := reach / _travel
	var lift := sin(TAU * _step_phase)
	var drop := lerpf(0.03 + 0.10 * lift * lift, 0.14 - 0.11 * lift * lift, stride)
	var hips := _skeleton.get_bone_parent(_legs[0].thigh)
	var pelvis := frame * _skeleton.get_bone_global_pose(hips)
	var center := frame * ((_skeleton.get_bone_global_pose(_legs[0].thigh).origin + _skeleton.get_bone_global_pose(_legs[1].thigh).origin) * 0.5)
	var dy := (_legs[0].ankle.y + _leg_length * (1.0 - drop) - center.y) * _step_weight
	position.y += dy / tilt.y.y
	frame.origin += tilt.y * (dy / tilt.y.y)
	for i in 2:
		# Left hand swings back in the first half, so left foot swings forward.
		var t := fposmod(_step_phase + 0.5 * i, 1.0) - 0.5
		var travel := -t * _travel
		var height := 0.0
		var pitch := 0.0
		if absf(t) > support:
			# Cubic swing matches the backward speed at toe-off and touchdown.
			var u := (fposmod(t, 1.0) - support) / (1.0 - 2.0 * support)
			travel = lerpf(-reach, reach, smoothstep(0.0, 1.0, u)) - (_travel - 2.0 * reach) * u * (1.0 - u) * (1.0 - 2.0 * u)
			height = sin(PI * u) * (1.0 + 0.32 * cos(PI * u)) * lerpf(0.22, 0.46, stride)
			pitch = sin(TAU * u) * lerpf(0.28, 0.48, stride)
		var leg := _legs[i]
		var hip := frame * _skeleton.get_bone_global_pose(leg.thigh).origin
		var target := Vector3(leg.ankle.x, leg.ankle.y + height * _leg_length, hip.z + travel * _leg_length)
		_bend_leg(leg, target - hip, pelvis.basis.get_rotation_quaternion().inverse(), pitch)


func _bend_leg(leg: Leg, offset: Vector3, parent_inverse: Quaternion, pitch: float) -> void:
	var axis := offset.normalized()
	if _webbed_feet:
		# Without a knee joint the ankle retracts into the round body
		# during recovery. Never extend it beyond the imported leg length.
		var thigh := Quaternion(leg.upper.normalized(), axis) * leg.thigh_rest
		_blend_joint(leg.thigh, parent_inverse * thigh)
		_blend_joint(leg.foot, thigh.inverse() * Quaternion(Vector3.RIGHT, pitch) * leg.foot_rest)
		var rest := _skeleton.get_bone_rest(leg.foot).origin
		var reach := minf(1.0, offset.length() / leg.upper.length())
		_skeleton.set_bone_pose_position(leg.foot, rest * lerpf(1.0, reach, _step_weight))
		return
	var distance := minf(offset.length(), _leg_length * 0.999)
	var along := (leg.upper.length_squared() - leg.lower.length_squared() + distance * distance) / (2.0 * distance)
	var bend := sqrt(maxf(0.0, leg.upper.length_squared() - along * along))
	var knee := axis * along + Vector3.BACK.slide(axis).normalized() * bend
	var upper := Quaternion(leg.upper.normalized(), knee.normalized()) * leg.thigh_rest
	var lower := Quaternion(leg.lower.normalized(), (axis * distance - knee).normalized()) * leg.shin_rest
	_blend_joint(leg.thigh, parent_inverse * upper)
	_blend_joint(leg.shin, upper.inverse() * lower)
	_blend_joint(leg.foot, lower.inverse() * Quaternion(Vector3.RIGHT, pitch) * leg.foot_rest)


func _blend_joint(index: int, target: Quaternion) -> void:
	_skeleton.set_bone_pose_rotation(index, _skeleton.get_bone_pose_rotation(index).slerp(target.normalized(), _step_weight))


func _place_short_steps() -> void:
	var stride := _cycle_distance
	var run := smoothstep(1.1, 1.55, stride)
	var support := minf(0.235, lerpf(0.245, 0.215, run) / stride)
	var visual := get_parent() as Node3D
	var frame := visual.global_transform.affine_inverse() * _skeleton.global_transform
	var pelvis := frame * _skeleton.get_bone_global_pose(_skeleton.get_bone_parent(_legs[0].thigh))
	_step_weight = _stride_weight
	for i in 2:
		var leg := _legs[i]
		var t := fposmod(_phase / TAU + 0.5 * (i + 1), 1.0) - 0.5
		var travel := -t * stride
		var height := 0.0
		var pitch := 0.82 * t * absf(t) / (support * support)
		var release := 1.0
		if absf(t) > support:
			var u := (fposmod(t, 1.0) - support) / (1.0 - 2.0 * support)
			# The foot still moves backwards relative to the body as it lifts.
			var swing := u * u * u * (10.0 + u * (6.0 * u - 15.0))
			travel = stride * (swing - fposmod(t, 1.0))
			pitch = 0.82 * cos(PI * u) + _swing_pitch * sin(TAU * u)
			height = sin(PI * u) * lerpf(0.09, 0.115, run) * _step_scale
			release = 1.0 - smoothstep(0.0, 0.45, u)
			leg.planted = false
		# During a turn the body can rotate above the supporting foot.
		# Keep the footprint fixed until the leg reaches its lateral limit.
		var sole := Vector3(leg.ankle.x, height, position.z + _stance_z + travel * _step_scale)
		if absf(t) <= support:
			if not leg.planted:
				leg.anchor = visual.to_global(sole)
				leg.planted = true
			leg.turn_offset = (visual.to_local(leg.anchor) - sole).slide(Vector3.UP).limit_length(0.11 * _step_scale)
		pitch *= minf(1.0, stride)
		if _webbed_feet:
			# The long webbed toes roll through a shallower angle than the heel.
			pitch *= 0.40 if pitch > 0.0 else 0.78
		# Roll around the point touching the ground, measured from each rig's ankle.
		var pivot := Vector3(0.0, -leg.ankle.y, _toe if pitch > 0.0 else _heel)
		var hip := frame * _skeleton.get_bone_global_pose(leg.thigh).origin
		var target := sole + release * leg.turn_offset + Vector3.BACK * pivot.z - pivot.rotated(Vector3.RIGHT, pitch)
		target.y = minf(target.y, hip.y - 0.014 * _step_scale)
		_bend_leg(leg, target - hip, pelvis.basis.get_rotation_quaternion().inverse(), pitch)


func bind(model: Node3D, winged: bool, profile := &"ground", arm_drop := 0.63, tail_lift := 0.0) -> void:
	_profile = profile
	_winged = winged
	# Unique per-instance personality offset so nearby wild Pokemon never move in robotic lockstep.
	_personality_seed = fposmod(float(get_instance_id() % 997) * 0.6180339, 1.0)
	_idle_time = _personality_seed * TAU * 7.0
	_phase = _personality_seed * TAU
	_soft_phase = 0.75 * _phase
	_ear_phase = 0.6 * _phase
	_fidget_timer = 2.5 + _personality_seed * 4.5
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	var dex := model.scene_file_path.get_file().get_basename().to_int() if "/kanto/" in model.scene_file_path else 0
	_heavy_tail = dex == 112
	if _heavy_tail:
		tail_lift = 0.18
	var spread := dex in [31,34,52,55,56,57,61,62,66,67,68,74,75,76,104,105,107,112,115,122,123,127]
	if spread and dex not in [74,75]:
		_profile = &"biped"
	if skeletons.is_empty():
		_field_dex = dex
		preload("res://scripts/field_skin.gd").attach(model, dex)
		skeletons = model.find_children("*", "Skeleton3D", true, false)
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
		if bone in ["crestleft","crestright"]:
			role = "crest"
			side = 1.0 if bone == "crestleft" else -1.0
		elif bone in ["hindleft","hindright"]:
			role = "step"
			side = -1.0 if bone.ends_with("left") else 1.0
		elif bone in ["relaxleft","relaxright","stepleft","stepright"]:
			role = "relax" if bone.begins_with("relax") else "step"
			side = 1.0 if bone.ends_with("left") else -1.0
		elif bone in ["springleft","springright"]:
			role = "spring"
			side = 1.0 if bone.ends_with("left") else -1.0
		elif bone.begins_with("coil"):
			role = "coil"
		elif bone == "flex":
			role = "cluster" if dex == 102 else "flex"
		elif bone in ["finleft","finright"]:
			role = "fin"
			side = 1.0 if bone == "finleft" else -1.0
		elif dex in [23,24] and bone in ["root","spine","head","tail1","tail2","tail3"]:
			role = "serpent"
			segment = ["root","spine","head","tail1","tail2","tail3"].find(bone)+1
		elif dex == 43 and "feeler" in bone:
			role = "leaf"
		elif dex in [68,75] and bone in ["larm2", "rarm2", "lforearm2", "rforearm2"]:
			role = "elbow" if "fore" in bone else "arm"
		elif dex == 84 and bone in ["lhead", "rhead"]:
			role = "head"
			segment = 1 if side > 0 else 2
		elif dex == 132 and bone in ["arml", "armr"]:
			role = "arm"
			side = -1.0 if bone == "armr" else 1.0
		elif dex == 146 and bone in ["lupperarm", "rupperarm"]:
			role = "wing"
		elif dex == 145 and bone in ["lshoulder", "rshoulder"]:
			role = "wing"
		elif dex == 51 and bone in ["heada", "headb", "headc"]:
			role = "head"
			segment = ["heada", "headb", "headc"].find(bone) + 1
		elif dex in [72, 73] and (bone.begins_with("lfeeler") or bone.begins_with("rfeeler")) and bone.to_int() > 0:
			role = "feeler"
		elif bone in ["lthigh", "rthigh"]:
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
		if dex == 107 and role == "elbow":
			var wrist := _skeleton.find_bone("LHand" if side > 0 else "RHand")
			if wrist >= 0:
				var forearm := skeleton_to_model * (_skeleton.get_bone_global_rest(wrist).origin - _skeleton.get_bone_global_rest(index).origin)
				var hinge := forearm.cross(Vector3.BACK)
				if not hinge.is_zero_approx():
					axis = hinge.normalized()
		if role == "relax":
			var shoulder: Vector3 = preload("res://scripts/field_skin.gd").ARMS[dex]
			neutral *= Quaternion(basis.inverse()*Vector3.BACK,-side*shoulder.z)
		if dex == 83 and role == "relax":
			# Bend the stalk-holding wing forward and the free wing back.
			neutral *= Quaternion(basis.inverse()*Vector3.UP,-1.174 if side>0 else -1.31) * Quaternion(basis.inverse()*Vector3.BACK,-.088 if side>0 else .337)
		if dex in [86,87] and role == "arm":
			neutral *= Quaternion(basis.inverse()*Vector3.UP,side*(.71 if dex==86 else .903)) * Quaternion(basis.inverse()*Vector3.BACK,-side*(.484 if dex==86 else .357))
		if dex == 38 and role=="tail":
			# Stagger the nine chains across the rear fan and raise each
			# through an arc. Their source bind pose is a horizontal sheet.
			var row:=0 if bone.begins_with("tail") else clampi(bone.unicode_at(5)-96,1,4)
			var yaw:float=[.0,.088,.123,.152,.239][row]
			var elevation:float=[1.17,1.03,.946,.73,.527][row]
			var bank:float=[.023,.19,.34,.246,.123][row]
			var amount:float=[.0,.245,.396,.262,.153,-.122,-.228,-.175][mini(segment,7)]
			var twist:float=[.0,.88,.364,.087,-.17,-.21,-.202,-.127][mini(segment,7)]
			neutral *= Quaternion(basis.inverse()*Vector3.UP,side*yaw*twist)
			neutral *= Quaternion(basis.inverse()*Vector3.RIGHT,elevation*amount)
			neutral *= Quaternion(basis.inverse()*Vector3.BACK,side*bank*amount)
		if tail_lift != 0.0 and role == "tail" and segment == 1:
			neutral = (neutral * Quaternion(basis.inverse() * Vector3.RIGHT, tail_lift)).normalized()
			_skeleton.set_bone_pose_rotation(index, neutral)
		# These biped rigs are bound with their arms held out for skinning.
		if (_profile in [&"partner_mouse", &"biped"] or spread) and role == "arm":
			var elbow := -1
			var expected := "lforearm" if side > 0 else "rforearm"
			if dex in [68,75] and segment == 2:
				expected += "2"
			for child in _skeleton.get_bone_children(index):
				var label := _skeleton.get_bone_name(child).to_lower().strip_edges()
				if label == expected or label.ends_with(" " + expected):
					elbow = child
					break
			if elbow >= 0:
				var limb := _skeleton.get_bone_global_rest(elbow).origin - _skeleton.get_bone_global_rest(index).origin
				var direction := (skeleton_to_model * limb).normalized()
				# Long rock arms start nearly horizontal. The normal biped
				# shoulder drop puts the knuckles through the floor.
				var drop := 0.52 if _profile == &"partner_mouse" else (0.62 if spread else arm_drop)
				if dex == 74:drop = -.136
				elif dex == 75:drop = .421 if segment==1 else .435
				elif dex == 127:drop = .338
				var lower := Quaternion(direction, direction.slerp(Vector3.DOWN, drop).normalized())
				var frame := basis.get_rotation_quaternion()
				neutral = neutral * frame.inverse() * lower * frame
				# Horizontal and forward-raised bind arms need a shoulder
				# swing in the model frame after the arms have been lowered.
				if spread or _profile == &"partner_mouse" or absf(direction.x) > 0.99:
					axis = lower.inverse() * Vector3.RIGHT
		_joints.append({
			"index": index, "role": role, "side": side,
			"outward": signf((skeleton_to_model * _skeleton.get_bone_global_rest(index).origin).x),
			"soft_arm": dex in [132, 138, 139],
			"chain_length": 6 if dex == 72 else 5,
			"offset": float(bone.unicode_at(7) - 97) * 0.41 if role == "feeler" and dex == 73 and bone.length() > 8 else 0.0,
			"axis": basis.inverse() * axis,
			"axis_x": (basis.inverse() * (axis if spread and role == "arm" else Vector3.RIGHT)).normalized(),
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
	# Arms and legs alone cannot distinguish a standing rig from a four-foot gait.
	var four_feet := dex in [1, 2, 3, 19, 20, 29, 30, 32, 33, 37, 38, 46, 47, 53, 58, 59, 77, 78, 79, 86, 98, 99, 111, 128, 133, 134, 135, 136] or "partner_eevee" in model.scene_file_path
	_species_id = dex
	var contact_id := 133 if model.scene_file_path.ends_with("/lets_go_partner_eevee.glb") else dex
	_support = Sole.fit(self, _skeleton, contact_id)
	_boxing = dex == 107
	_hoofed = dex in [77,78]
	# Small outward hip rotation keeps the two feet distinct in three-quarter views.
	_stance_opening = 0.30 if dex == 106 else (0.31 if dex == 107 else 0.0)
	_quadruped = four_feet and _profile == &"ground" and not _winged and has_arm and has_leg


var in_portrait := false
var follows_trainer := false
var _attention := 0.0
var _resting := 0.0
var _barrels := []

func _cannon_pose(t: float, firing: bool) -> void:
	if _barrels.is_empty():
		for side in ["L","R"]:
			var b := _skeleton.find_bone(side + "FeelerB")
			var c := _skeleton.find_bone(side + "FeelerC")
			if mini(b,c) < 0: continue
			var axis := _skeleton.get_bone_rest(b).basis * _skeleton.get_bone_rest(c).origin
			_barrels.append([b,_skeleton.get_bone_rest(b).origin,axis.normalized()])
	for i in _barrels.size():
		var part: Array = _barrels[i]
		var u := t - i * 0.115
		var aim := smoothstep(0.02,0.23,u) * (1.0 - smoothstep(0.63,0.86,u))
		var kick := smoothstep(0.34,0.416,u) * (1.0 - smoothstep(0.416,0.69,u))
		var extension := (0.088 * aim - 0.21 * kick) if firing else 0.0
		_skeleton.set_bone_pose_position(part[0],part[1] + part[2] * extension)

func clear_pose() -> void:
	if not _active:
		return
	if _species_id == 9: _cannon_pose(0.0,false)
	_active = false
	if _support: _support.shift = 0.
	_drive = 0.0
	_load_pitch = 0.0
	_paw_anchors.clear()
	_paw_release.clear()
	_paw_pivot = 0.0
	for leg in _legs:
		leg.planted = false
		leg.turn_offset = Vector3.ZERO
	_stride_weight = 0.0
	_pivot_time = 0.0
	_landing_time = 0.0
	_landing_lift = 0.0
	if not _cycles:
		_step_weight = 0.0
	position = Vector3.ZERO
	rotation = Vector3.ZERO
	scale = Vector3.ONE
	for joint in _joints:
		joint.current = joint.rest
		_skeleton.set_bone_pose_rotation(joint.index, joint.rest)
		if (_webbed_feet and joint.role == "foot") or joint.role == "step":
			_skeleton.set_bone_pose_position(joint.index, _skeleton.get_bone_rest(joint.index).origin)


# Wind-up (anticipation) -> explosive strike -> damped recovery curve in [-0.35, 1.0].
func _attack_curve(t: float) -> float:
	if t < 0.24:
		var u := t / 0.24
		return -0.32 * sin(u * PI) ** 2
	elif t < 0.56:
		var u := (t - 0.24) / 0.32
		return smoothstep(0.0, 1.0, u)
	else:
		var u := (t - 0.56) / 0.44
		return (1.0 - smoothstep(0.0, 1.0, u)) * exp(-2.4 * u * u)


func update_pose(clip: StringName, delta: float, progress: float, distance := -1.0, center_steps := false) -> void:
	if delta > 0.25:
		_paw_anchors.clear()
		_paw_release.clear()
		for leg in _legs:
			leg.planted = false
			leg.turn_offset = Vector3.ZERO
	_active = true
	if _support: position.y -= _support.shift
	position.y -= _landing_lift
	_landing_lift = 0.0
	if not center_steps:
		_pivot_time = 0.0
	if not center_steps or clip != &"Idle":
		_landing_time = 0.0
	var running := clip == &"Run"
	var moving := running or clip == &"Walk"
	var flying := clip == &"Fly"
	var striking := clip in [&"Attack", &"Swipe", &"Lunge", &"Cast"]
	var hurting := clip == &"Hurt"
	var speed := 15.5 if running else (9.5 if moving else (12.5 if flying else 3.2))
	if moving and _profile == &"biped":
		speed = 18.8 if running else 14.4
	var paw_rig := _field_dex in [111,128,134,136]
	var paw_step := paw_rig and moving and distance >= 0.0
	if paw_step and delta > 0.0:
		speed = TAU * distance / (1.1 * delta)
	var short_steps := not paw_rig and moving and distance >= 0.0 and delta > 0.0
	if short_steps:
		# Change cycle length gradually, preserving the planted foot's distance
		# from mid-stance as the companion accelerates to catch up.
		distance /= _step_scale
		var stride := clampf(0.58 + 0.11 * distance / delta, 0.64, 1.58)
		var next := lerpf(_cycle_distance, stride, 1.0 - exp(-9.0 * delta))
		_phase += (fposmod(_phase + PI * 0.5, PI) - PI * 0.5) * (_cycle_distance / next - 1.0)
		_cycle_distance = next
		speed = TAU * distance / (_cycle_distance * delta)
	elif _step_weight > 0.0 and not _cycles:
		# A stop can arrive anywhere in the swing. Ease out of the actual pose.
		# Gather the short paws in a final bound before turning to the trainer.
		# Only full running strides qualify, never a tap, walk or battle pose.
		if _profile == &"partner_mouse" and center_steps and clip == &"Idle" and _step_weight > .85 and _cycle_distance > 1.2:
			# A stop during the turn completes the same arc.
			if _pivot_time <= 0.0:
				_landing_time = GATHER_SECS
		_step_weight = 0.0
		for leg in _legs:
			leg.planted = false
			leg.turn_offset = Vector3.ZERO
		for joint in _joints:
			if joint.role in ["leg", "knee", "foot"]:
				joint.current = _skeleton.get_bone_pose_rotation(joint.index)
	_phase = fposmod(_phase + delta * speed, TAU)
	_soft_phase = fposmod(_soft_phase + 0.75 * delta * speed, TAU)
	_ear_phase = fposmod(_ear_phase + (1.0 if moving else 0.6) * delta * speed, TAU)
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
	# Separate downstroke and recovery. Delay distal segments on reversal.
	var bird := _species_id == 18
	var turtle := _species_id == 9
	var hound := _species_id == 59
	var mouse := _profile == &"partner_mouse"
	var drive := _phase + 0.21 * sin(_phase) if bird else _phase
	var wave := sin(drive)
	var diag_wave := sin(_phase + PI * 0.85)
	_stride_weight = lerpf(_stride_weight, 1.0 if moving else 0.0, 1.0 - exp(-14.0 * delta))
	var t := clampf(progress, 0.0, 1.0)
	if mouse and not in_portrait and not follows_trainer:
		_resting = _resting + delta if clip == &"Idle" else 0.0
		var check_in := smoothstep(0.08,0.39,_resting) * (1.0 - smoothstep(1.1,1.58,_resting))
		_attention = lerpf(_attention,check_in,1.0-exp(-12.0*delta))
	elif follows_trainer:
		_attention = 0.0
	var pounce := sin(PI * smoothstep(0.08,0.94,t)) if striking else 0.0
	var load_up := sin(PI * smoothstep(0.0,0.38,t)) if striking else 0.0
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
		&"biped", &"partner_mouse":
			# Long tails pull the mesh center behind the feet. Turn around
			# mid-stance and retain that center when coming to rest.
			if center_steps:
				target_pos.z = -_stance_z
			if short_steps:
				# The partner's heel follows the shin as well as the foot.
				# Keep the hips high enough to clear it during push-off.
				var stance_height := 0.024 if _profile == &"partner_mouse" else -0.012
				target_pos.y = (stance_height - 0.022 * wave * wave) * _step_scale
				target_rot.x = 0.14
				target_rot.z = 0.017 * wave
				stretch_y = 1.0
			elif moving and _profile == &"biped":
				target_pos.y -= (0.028 if running else 0.015) * _stride_weight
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
	if (_joints.is_empty() or _skeleton.name == &"FieldSkeleton") and moving and _profile == &"ground":
		# Baked single-mesh species carry their weight over the planted side.
		var swing := wave * _stride_weight
		target_pos.x = 0.045 * swing
		target_rot.z = 0.095 * swing
		target_rot.x = 0.055 * cos(2.0 * _phase) * _stride_weight
		stretch_y = 1.0 - 0.035 * cos(2.0 * _phase) * _stride_weight
	if _species_id in [10,13]:
		var crawl := 0.10 * wave * _stride_weight
		target_rot.x += 0.62 + crawl
		target_pos.y *= 0.18
		target_pos.y -= (.275 if _species_id == 10 else .178) - .009 * _stride_weight
	elif _species_id in [137,138]:
		target_rot.x += (0.093 if running else 0.071) * _stride_weight
		if _species_id == 138 and moving:target_pos.y+=.042 if running else .021
		target_pos.z += 0.10 * wave * _stride_weight
	if _species_id in [116,117,131]:
		var push := (0.19 if running else 0.11) * _stride_weight
		target_rot.x += push * (0.7 + 0.45 * cos(_phase))
		target_rot.z += push * sin(_phase - 0.55)
		target_pos.y += 0.4 * push * (1.0 + cos(_phase - 0.35))
		if _species_id == 131 and moving:
			target_rot.z *= .34
			target_rot.x *= .36
			target_pos.y = .033+.014*wave
	elif _species_id in [41,49]:
		target_rot.z += 0.15 * wave * _stride_weight
		target_pos.y += 0.10 * (1.0 - cos(_phase)) * _stride_weight
	elif _species_id == 20:
		target_rot.x += 0.13 + 0.09 * _stride_weight
		target_pos.y += 0.154 + .038 * _stride_weight
	elif _species_id == 138 and moving:
		target_pos.x = 0.065 * wave * _stride_weight
		target_rot.z = 0.14 * wave * _stride_weight
		target_rot.y = 0.19 * cos(_phase) * _stride_weight
		target_pos.y = 0.055 * absf(wave)
	elif _species_id == 23:
		target_pos.y -= 0.033
		target_rot.y += 0.25 * sin(_phase)
	elif _species_id == 24:
		target_pos.y -= .03
	if _boxing and moving:
		target_pos.x = -0.039 * cos(_phase) * _stride_weight
		target_rot.x = 0.12 * _stride_weight
		target_pos.y *= 0.48
	if _field_dex == 106 and moving:
		target_pos.x = -0.067 * cos(_phase) * _stride_weight
		target_rot.z = 0.08 * cos(_phase) * _stride_weight
		target_rot.y = 0.12 * wave * _stride_weight
		target_rot.x = 0.14 + 0.07 * sin(2.0 * _phase)
	if _field_dex in [109,110] and moving:
		target_pos.y = 0.075 + 0.073 * sin(_phase)
		target_rot.x = 0.18 + 0.075 * cos(_phase)
		target_rot.z = 0.12 * sin(_phase - 0.6)
	if _field_dex in [100,101] and moving:
		# A single forward bound with a short compression on contact.
		var lift := maxf(0.0, 0.58 - 0.58 * cos(_phase) - 0.16)
		target_pos = Vector3(0.0, lift * (0.29 if running else 0.18), -0.048 * wave) * _stride_weight
		target_rot = Vector3(-wave * 0.47, 0.0, 0.02 * wave) * _stride_weight
		stretch_y = 1.0 - 0.085 * maxf(0.0,cos(_phase)) * _stride_weight
	if _heavy_tail and clip == &"Walk":
		# Compensate the bind envelope beneath the raised tail during stance.
		target_pos.y -= (0.044 - 0.015 * cos(2.0 * _phase)) * smoothstep(0.4, 0.95, _stride_weight)
	if _hoofed and moving:
		target_pos.y = 0.04 * wave * wave * _stride_weight
		target_rot.x += 0.055 * sin(2.0*_phase) * _stride_weight
	if _field_dex in [96,97,106,125,126] and moving:
		target_rot.z *= 0.42
		target_rot.x *= 0.3
		target_pos.y *= 0.22
	if paw_rig:
		var heading: float = get_parent().rotation.y
		var yaw_rate := absf(angle_difference(_paw_heading,heading)) / maxf(delta,0.001)
		_paw_heading = heading
		# Gather the feet into a short pivot bound when reversing direction.
		_paw_pivot = move_toward(_paw_pivot,smoothstep(1.5,5.0,yaw_rate) if paw_step else 0.0,delta*16.0)
	if paw_step:
		target_rot = Vector3.ZERO
		target_pos = Vector3.UP * 0.115 * _paw_pivot
		stretch_y = 1.0
	# Secondary motion is layered on top of species-specific contact solvers.
	var secondary := _secondary_dex > 0
	var follow := sin(_phase - 0.58)
	var recoil := sin(TAU * t) * sin(PI * t) if striking or hurting else 0.0
	var living := sin(_idle_time * 2.1 + _personality_seed * TAU)
	if secondary:
		if _winged or _profile == &"hover" or flying:
			target_rot.z += 0.053 * sin(_idle_time * 1.6) + 0.10 * recoil
			target_pos.y += (0.026 + 0.021 * _stride_weight) * (1.0 - cos(_phase - 0.62))
		elif _profile in [&"swim",&"slither"]:
			target_rot.y += 0.056 * follow
			target_rot.z += 0.038 * cos(_phase - 0.38)
		elif not paw_step and not short_steps:
			target_rot.y += 0.098 * recoil + 0.015 * living
			target_rot.x += (0.041 if _quadruped else 0.023) * follow * _stride_weight
		if striking or hurting:
			target_pos.z -= 0.065 * recoil
	var load_pitch := _transfer_load(1.0 if running else (0.46 if moving else 0.0), delta)
	if not paw_step and not flying and not striking and not hurting and _profile in [&"ground", &"biped"]:
		target_rot.x += load_pitch
	if bird:
		var lift := 0.5 - 0.5 * cos(drive - 0.72)
		target_pos.y = 0.34 + 0.16 * lift + 0.19 * load_up - 0.17 * pounce
		target_pos.z += 0.52 * pounce - 0.17 * load_up
		target_rot.x += 0.082 * cos(drive) + 0.34 * accent - 0.17 * load_up
		target_rot.z += 0.086 * sin(_idle_time * 1.9)
		stretch_y = 1.0
	elif turtle:
		_cannon_pose(t,striking)
		target_pos.y -= 0.045 * load_up
		# The shell stays rigid while the body loads and recoils.
		stretch_y = 1.0
		target_rot.y += 0.09 * attack_envelope + 0.12 * load_up - (0.13 * impact if hurting else 0.0)
		target_rot.x *= 0.36
		target_rot.x += 0.18 * maxf(0.0, -attack_envelope) - 0.11 * attack_envelope
		target_pos.z += -0.085 * attack_envelope - (0.12 * impact if hurting else 0.0)
	elif hound and moving:
		target_rot.x += 0.105 * sin(_phase - 0.48)
		target_pos.y = 0.008 + 0.032 * (1.0 - cos(_phase - 0.45))
		stretch_y = 1.0
	if _species_id == 102:
		target_pos.y += .12
	elif _species_id == 137:
		target_pos.y += .048
	if _species_id == 74:
		target_pos.y += .124+.056*sin(_idle_time*2.14)
	elif _species_id == 151:
		target_pos.y += .077+.032*sin(_idle_time*2.62)+.051*_stride_weight
	# The long toe pads extend beyond each leg's procedural pivot. Lift
	# into forward reach and settle back over the sole between strides.
	if _field_dex in [125,126]:
		target_pos.y += (.024 + (.148 if running else .113)*absf(wave)) * _stride_weight
	elif _species_id in [26,44,52,62,63,64,123]:
		# Long feet roll over the toe at mid-stance. Fade the clearance
		# with stride to keep the idle pose and the battle stance grounded.
		var transfer := absf(cos(_phase))
		var reach := .018 if _species_id in [26,63,64] else .004
		target_pos.y += (reach+(.051 if running else .028)*transfer)*_stride_weight
		if _species_id==26:target_pos.y+=.016
		if moving:target_rot.x*=.38
	elif _species_id in [3,19,46,79]:
		target_pos.y += (.029 if _species_id in [3,46,79] else .015) + .008*_stride_weight
		if _species_id == 46:
			target_pos.y -= (.081 if running else .052)*_stride_weight
		if moving:target_rot.x *= .23
	elif _species_id in [98,99,95]:
		target_rot.z *= .42
		if moving:target_rot.x *= .19
	elif paw_rig and not paw_step:
		var pad := (.022+(.071 if running else .047)*absf(wave))
		if _field_dex == 128:pad*=.16
		if _field_dex == 136:pad*=.73
		target_pos.y += pad*_stride_weight
		if moving:target_rot.x *= .25
	position = position.lerp(target_pos, root_blend)
	rotation = rotation.lerp(target_rot, root_blend)
	var inv_xz := 1.0 / sqrt(clampf(stretch_y, 0.82, 1.22))
	scale = scale.lerp(Vector3(inv_xz, stretch_y, inv_xz), root_blend)
	var bone_blend := 1.0 - exp(-(22.0 if striking or hurting else 16.0) * delta)
	# Shared by every joint of this actor, including Web builds.
	var biped_step := _profile == &"biped" and moving
	var swing_cos := -cos(_phase) if biped_step else 0.0
	var limb_response := 1.0 - exp(-(26.0 if running and not short_steps else 48.0) * delta) if biped_step else bone_blend
	var arm_response := 1.0 - exp(-76.0 * delta) if short_steps else bone_blend
	for joint in _joints:
		if short_steps and joint.role in ["leg", "knee", "foot"]:
			continue
		var amount := 0.0
		var stride := wave * float(joint.side)
		# A planted leg travels toward the tail while its opposite clears the ground.
		var swing := maxf(0.0, swing_cos * float(joint.side)) if biped_step else 0.0
		if biped_step and running:
			# Accelerate through contact, easing out before the leg reverses.
			stride *= 1.0 + 0.40 * (1.0 - stride * stride) * (1.0 - swing)
		var front_stride := (diag_wave if _quadruped else -wave) * float(joint.side)
		if joint.segment == 2 and joint.role in ["arm", "elbow"]:
			front_stride = -front_stride * 0.72
		var lag := float(joint.segment - 1)
		if hound and running:
			var lead := 0.99 * float(joint.side)
			stride = sin(_phase + lead)
			front_stride = sin(_phase + 2.94 + lead)
		var rot_q := Quaternion.IDENTITY
		match joint.role:
			"leg":
				amount = stride * (0.82 if running else 0.48) * _stride_weight
				if _species_id == 20:
					amount = 0.39 + 0.58 * stride * _stride_weight
				if _hoofed:
					amount *= 1.27
				if biped_step:
					amount = (stride * (0.91 if running else 0.67) - 0.35 * swing) * _stride_weight
				if _boxing and biped_step:
					amount = (stride * (0.64 if running else 0.41) - 0.27 * swing) * _stride_weight
				rot_q = Quaternion(joint.axis, amount)
				if _stance_opening > 0.0:
					rot_q = Quaternion(joint.axis_z, float(joint.outward) * _stance_opening * _stride_weight) * rot_q
			"knee":
				amount = maxf(0.0, -stride) * (0.92 if running else 0.56) * _stride_weight
				if biped_step:
					amount = swing * (1.03 if running else 0.82) * _stride_weight
				rot_q = Quaternion(joint.axis, amount)
			"foot":
				if _webbed_feet:
					var rest := _skeleton.get_bone_rest(joint.index).origin
					var ankle := _skeleton.get_bone_pose_position(joint.index)
					_skeleton.set_bone_pose_position(joint.index, ankle.lerp(rest, bone_blend))
				amount = -0.26 * maxf(0.0, -stride) * _stride_weight
				if biped_step:
					amount = (-0.48 * stride - 0.32 * swing) * _stride_weight
				rot_q = Quaternion(joint.axis, amount)
			"elbow":
				amount = -0.28 * maxf(0.0, -front_stride) * _stride_weight - 0.22 * impact
				if _boxing and (moving or clip == &"Idle"):
					amount = lerpf(amount, 1.32 + 0.24 * front_stride, _stride_weight)
				rot_q = Quaternion(joint.axis, amount)
			"arm":
				if _quadruped:
					amount = front_stride * (1.30 if _hoofed else 1.0) * (0.74 if running else 0.46) * _stride_weight - 0.28 * accent
				else:
					amount = front_stride * (0.64 if running else 0.42) * _stride_weight - 0.38 * accent
				if biped_step:
					amount -= 0.19 + 0.12 * swing
				if _boxing and (moving or clip == &"Idle"):
					amount = lerpf(amount, -0.63 + 0.38 * front_stride, _stride_weight)
				if _species_id == 46:
					# Large pincers pivot above their tips. Open the elbow on
					# the forward beat instead of driving the claw down.
					amount = minf(.018,amount*.52) - .047*_stride_weight
				elif _species_id in [3,19,79] and moving:
					amount = minf(.123,amount*.84)
				if joint.soft_arm:
					amount += 0.09 * sin(_soft_phase + float(joint.side) * 0.8) * (1.0 - _stride_weight)
				if clip == &"Swipe":
					amount += float(joint.side) * 1.10 * accent
				rot_q = Quaternion(joint.axis if short_steps or _boxing else joint.axis_x, amount)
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
				if has_meta("collector_tail"):
					tail_amp *= 0.18
				if _species_id == 20:
					tail_amp *= 0.52
				if _species_id == 38:
					tail_amp *= .272
				if _species_id in [10,13]:
					tail_amp *= 0.45
				var yaw_t := sin(_phase - lag * 0.48) * tail_amp / (1.0 + lag * 0.20)
				if has_meta("collector_tail"):
					yaw_t += 0.151 / (1.0 + lag * 0.20)
				var pitch_t := sin(2.0 * _phase - lag * 0.6) * (tail_amp * 0.45) / (1.0 + lag * 0.22) + (0.18 * accent if striking else 0.0)
				if has_meta("collector_tail"):
					pitch_t -= 0.021 / (1.0 + lag * 0.20)
				if _species_id in [6,151]:
					pitch_t *= .68
					if lag<1.:pitch_t += .126 if _species_id == 6 else .147
				if _species_id in [10,13]:
					pitch_t += (0.92 if lag < 1 else 0.06) + 0.14 * sin(_phase - lag) * _stride_weight
				rot_q = Quaternion(joint.axis_y, yaw_t) * Quaternion(joint.axis_x, pitch_t)
			"ear":
				var ear_bounce := (0.12 if running else 0.075) * sin(_ear_phase - lag * 0.45 + joint.side)
				amount = float(joint.side) * (0.22 * impact + ear_bounce + fidget_chirp * 0.24)
				rot_q = Quaternion(joint.axis, amount)
			"chest":
				var breath := sin(_idle_time * 2.4) * 0.045 * (1.0 - _stride_weight)
				var pitch_c := (0.045 if moving else 0.0) * wave + breath - 0.18 * accent
				var yaw_c := sin(_phase) * (0.18 if biped_step else 0.085) * _stride_weight
				rot_q = Quaternion(joint.axis_x, pitch_c) * Quaternion(joint.axis_y, yaw_c)
			"jaw":
				amount = 0.54 * maxf(0.0, accent) if clip == &"Cast" else (0.08 * maxf(0.0, wave) if running else (0.03 * maxf(0.0, sin(_idle_time * 2.4)) + fidget_chirp * 0.28))
				rot_q = Quaternion(joint.axis, amount)
			"crest":
				var spread := 0.48 + 0.10 * sin(_phase + float(joint.side))
				rot_q = Quaternion(joint.axis_z,-float(joint.side) * spread) * Quaternion(joint.axis_y,0.22 * float(joint.side) + 0.16 * sin(_phase + 1.8 * float(joint.side))) * Quaternion(joint.axis_x,0.14 * float(joint.side) + 0.095 * cos(_phase))
			"cluster":
				rot_q = Quaternion(joint.axis_x, 0.12 + 0.035 * sin(_phase)) * Quaternion(joint.axis_y, 0.08 * wave)
			"relax":
				var swing_arm := -stride * (0.31 if _field_dex == 97 else 0.42) * _stride_weight + sin(_phase + float(joint.side)) * 0.085 - accent * 0.48
				if _field_dex == 106:
					swing_arm += (-0.41 - 0.34 * stride) * _stride_weight
				rot_q = Quaternion(joint.neutral.inverse() * joint.axis_x, swing_arm)
			"spring":
				var lift := maxf(0.0, cos(_phase) * float(joint.side))
				rot_q = Quaternion(joint.axis_x, lift * 1.5 * _stride_weight)
			"step":
				if _field_dex in [111,128,134,136]:
					# Flatten projected paw speed through stance, preserving full reach.
					var flatten := 0.294 if running else 0.2765
					stride *= 1.0 - flatten * (1.0 - stride * stride)
				var lift := maxf(0.0, cos(_phase) * float(joint.side)) if _field_dex == 106 else 0.0
				rot_q = Quaternion(joint.axis_x, (stride * (0.55 if running else 0.39) - 1.12 * lift) * _stride_weight)
				if _stance_opening > 0.0:
					rot_q = Quaternion(joint.axis_z, float(joint.outward) * _stance_opening * _stride_weight) * rot_q
			"serpent":
				# Keep the head level while opposing bends travel along the spine.
				var bend := 0.30 + (0.035 + 0.055 * _stride_weight) * sin(_phase)
				if _species_id in [23,24]:
					bend = 0.53 + (0.07 + 0.15 * _stride_weight) * sin(_phase)
				var arc := [-bend, 1.9*bend, -0.9*bend, -0.32, 0.45, 0.65]
				if _species_id in [23,24]:
					var travel := 0.11 + 0.23 * _stride_weight
					var spine := travel * sin(_phase - 1.2)
					var neck := travel * sin(_phase + 0.35)
					arc = [-bend+spine, 1.52*bend+neck-spine, -0.52*bend-neck,
						-0.16+travel*sin(_phase-2.5)-spine, 0.44+travel*cos(_phase-2.1), 0.54+travel*sin(_phase-4.6)]
				var roll := float(arc[int(lag)])
				if _species_id == 24:
					roll += (0.26 if running else 0.15) * _stride_weight * sin(_phase - lag * 1.45)
				if lag >= 3:
					roll += 0.19 * sin(_phase - lag * 0.78)
				rot_q = Quaternion(joint.axis_z, roll) * Quaternion(joint.axis_x, -accent * 0.15 if lag == 1 else 0.0)
			"coil":
				var ripple := _phase - lag * (0.74 if _field_dex == 148 else 0.55)
				# Relative arc angles sum to zero so the head stays upright.
				const CURVE := [-0.70,-0.32,0.08,0.31,0.47,0.52,0.36,0.16,-0.08,-0.25,-0.31,-0.24]
				const LONG_CURVE := [0.75,0.43,-0.14,-0.52,-0.66,-0.45,-0.10,0.25,0.43,0.28,-0.07,-0.20]
				var curl := float(LONG_CURVE[int(lag)] if _field_dex == 148 else CURVE[int(lag)]) + sin(ripple) * (0.05 + 0.06 * _stride_weight)
				if _field_dex == 95:
					curl = (0.035 + (0.18 if running else 0.125) * _stride_weight) * sin(_phase - lag * PI / 3.0)
					if lag<1.:curl*=.3
				rot_q = Quaternion(joint.axis_z,curl) * Quaternion(joint.axis_x,0.045 * cos(ripple) - 0.02 * accent)
			"flex":
				var bend := 0.035 + 0.055 * _stride_weight
				if _profile in [&"swim", &"slither"]:
					bend *= 1.6
				if _species_id in [60,116,117,131]:
					bend += (0.23 if running else 0.12) * _stride_weight
				var twist := sin(_phase - 0.48) * bend
				rot_q = Quaternion(joint.axis_y, twist) * Quaternion(joint.axis_x, 0.024 * cos(_phase) - accent * 0.11)
				if _species_id == 60:
					rot_q = Quaternion(joint.axis_z,0.68 + 0.23 * wave) * Quaternion(joint.axis_x,0.12 * cos(_phase) * _stride_weight)
			"fin":
				var span := 0.26 if flying else (0.055 + (0.38 if running else 0.21) * _stride_weight)
				if _field_dex in [98,99]:
					# These two lateral chains are pincers and legs. Keep
					# their tips planted and alternate the leading side.
					span = .019+.045*_stride_weight
					rot_q = Quaternion(joint.axis_z,sin(_phase-.2)*span) * Quaternion(joint.axis_x,.13*wave*float(joint.side)*_stride_weight)
				else:
					rot_q = Quaternion(joint.axis_z, float(joint.side) * (sin(_phase - 0.2) * span + 0.12 * accent))
			"leaf":
				var sway := sin(_soft_phase - lag * 0.55 + float(joint.side) * 0.6)
				var fold := (0.065 * sway + 0.17 * impact) / (1.0 + lag)
				rot_q = Quaternion(joint.axis_z, fold * float(joint.side))
			"feeler":
				# Fitted to the five/six-link rest lengths for ~16% tip travel.
				var long_chain: bool = joint.chain_length == 6
				var lag_angle := lag * (0.4 if long_chain else 0.5)
				var bend := (0.069 if long_chain else 0.073) / (1.0 + 0.18 * lag)
				if _species_id == 72:
					bend *= 1.0 + 1.2 * _stride_weight
				var ripple: float = _phase - lag_angle + joint.offset
				rot_q = Quaternion(joint.axis_z, sin(ripple) * bend * float(joint.side)) * Quaternion(joint.axis_x, cos(ripple) * bend * 0.35)
			"head":
				# Curious alive head-look & playful cocked tilt in Idle; dynamic pitch in combat/run.
				var idle_w := 1.0 - _stride_weight
				var glance_y := (sin(_idle_time * 0.72 + lag * 2.094) * 0.16 + sin(_idle_time * 1.35) * 0.06) * idle_w + fidget_cock * 0.22
				var tilt_z := sin(_idle_time * 0.52) * 0.075 * idle_w + fidget_cock * 0.28
				var pitch_h := -0.16 * accent + sin(_phase - 0.52) * (0.055 if moving else 0.038)
				rot_q = Quaternion(joint.axis_x, pitch_h) * Quaternion(joint.axis_y, glance_y) * Quaternion(joint.axis_z, tilt_z)
		if secondary:
			var delayed := sin(_phase - 0.53 * lag - 0.48)
			match joint.role:
				"wing":
					rot_q *= Quaternion(joint.axis_x, 0.12 * delayed * (0.35 if not moving and not flying else 1.0))
				"tail","feeler","fin","serpent","leaf":
					rot_q *= Quaternion(joint.axis_y, (0.038*delayed+0.066*recoil)/(1.0+0.45*lag))
				"head":
					rot_q *= Quaternion(joint.axis_x, 0.066 * recoil - 0.026 * follow * _stride_weight)
				"arm","chest":
					rot_q *= Quaternion(joint.axis_y, 0.082 * recoil + 0.033 * follow * _stride_weight)
				"ear","crest":
					rot_q *= Quaternion(joint.axis_x, 0.072*living + 0.046*delayed)
		if bird and joint.role == "leg":
			rot_q *= Quaternion(joint.axis_x,0.49 + 0.13 * cos(drive) - 0.83 * pounce)
		elif bird and joint.role == "foot":
			rot_q *= Quaternion(joint.axis_x,-0.28 + 0.59 * pounce)
		elif turtle and joint.role in ["leg","knee","foot"]:
			var bend := 0.28 * load_up
			rot_q *= Quaternion(joint.axis_x,(-2.0 if joint.role=="knee" else 1.0)*bend)
		elif mouse and joint.role == "head":
			rot_q *= Quaternion(joint.axis_y, -0.56*_attention)*Quaternion(joint.axis_x,-0.43*_attention)
		elif hound and joint.role == "chest":
			rot_q *= Quaternion(joint.axis_x, -0.17 * sin(_phase - 0.84) * _stride_weight)
		elif mouse and joint.role == "chest":
			rot_q *= Quaternion(joint.axis_x, (0.24 + 0.09 * cos(_phase)) * _stride_weight)
		elif bird and joint.role == "wing":
			var reach := 0.16 if clip == &"Idle" else 0.83 + 0.12 * cos(_idle_time * 2.0)
			rot_q = Quaternion(joint.axis_z, float(joint.side) * (reach * wave + 0.24 * accent - 0.32 * maxf(0.0,-accent))) * Quaternion(joint.axis_x, (0.09 if clip == &"Idle" else 0.25) * cos(drive))
		elif bird and joint.role == "elbow":
			rot_q = Quaternion(joint.axis_z, float(joint.side) * ((0.08 if clip == &"Idle" else 0.29) * sin(drive - 0.86) - 0.10 - 0.44 * accent))
		elif turtle and joint.role == "arm":
			rot_q *= Quaternion(joint.axis_x, 0.60 + 0.12 * sin(_idle_time * 2.4) - 0.41 * attack_envelope + 0.27 * float(joint.side) * (accent + load_up))
		elif turtle and joint.role == "elbow":
			rot_q *= Quaternion(joint.axis, 0.54 - 0.36 * attack_envelope)
		elif mouse and joint.role == "ear":
			var pulse := pow(maxf(0.0, cos(2.8 * _idle_time + 0.36 * float(joint.side))), 12.0)
			rot_q *= Quaternion(joint.axis_x, (0.36 if joint.side>0 else -0.12)*_attention + 0.33 * pulse - 0.19 * _stride_weight * cos(_phase - 0.5 * lag))
		elif mouse and joint.role == "tail":
			rot_q *= Quaternion(joint.axis_x, 0.165 * sin(_phase - 0.64 * lag))
		elif hound and joint.role == "head":
			rot_q *= Quaternion(joint.axis_x, -0.047 * sin(_phase - 0.58) * _stride_weight)
		if paw_rig and joint.role == "step":
			var rest := _skeleton.get_bone_rest(joint.index).origin
			if paw_step:
				# Opposite diagonal pairs share stance. Match backward travel to actor displacement.
				var paw_phase := fposmod(_phase / TAU + (0.5 if joint.side > 0 else 0.0),1.0) - 0.5
				var z := -1.1 * paw_phase
				var y := 0.0
				if absf(paw_phase) > 0.25:
					var u := (fposmod(paw_phase,1.0)-0.25)*2.0
					z += 1.1 * (smoothstep(0.0,1.0,u) - (1.0 if paw_phase < 0 else 0.0))
					y = 0.11 * sin(PI*u)
				var frame: Transform3D = get_parent().global_transform.affine_inverse() * _skeleton.global_transform * _skeleton.get_bone_global_pose(0)
				rest += frame.basis.inverse() * Vector3(0,y,z * (1.0 - 0.32 * _paw_pivot))
				rot_q = Quaternion.IDENTITY
				var world: Transform3D = get_parent().global_transform
				var paw := world * (frame * rest)
				var offset := _support_offset(joint.index, paw, paw_phase, _paw_pivot)
				if not offset.is_zero_approx():
					rest += (world.basis * frame.basis).inverse() * offset
			else:
				_paw_anchors.erase(joint.index)
				_paw_release.erase(joint.index)
			_skeleton.set_bone_pose_position(joint.index,rest)
		var target_q: Quaternion = (joint.neutral * rot_q).normalized()
		var response := limb_response if biped_step and joint.role in ["leg", "knee", "foot", "arm"] else bone_blend
		if short_steps and joint.role == "arm":
			response = arm_response
		if _landing_time > 0.0 and joint.role in ["leg", "knee", "foot"]:
			# Hold the push-off pose until the sole clears the ground.
			response *= smoothstep(0.0, .10, GATHER_SECS - _landing_time)
		joint.current = (joint.current as Quaternion).slerp(target_q, response).normalized()
		_skeleton.set_bone_pose_rotation(joint.index, joint.current)
	if short_steps:
		_place_short_steps()
	if _pivot_time > 0.0:
		_pivot_time = maxf(0.0, _pivot_time - delta)
		_landing_lift = 4.9 * _pivot_time * (PIVOT_SECS - _pivot_time)
	elif _landing_time > 0.0:
		_landing_time = maxf(0.0, _landing_time - delta)
		_landing_lift = 4.9 * _landing_time * (GATHER_SECS - _landing_time)
	position.y += _landing_lift
	if _support:
		position.y += _support.solve(_skeleton, transform, moving or clip == &"Idle", delta)
