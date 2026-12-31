extends RefCounted
## Keep the exploration camera on the actor's side of solid cliffs and
## doorways. Never modify input pitch, yaw, companion transforms or physics.
const Props:=preload("res://scripts/world/props.gd")
var _query:=PhysicsRayQueryParameters3D.new()
var _owner:=RID()
var _lift:=0.
var _reach:=INF
var _last:=Vector3.INF
var _wait:=0.
var _hold:=0.


func _init()->void:
	_query.collision_mask=5
	_query.collide_with_areas=false
	_query.collide_with_bodies=true
	_query.hit_from_inside=false


func reset()->void:
	_lift=0.
	_reach=INF
	_last=Vector3.INF
	_hold=0.
	_wait=0.


func _cast(space:PhysicsDirectSpaceState3D,start:Vector3,way:Vector3,wish:float)->float:
	_query.from=start
	_query.to=start+way*(wish+.31)
	var hit:=space.intersect_ray(_query)
	# Recast past the invisible part of a navigation rail. Keep testing
	# whatever lies behind it. Never let the ray skip a visible reef when
	# tilting toward the water, including its far edge on a descending ray.
	if not hit.is_empty() and hit.collider.has_meta("reef_top"):
		var skip:Array[RID]=[_owner]
		for i in 20:
			if hit.is_empty() or not hit.collider.has_meta("reef_top"):break
			var low:=minf(hit.position.y,_query.to.y)
			if low<float(hit.collider.get_meta("reef_top"))+.25:break
			skip.append(hit.rid)
			_query.exclude=skip
			hit=space.intersect_ray(_query)
		_query.exclude=[_owner]
	if hit.is_empty() or not (hit.collider is StaticBody3D):return wish
	# Buildings have an independent cut-away. Let that system reveal the
	# player even when a second wall collider guards the same threshold.
	if hit.collider.has_meta("coast_cutaway"):return wish
	for n in Props.faders_near(start,wish+1.5):
		if not n.has_meta("wall_bounds"):continue
		var walls:AABB=n.get_meta("wall_bounds")
		if walls.grow(.646).has_point(hit.position) and walls.grow(.22).intersects_segment(start,_query.to)!=null:
			return wish
	return clampf(start.distance_to(hit.position)-.32,.075,wish)


func aim(rig:Node3D,player:CollisionObject3D,pitch:float,wish:float,y:float,dt:float)->Vector2:
	var origin:=rig.global_position+Vector3.UP*y
	if player.get_rid()!=_owner or _last.distance_squared_to(origin)>29.:
		reset()
		_owner=player.get_rid()
		_query.exclude=[_owner]
	_last=origin
	var space:=rig.get_world_3d().direct_space_state
	var back:=rig.global_basis.z
	var dir:=back*cos(pitch)+Vector3.UP*sin(pitch)
	var reach:=_cast(space,origin,dir,wish)
	var room:=minf(wish,2.383)
	var slope:=0.
	_wait-=dt
	if reach<room-.125:
		# Prefer going over a low edge to clipping through it. Select
		# the shallowest tested pitch that still fits both characters.
		for step in [.18,.398,.68,.998,1.239,1.41]:
			var angle:=maxf(pitch,minf(1.448,pitch+float(step)))
			var probe:=_cast(space,origin,back*cos(angle)+Vector3.UP*sin(angle),room)
			if probe>=room-.03 or probe>reach+.38:
				slope=angle-pitch
				if probe>=room-.03:break
			if angle>=1.448:break
		_wait=.094
		_hold=slope
	elif _wait>0.:
		slope=_hold
	_lift=lerpf(_lift,slope,1.-exp(-dt*(18.5 if slope>_lift else 4.8)))
	if reach<1.948 and slope>_lift:_lift=slope
	if _lift<.001:_lift=0.
	var final_p:=minf(pitch+_lift,1.448)
	if _lift>0.:
		reach=_cast(space,origin,back*cos(final_p)+Vector3.UP*sin(final_p),wish)
	# A close wall is a hard stop. Dampen only the release so walking
	# past individual rocks does not make the lens oscillate.
	if reach<_reach:_reach=reach
	else:_reach=lerpf(_reach,reach,1.-exp(-dt*6.68))
	if absf(_reach-reach)<.003:_reach=reach
	return Vector2(final_p,maxf(.4,_reach))
