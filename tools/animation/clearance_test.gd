extends SceneTree
const Guard = preload("res://scripts/bone_clearance.gd")
func _initialize():
	call_deferred("run")
func run():
	var rig := Skeleton3D.new()
	root.add_child(rig)
	for i in 3:
		rig.add_bone(str(i))
		rig.set_bone_parent(i,i-1)
	rig.set_bone_rest(2,Transform3D(Basis.IDENTITY,Vector3.RIGHT))
	rig.reset_bone_poses()
	rig.set_bone_pose_rotation(0,Quaternion(Vector3.UP,0.4))
	var end := rig.get_bone_global_pose(2).origin
	var walls := [[end*.8-Vector3.UP,end*.8+Vector3.UP,.1]]
	assert(Guard.repair(rig,1,2,.1,walls,.6,true)=="locked")
	assert(Guard.repair(rig,1,2,.1,walls,.01)=="unresolved")
	assert(Guard.repair(rig,1,2,.1,[[Vector3.ZERO,Vector3.ZERO,.1]],.6)=="unresolved")
	assert(rig.get_bone_pose_rotation(1).is_equal_approx(Quaternion.IDENTITY))
	assert(Guard.repair(rig,1,2,.1,walls,.6)=="repaired")
	assert(Guard.repair(rig,1,2,.1,walls,.6)=="clear")
	assert(is_equal_approx(rig.get_bone_global_pose(2).origin.length(),1.0))
	assert(Guard.repair(rig,0,2,.1,walls,.6)=="invalid")
	assert(Guard.repair(rig,1,2,.1,[[end,end,"bad"]],.6)=="invalid")
	assert(Guard.repair(rig,1,2,.1,[[end,end,NAN]],.6)=="invalid")
	assert(Guard.repair(rig,1,2,.1,[],.6)=="clear")
	print("PASS clearance, lock, rollback, length and hierarchy")
	rig.free()
	quit()
