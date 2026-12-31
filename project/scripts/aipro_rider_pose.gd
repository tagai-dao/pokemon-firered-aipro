extends RefCounted

var skeleton: Skeleton3D
var joints: Dictionary = {}


func _init(visual: Node3D) -> void:
	skeleton = visual.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton == null:
		return
	for i in skeleton.get_bone_count():
		joints[skeleton.get_bone_name(i)] = i


func apply(visual: Node3D, flying: bool) -> void:
	if skeleton == null:
		return
	var basis := visual.global_basis.orthonormalized()
	skeleton.reset_bone_poses()
	_tilt("Spine2", basis.x, 0.50 if flying else 0.18)
	_tilt("Head", basis.x, -0.22 if flying else -0.08)
	for side in ["L", "R"]:
		var sign_x := 1.0 if side == "L" else -1.0
		_aim(side + "Thigh", side + "Leg", basis * (Vector3(sign_x * .78, -.58, .32) if flying else Vector3(sign_x, -.22, .27)))
		_aim(side + "Leg", side + "Foot", basis * (Vector3(sign_x * .735, -.62, -.36) if flying else Vector3(sign_x * .812, -.48, -.175)))
		_aim(side + "Arm", side + "ForeArm", basis * Vector3(sign_x * .26, -.80, .47))
		_aim(side + "ForeArm", side + "Hand", basis * (Vector3(-sign_x * .12, -.22, .96) if flying else Vector3(sign_x * .06, -.53, .83)))


func gallop(visual: Node3D, ride: Node3D) -> void:
	# A cycling animation makes the hips follow the two pedals. Keep all
	# four riders on the same saddle instead, bracing elbows with the gait.
	if skeleton == null:
		return
	var basis := visual.global_basis.orthonormalized()
	var flex: float = .078 * sin(TAU * ride._gallop_phase * 2.0 - .8) * ride._gallop_weight
	_tilt("Spine2", basis.x, .016 + flex)
	_tilt("Head", basis.x, -.044 - flex * .74)


func brace(ride: Node3D) -> void:
	if skeleton == null:
		return
	var gear: Node3D = ride.gear
	var frame := gear.global_basis.orthonormalized()
	for side in ["L", "R"]:
		var s := 1.0 if side == "L" else -1.0
		var mirror := Vector3(s,1.,1.)
		var hold := gear.to_global(ride.grip * mirror)
		var wrist := hold + frame * Vector3(0., .041, -.057)
		_reach(side+"Arm",side+"ForeArm",side+"Hand",wrist,frame*Vector3(.59*s,-.97,-.25))
		_aim(side+"Hand",side+"FingerC1",frame * Vector3(-.096*s,-.31,1.))
		for finger in ["B","C","D","E"]:
			var root: String = side+"Finger"+finger
			_aim(root+"1",root+"2",frame*Vector3(0.,-.77,.56))
			_aim(root+"2",root+"3",frame*Vector3(0.,-.96,-.28))
		var boot := gear.to_global(ride.rest * mirror) + frame * Vector3(.016*s,.022,-.023)
		var pole := Vector3(.97*s,.42,1.02) if ride.species=="Arcanine" else Vector3(.33*s,.28,1.)
		_reach(side+"Thigh",side+"Leg",side+"Foot",boot,frame*pole)
		_level_boot(side+"Foot",frame,s)


func _level_boot(label: String, frame: Basis, side: float) -> void:
	if not joints.has(label):
		return
	var ankle: int = joints[label]
	var parent := skeleton.get_bone_parent(ankle)
	var shin := skeleton.get_bone_global_pose(parent).basis.orthonormalized()
	var rest := skeleton.get_bone_global_rest(ankle).basis.orthonormalized()
	skeleton.set_bone_pose_rotation(ankle, (shin.inverse() * rest).get_rotation_quaternion())
	_tilt(label, frame.y, .173 * side)
	_tilt(label, frame.x, .067)


func _location(joint: String) -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(joints[joint]).origin


func _reach(top: String, middle: String, tip: String, goal: Vector3, pole: Vector3) -> void:
	if not (joints.has(top) and joints.has(middle) and joints.has(tip)):
		return
	var start := _location(top)
	var bend := _location(middle)
	var a := start.distance_to(bend)
	var b := bend.distance_to(_location(tip))
	var axis := start.direction_to(goal)
	var d := clampf(start.distance_to(goal), absf(a - b) + .001, a + b - .001)
	var x := (a * a - b * b + d * d) / (2. * d)
	var y := sqrt(maxf(0., a * a - x * x))
	var elbow := axis * x + pole.slide(axis).normalized() * y
	_aim(top, middle, elbow)
	_aim(middle, tip, axis * d - elbow)


func _tilt(bone_name: String, world_axis: Vector3, angle: float) -> void:
	if not joints.has(bone_name):
		return
	var index: int = joints[bone_name]
	var local := (skeleton.global_basis * skeleton.get_bone_global_pose(index).basis).orthonormalized()
	skeleton.set_bone_pose_rotation(index, skeleton.get_bone_pose_rotation(index)
		* Quaternion(local.inverse() * world_axis, angle))


func _aim(bone_name: String, child_name: String, direction: Vector3) -> void:
	if not joints.has(bone_name) or not joints.has(child_name):
		return
	var index: int = joints[bone_name]
	var current := skeleton.get_bone_global_pose(index)
	var end := skeleton.get_bone_global_pose(int(joints[child_name])).origin
	var basis := (skeleton.global_basis * current.basis).orthonormalized()
	var start_dir := (basis.inverse() * (skeleton.global_basis * (end - current.origin))).normalized()
	var end_dir := (basis.inverse() * direction).normalized()
	skeleton.set_bone_pose_rotation(index, skeleton.get_bone_pose_rotation(index)
		* Quaternion(start_dir, end_dir))
