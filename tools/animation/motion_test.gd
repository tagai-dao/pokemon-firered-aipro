extends SceneTree
const Motion = preload("res://scripts/aipro_model_motion.gd")

func _initialize():
	var m = Motion.new()
	var worst := 0.0
	for fps in [30,60,120]:
		m._transfer_load(0, 1)
		for i in fps:
			var pitch: float = m._transfer_load(1, 1.0/fps)
			var x: float = 12.0 * (i+1) / fps
			worst = maxf(worst, absf(pitch - 0.12*x*exp(-x)))
		assert(m._transfer_load(0, 1.0/fps) < 0)
	assert(worst < 0.000001)
	print("PASS acceleration and braking, max analytic error ", worst)
	for side in [1,-1]:
		var paw := Vector3(side, 0, 1)
		m._support_offset(side, paw, -0.25, 0)
		for i in 31:
			var world := paw + Vector3(0.003*side, 0, -0.003)*i
			var offset: Vector3 = m._support_offset(side, world, -0.25 + i/60.0, 0)
			assert((world+offset).is_equal_approx(paw))
		var lift: Vector3 = m._support_offset(side, paw, 0.250001, 0)
		assert(lift.length() > 0.12)
		assert(m._support_offset(side, paw, 0.45, 0).is_zero_approx())
	assert(m._paw_release.is_empty() and m._paw_anchors.is_empty())
	print("PASS two support locks, lift continuity and release")
	m._support_offset(1, Vector3.ZERO, 0, 0)
	assert(m._support_offset(1, Vector3.RIGHT, 0.1, 0).is_zero_approx())
	assert(m._support_offset(1, Vector3.RIGHT*1.05, 0.2, 0).is_equal_approx(Vector3.LEFT*0.05))
	assert(m._support_offset(1, Vector3.RIGHT, 0.5, 0).is_zero_approx())
	for t in [0.0,0.24,0.56,1.0]:
		var v: float = m._attack_curve(t)
		assert(absf(m._attack_curve(maxf(0,t-0.0001))-v) < 0.000002)
		assert(absf(m._attack_curve(minf(1,t+0.0001))-v) < 0.000002)
	assert(m._attack_curve(0.12)<0 and is_equal_approx(m._attack_curve(0.56),1))
	print("PASS attack timing and stationary endpoints")
	m.free()
	quit()
