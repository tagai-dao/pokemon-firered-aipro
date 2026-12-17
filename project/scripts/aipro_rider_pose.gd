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
		_aim(side + "Leg", side + "Foot", basis * (Vector3(sign_x * .12, -.82, -.49) if flying else Vector3(sign_x * .36, -.86, -.25)))
		_aim(side + "Arm", side + "ForeArm", basis * Vector3(sign_x * .26, -.80, .47))
		_aim(side + "ForeArm", side + "Hand", basis * (Vector3(-sign_x * .12, -.22, .96) if flying else Vector3(sign_x * .06, -.53, .83)))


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
