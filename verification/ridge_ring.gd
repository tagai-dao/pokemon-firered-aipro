extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var vista = load("res://scripts/world/vista_horizon.gd").new()
	root.add_child(vista)
	for label in ["FoothillsRing", "MountainRing"]:
		var ridge = vista.get_node(label)
		var points: PackedVector3Array = ridge.mesh.get_faces()
		if points.size() < 12 or points.size() % 12 != 0 or points[0] != points[-7] or points[1] != points[-1]:
			printerr("Open ridge ", label)
			quit(1)
			return
		for i in range(0, points.size(), 3):
			var n := (points[i+1]-points[i]).cross(points[i+2]-points[i])
			if not n.is_finite() or n.length_squared() < 0.001:
				quit(1)
				return
	print("RIDGE PASS")
	quit()
