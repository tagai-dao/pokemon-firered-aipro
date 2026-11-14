extends Node3D
## Maps original movement and combat states to rigs whose GLBs have no matching clip.

const LEGS := {
	"lthigh": 1.0, "rthigh": -1.0,
	"lleg": 0.55, "rleg": -0.55,
}
const ARMS := {"larm": -1.0, "rarm": 1.0}
const TAIL := ["tail", "tail1", "taila", "taila1"]

var _skeleton: Skeleton3D
var _joints: Array[Dictionary] = []
var _winged := false
var _phase := 0.0
var _active := false


func bind(model: Node3D, winged: bool) -> void:
	_winged = winged
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	_skeleton = skeletons[0] as Skeleton3D
	var skeleton_to_model := global_basis.inverse() * _skeleton.global_basis
	for index in _skeleton.get_bone_count():
		var parts := _skeleton.get_bone_name(index).to_lower().split(" ", false)
		if parts.is_empty():
			continue
		var name := parts[-1]
		var role := ""
		var side := 1.0
		var axis := Vector3.RIGHT
		if LEGS.has(name):
			role = "leg"
			side = LEGS[name]
		elif ARMS.has(name):
			role = "wing" if _winged else "arm"
			side = ARMS[name]
			if _winged:
				axis = Vector3.BACK
		elif name in TAIL:
			role = "tail"
			axis = Vector3.UP
		elif name in ["head", "neck"]:
			role = "head"
		if role.is_empty():
			continue
		var basis := (skeleton_to_model * _skeleton.get_bone_global_rest(index).basis).orthonormalized()
		_joints.append({
			"index": index, "role": role, "side": side,
			"axis": basis.inverse() * axis, "rest": _skeleton.get_bone_pose_rotation(index),
		})


func clear_pose() -> void:
	if not _active:
		return
	_active = false
	position = Vector3.ZERO
	rotation = Vector3.ZERO
	scale = Vector3.ONE
	for joint in _joints:
		_skeleton.set_bone_pose_rotation(joint.index, joint.rest)


func update_pose(clip: StringName, delta: float, progress: float) -> void:
	_active = true
	var running := clip == &"Run"
	var moving := running or clip == &"Walk"
	var flying := clip == &"Fly"
	var striking := clip == &"Attack"
	var hurting := clip == &"Hurt"
	var speed := 15.0 if running else (9.0 if moving else (12.0 if flying else 3.0))
	_phase = fposmod(_phase + delta * speed, TAU)
	var wave := sin(_phase)
	var impact := sin(clampf(progress, 0.0, 1.0) * PI)
	var hop := absf(wave) * (0.07 if running else 0.045) if moving else 0.0
	position = Vector3(0.0, hop + (wave * 0.05 if flying else 0.0), 0.0)
	rotation.x = -0.13 * impact if striking else (0.18 * impact if hurting else 0.0)
	rotation.z = 0.07 * wave if moving else 0.0
	scale.y = 1.0 + wave * 0.018 if not striking and not hurting else 1.0
	for joint in _joints:
		var amount := 0.0
		match joint.role:
			"leg":
				amount = wave * (0.42 if running else 0.30) if moving else 0.0
			"arm":
				amount = wave * 0.24 if moving else (-0.5 * impact if striking else 0.0)
			"wing":
				amount = 0.52 * wave if flying or striking else 0.9
			"tail":
				amount = wave * (0.23 if moving or flying else 0.07)
			"head":
				amount = -0.11 * impact if striking else wave * 0.038
		var offset := Quaternion(joint.axis, amount * float(joint.side))
		_skeleton.set_bone_pose_rotation(joint.index, joint.rest * offset)
