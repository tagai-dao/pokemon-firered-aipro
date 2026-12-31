extends RefCounted
## Skin a few support vertices using this frame's bone poses. Calibration
## comes from verification/stance_survey.gd with "fitting". No mesh array
## readback, inverse kinematics or physics queries in the live game.
const SOURCE := "res://assets/coast/support.res"
static var library: Dictionary = {}

var shift := .0
var _binding: Transform3D
var _joints := PackedInt32Array()
var _poses: Array[Transform3D] = []
var _weights := PackedFloat32Array()
var _indices := PackedInt32Array()
var _points := PackedVector3Array()
var _ends := PackedInt32Array()

static func fit(rig: Node3D, bones: Skeleton3D, id: int):
	if id <= 0:
		return null
	if library.is_empty():
		if not ResourceLoader.exists(SOURCE):
			return null
		library = load(SOURCE).get_meta("points", {})
	if not library.has(id):
		return null
	var solver = new()
	if not solver._load(rig, bones, library[id]):
		return null
	return solver

func _load(rig: Node3D, bones: Skeleton3D, samples: Array) -> bool:
	if samples.is_empty():
		return false
	var space := rig.global_transform.affine_inverse()
	var names := {}
	for sample: Array in samples:
		var part_name: String = sample[0]
		if not names.has(part_name):
			var part := rig.find_child(part_name, true, false) as MeshInstance3D
			if not part or part.get_node_or_null(part.skeleton) != bones:
				return false
			var frame := space*part.global_transform
			if not names.is_empty() and not _binding.is_equal_approx(frame):
				return false
			_binding = frame
			names[part_name] = true
		for influence: Array in sample[1]:
			var bone := bones.find_bone(influence[0])
			if bone < 0:
				return false
			var index := _joints.find(bone)
			if index < 0:
				index = _joints.size()
				_joints.append(bone)
			_indices.append(index)
			_points.append(influence[1])
			_weights.append(influence[2])
		_ends.append(_indices.size())
	_poses.resize(_joints.size())
	return not _indices.is_empty()

func solve(bones: Skeleton3D, base: Transform3D, walking: bool, delta: float) -> float:
	var offset := .0
	if walking:
		var frame := base*_binding
		for i in _joints.size():
			_poses[i] = frame*bones.get_bone_global_pose(_joints[i])
		var start := 0
		for stop in _ends:
			var y := .0
			for i in range(start, stop):
				y += (_poses[_indices[i]]*_points[i]).y * _weights[i]
			offset = maxf(offset,-y-.004)
			start = stop
	# Only prevent penetration, never pull the mesh down out of a jump.
	# Release pressure gradually as the support foot leaves the surface.
	offset = minf(offset,.092)
	shift = maxf(offset,lerpf(shift,offset,1.-exp(-32.*delta)))
	return shift
