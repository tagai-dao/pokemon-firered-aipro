extends SkeletonModifier3D
## Additive facial posing only. No changes to rest data, shared clips, or the
## current walk / action. All measurements use the existing rig's local units.
var blink := .0
var grin := .0
var _rotation := {}
var _travel := 1.
var _greeting := {}
var _sockets: Array[PackedInt32Array] = []
var _lip := {}

func prepare(s: Skeleton3D, model: Node3D, actor: String) -> bool:
	if actor == "lets_go_pikachu":
		for side in ["L", "R"]:
			var ids := PackedInt32Array()
			for part in ["RootEye", "UpperEyelid", "LowerEyelid"]:
				var bone := s.find_bone(side+part)
				if bone < 0: return false
				ids.append(bone)
			_sockets.append(ids)
		for part in ["LSideLip", "RSideLip", "LowerJaw", "LowerLip", "UpperLip", "Nose",
				"LUpperLipA", "RUpperLipA", "LLowerLipA", "RLowerLipA", "LLowerLipB", "RLowerLipB",
				"LUpperLipB", "RUpperLipB"]:
			var bone := s.find_bone(part)
			if bone < 0: return false
			_lip[part] = bone
		return true
	# These rigs close their lids at the same point within their local
	# reaction clip. Take only eyelid rotations. No hit animation is played.
	var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player == null or not player.has_animation(&"Hurt"): return false
	if actor=="149": _travel=1.055
	var clip := player.get_animation(&"Hurt")
	for track in clip.get_track_count():
		if clip.track_get_type(track) != Animation.TYPE_ROTATION_3D: continue
		var path := clip.track_get_path(track)
		if path.get_subname_count() != 1: continue
		var key := String(path.get_subname(0))
		if not key.contains("_eyelid_"): continue
		var id := s.find_bone(key)
		if id < 0:continue
		_rotation[id] = clip.rotation_track_interpolate(track,.241)
		# A playful left wink versus a restrained right-sided squint.
		_greeting[id] = (1. if key.begins_with("left_") else .0) if actor=="149" else (.21 if key.begins_with("left_") else .85)
	return not _rotation.is_empty()

func react(index: int) -> void:
	blink = [.0, .49, 1., 1.][index]
	grin = 1. if index == 3 else .0
	# Also refresh skeletons held still by the photo mode.
	var sk := get_skeleton()
	if sk and sk.get_bone_count() > 0:
		sk.set_bone_pose_rotation(0,sk.get_bone_pose_rotation(0))

func _process_modification() -> void:
	if blink < .0001: return
	var sk := get_skeleton()
	for joint: int in _rotation:
		var q := sk.get_bone_pose_rotation(joint)
		sk.set_bone_pose_rotation(joint, q.slerp(_rotation[joint],blink*_travel*(_greeting[joint] if grin>0. else 1.)))
	for ids in _sockets:
		var pivot := sk.get_bone_global_pose(ids[0]).origin
		var high := sk.get_bone_global_pose(ids[1]).origin - pivot
		var low := sk.get_bone_global_pose(ids[2]).origin - pivot
		var axis := high.cross(low).normalized()
		if axis.is_zero_approx(): continue
		var sweep := high.angle_to(low) * blink * (1.287+.009*grin)
		# Pivot around the eyeball instead of pulling lid joints straight
		# through it. The lower lashes rise further in the happy pose.
		var split := .399 - .023 * grin
		_swing(sk, ids[1], pivot, Basis(axis, sweep * split))
		_swing(sk, ids[2], pivot, Basis(axis, -sweep * (1.-split)))
	if grin <= .0 or _lip.is_empty(): return
	var left := sk.get_bone_global_pose(_lip.LSideLip).origin
	var right := sk.get_bone_global_pose(_lip.RSideLip).origin
	var nose := sk.get_bone_global_pose(_lip.Nose).origin
	var up := (nose - (left+right)*.5).normalized() * left.distance_to(right) * grin
	_move(sk,"LSideLip",up*.078 + (left-right)*.053)
	_move(sk,"RSideLip",up*.078 - (left-right)*.053)
	_move(sk,"LowerJaw",-up*.226)
	_move(sk,"UpperLip",up*.043)
	_move(sk,"LowerLip",-up*.126)
	for side in ["L","R"]:
		_move(sk,side+"UpperLipA",up*.059)
		_move(sk,side+"LowerLipA",-up*.008)
		_move(sk,side+"LowerLipB",up*.163)
		_move(sk,side+"UpperLipB",up*.073)

func _swing(sk: Skeleton3D, joint: int, origin: Vector3, turn: Basis) -> void:
	var transform_now := sk.get_bone_global_pose(joint)
	transform_now.basis = turn * transform_now.basis
	transform_now.origin = origin + turn*(transform_now.origin-origin)
	sk.set_bone_global_pose(joint,transform_now)

func _move(sk: Skeleton3D, key: String, amount: Vector3) -> void:
	var t := sk.get_bone_global_pose(_lip[key])
	t.origin += amount
	sk.set_bone_global_pose(_lip[key],t)
