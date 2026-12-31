extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var vista = load("res://scripts/world/vista_horizon.gd").new()
	root.add_child(vista)
	for label in ["Juniper", "FoothillsRing", "MountainRing"]:
		var ridge = vista.get_node(label)
		var points: PackedVector3Array = ridge.mesh.get_faces()
		# Each angular strip is now ten stacked quads. Check the shared
		# edge at every height and every angle, including the wrap to zero.
		const STRIP := 10 * 6
		if points.size() < 3 * STRIP or points.size() % STRIP != 0:
			quit(1)
			return
		for i in range(0, points.size(), 6):
			var next := (i + STRIP) % points.size()
			if points[i+5] != points[next] or points[i+4] != points[next+1]:
				printerr("Open ridge ", label, " at ", i)
				quit(1)
				return
		for i in range(0, points.size(), 3):
			var n := (points[i+1]-points[i]).cross(points[i+2]-points[i])
			if not n.is_finite() or n.length_squared() < 0.001:
				quit(1)
				return
	print("RIDGE PASS")
	quit()
