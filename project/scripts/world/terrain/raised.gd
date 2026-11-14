extends RefCounted








static func build(rects: Array, h: float, bevel: float, y0: float = 0.0) -> Dictionary:
	var xs: Array = []
	var zs: Array = []
	for r in rects:
		for v in [r[0], r[0] + r[2]]:
			if not xs.has(v):
				xs.append(v)
		for v in [r[1], r[1] + r[3]]:
			if not zs.has(v):
				zs.append(v)
	xs.sort()
	zs.sort()
	var nx: = xs.size() - 1
	var nz: = zs.size() - 1
	var cov: = []
	for i in nx:
		var col: = []
		for j in nz:
			var cx: float = (xs[i] + xs[i + 1]) / 2.0
			var cz: float = (zs[j] + zs[j + 1]) / 2.0
			var inside: = false
			for r in rects:
				if cx > r[0] and cx < r[0] + r[2] and cz > r[1] and cz < r[1] + r[3]:
					inside = true
					break
			col.append(inside)
		cov.append(col)
	var is_cov: = func(i: int, j: int) -> bool:
		return i >= 0 and j >= 0 and i < nx and j < nz and cov[i][j]
	var top: = SurfaceTool.new()
	top.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side: = SurfaceTool.new()
	side.begin(Mesh.PRIMITIVE_TRIANGLES)
	var yt: = y0 + h
	for i in nx:
		for j in nz:
			if not cov[i][j]:
				continue
			var x0: float = xs[i]
			var x1: float = xs[i + 1]
			var z0: float = zs[j]
			var z1: float = zs[j + 1]
			_tri(top, Vector3(x0, yt, z0), Vector3(x1, yt, z0), Vector3(x1, yt, z1), Vector3.UP)
			_tri(top, Vector3(x0, yt, z0), Vector3(x1, yt, z1), Vector3(x0, yt, z1), Vector3.UP)

			var edges: = [
				[Vector2(-1, 0), is_cov.call(i - 1, j), Vector3(x0, yt, z0), Vector3(x0, yt, z1)], 
				[Vector2(1, 0), is_cov.call(i + 1, j), Vector3(x1, yt, z0), Vector3(x1, yt, z1)], 
				[Vector2(0, -1), is_cov.call(i, j - 1), Vector3(x0, yt, z0), Vector3(x1, yt, z0)], 
				[Vector2(0, 1), is_cov.call(i, j + 1), Vector3(x0, yt, z1), Vector3(x1, yt, z1)]]
			for e in edges:
				if e[1]:
					continue
				var n: Vector2 = e[0]
				var o: = Vector3(n.x * bevel, 0.0, n.y * bevel)
				var a: Vector3 = e[2]
				var b: Vector3 = e[3]
				var a2: = Vector3(a.x, y0, a.z) + o
				var b2: = Vector3(b.x, y0, b.z) + o
				var out: = Vector3(n.x * h, bevel, n.y * h)
				_tri(side, a, b, b2, out)
				_tri(side, a, b2, a2, out)

			for cx_s in [-1, 1]:
				for cz_s in [-1, 1]:
					if is_cov.call(i + cx_s, j) or is_cov.call(i, j + cz_s):
						continue
					var cp: = Vector3(x1 if cx_s > 0 else x0, yt, z1 if cz_s > 0 else z0)
					var p1: = Vector3(cp.x + cx_s * bevel, y0, cp.z)
					var p2: = Vector3(cp.x, y0, cp.z + cz_s * bevel)
					_tri(side, cp, p1, p2, Vector3(cx_s * h, bevel, cz_s * h))
	var top_mesh: = top.commit()
	var mesh: = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, top_mesh.surface_get_arrays(0))
	var side_mesh: = side.commit()
	if side_mesh.get_surface_count() > 0:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, side_mesh.surface_get_arrays(0))
	return {"mesh": mesh, "shape": mesh.create_trimesh_shape()}



static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, out: Vector3) -> void :
	var n: = (b - a).cross(c - a)
	if n.dot(out) > 0.0:
		var t: = b
		b = c
		c = t
		n = - n
	n = - n.normalized()
	for p in [a, b, c]:
		st.set_normal(n)
		st.add_vertex(p)
