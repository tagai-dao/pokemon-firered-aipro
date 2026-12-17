extends SceneTree
func _initialize():
	call_deferred("run")
func run():
	var failed := false
	var reference := []
	for fps in [30,60,120]:
		var rig = load("res://scripts/camera_rig.gd").new()
		rig.shake(0.108,0.16)
		rig._recoil = Vector3(0.24,-0.02,0)
		for i in fps:
			if i == fps / 30:
				rig.shake(0.04,0.11)
			var v: Vector3 = rig._impact_offset(1.0/fps)
			if fps == 30:
				reference.append(v)
			elif i % (fps / 30) == 0 and v.distance_to(reference[i / (fps / 30)]) > 0.0001:
				failed = true
			if (i >= fps / 5 and rig._shake > 0.0) or (i > fps / 2 and not v.is_zero_approx()):
				failed = true
		rig.free()
		print("IMPACT ",fps," failed=",failed)
	quit(1 if failed else 0)
