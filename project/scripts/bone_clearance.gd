extends RefCounted
## Opt-in skeleton-space constraint. Each obstacle is [start, end, radius].
## Accept only rotation-only repairs inside a bounded cone, preserving bone length.
static func clearance(a:Vector3, b:Vector3, radius:float, obstacles:Array) -> float:
	var gap := INF
	for wall in obstacles:
		var c:Vector3 = wall[0]
		var d:Vector3 = wall[1]
		var distance:float
		if c.is_equal_approx(d):
			distance = Geometry3D.get_closest_point_to_segment(c,a,b).distance_to(c)
		else:
			var pair := Geometry3D.get_closest_points_between_segments(a,b,c,d)
			distance = pair[0].distance_to(pair[1])
		gap = minf(gap, distance-radius-float(wall[2]))
	return gap

static func repair(rig:Skeleton3D, joint:int, tip:int, radius:float, obstacles:Array,
		max_angle:float, locked:bool=false) -> String:
	if locked:
		return "locked"
	if not is_instance_valid(rig) or joint<0 or tip<0 or maxi(joint,tip)>=rig.get_bone_count() or rig.get_bone_parent(tip)!=joint:
		return "invalid"
	if not is_finite(radius+max_angle) or radius<=0 or max_angle<=0 or max_angle>PI/2:
		return "invalid"
	for wall in obstacles:
		if not wall is Array or wall.size()!=3 or not wall[0] is Vector3 or not wall[1] is Vector3:
			return "invalid"
		if typeof(wall[2]) not in [TYPE_INT, TYPE_FLOAT]:
			return "invalid"
		if not wall[0].is_finite() or not wall[1].is_finite() or not is_finite(wall[2]) or wall[2]<0:
			return "invalid"
	var a := rig.get_bone_global_pose(joint).origin
	var b := rig.get_bone_global_pose(tip).origin
	if not a.is_finite() or not b.is_finite() or a.distance_squared_to(b)<1e-10:
		return "invalid"
	if clearance(a,b,radius,obstacles)>=0:
		return "clear"
	var axis := (b-a).normalized()
	var u := axis.cross(Vector3.UP if absf(axis.y)<0.9 else Vector3.RIGHT).normalized()
	var parent := rig.get_bone_parent(joint)
	var basis := rig.get_bone_global_pose(parent).basis if parent>=0 else Basis.IDENTITY
	if basis.determinant()<=0 or not basis.is_conformal():
		return "unsupported"
	var initial := rig.get_bone_pose_rotation(joint)
	for step in range(1,17):
		for k in 16:
			var turn := u.rotated(axis,k*TAU/16)
			var angle := max_angle*step/16
			var endpoint := a+(b-a).rotated(turn,angle)
			if clearance(a,endpoint,radius,obstacles)<0.00001:
				continue
			var rot := Quaternion((basis.inverse()*turn).normalized(),angle)
			rig.set_bone_pose_rotation(joint,(rot*initial).normalized())
			var actual := rig.get_bone_global_pose(tip).origin
			if actual.is_equal_approx(endpoint) and clearance(a,actual,radius,obstacles)>=0:
				return "repaired"
			rig.set_bone_pose_rotation(joint,initial)
	return "unresolved"
