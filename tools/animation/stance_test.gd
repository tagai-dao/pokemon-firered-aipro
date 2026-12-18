extends SceneTree
const Motion = preload("res://scripts/aipro_model_motion.gd")

func _initialize():
	call_deferred("run")

func run():
	for fps in [30, 60, 120]:
		var actor := Node3D.new()
		root.add_child(actor)
		var m := Motion.new()
		actor.add_child(m)
		m._field_dex = 111 # select the shared diagonal gait
		m._profile = &"ground"
		var rig := Skeleton3D.new()
		m.add_child(rig)
		m._skeleton = rig
		rig.add_bone("base")
		for i in range(1,5):
			rig.add_bone("support%d" % i)
			rig.set_bone_parent(i,0)
			rig.set_bone_rest(i,Transform3D(Basis.IDENTITY,Vector3(0.2 if i%2 else -0.2,0,0.3 if i<3 else -0.3)))
			m._joints.append({"axis_x":Vector3.RIGHT,"axis_y":Vector3.UP,"axis_z":Vector3.BACK,"role":"step","side":1 if i in [1,4] else -1,"index":i,"segment":1,"rest":Quaternion.IDENTITY,"neutral":Quaternion.IDENTITY,"current":Quaternion.IDENTITY})
		rig.reset_bone_poses()
		var worst := 0.0
		var samples := 0
		for step in 2*fps:
			actor.position.z += 1.1/fps
			m.update_pose(&"Walk",1.0/fps,-1,1.1/fps)
			for i in m._paw_anchors:
				var pos := rig.global_transform * rig.get_bone_global_pose(i).origin
				worst = maxf(worst,pos.distance_to(m._paw_anchors[i]))
				samples += 1
		assert(samples>=fps*3 and worst<0.00001)
		actor.rotation.y=PI
		for i in fps/10:
			m.update_pose(&"Run",1.0/fps,-1,2.2/fps)
		m.clear_pose()
		assert(m._paw_anchors.is_empty() and m._paw_release.is_empty())
		for i in range(1,5):
			assert(rig.get_bone_pose_position(i).is_equal_approx(rig.get_bone_rest(i).origin))
		print("PASS ",fps,"Hz, stance samples ",samples,", worst world drift ",worst)
		actor.free()
	quit()
