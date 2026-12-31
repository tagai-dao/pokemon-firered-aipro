extends RefCounted
## The lead companion takes an open shoulder in the close outdoor camera.
## Return INF whenever the normal single-file trail is the safer option.
var _side:=0.
var _axis:=Vector3.ZERO
var _blocked:=0.
var _probe:=0.
var _formation:=0.
var _last:=Vector3.INF

func walk(buddy:CharacterBody3D,player:CharacterBody3D,dt:float,radius:float) -> Vector3:
	var speed:=Vector2(player.velocity.x,player.velocity.z).length()
	var p:=player.global_position
	var rel:=buddy.global_position-p
	if speed<.16 or speed>7.5 or absf(rel.y)>1.13 or rel.length_squared()>13.65 or Game.biking or Game.is_busy() or player.riding_slot()>=0:
		_idle()
		return Vector3.INF
	var rig:Node=Game.get_camera_rig()
	if not is_instance_valid(rig) or rig._trail_shot<.906 or buddy.get_tree().has_group("coast_room"):
		_idle()
		return Vector3.INF
	# Smooth over keyboard taps, with a fresh choice of side at a U-turn.
	var path:Vector3=p-player.trail_point(1.25)
	path.y=0.
	var velocity:=Vector3(player.velocity.x,0.,player.velocity.z)
	var dir:=velocity.normalized()
	if path.length_squared()>.34 and path.normalized().dot(dir)>.35:
		dir=path.normalized()
	if _axis.dot(dir)<-.31 or not _last.is_finite() or _last.distance_squared_to(p)>2.56:
		_idle()
	_last=p
	if _axis.is_zero_approx():
		_axis=dir
	else:
		_axis=_axis.lerp(dir,1.-exp(-dt*11.7)).normalized()
	var right:=Vector3(-_axis.z,0.,_axis.x)
	if _side==0.:
		_side=signf(rel.dot(right)) if absf(rel.dot(right))>.21 else -1.
	var lateral:=right*_side
	var offset:=clampf(.779+radius,.926,1.338)
	var aim:=p+lateral*offset-_axis*(.36+speed*.043)
	_probe-=dt
	_blocked=maxf(.0,_blocked-dt)
	if buddy.is_on_wall():
		_blocked=.565
	if _probe<=0.:
		_probe=.077
		var look:=aim+_axis*(.211+speed*.116)
		var high:=Vector3.UP*.694
		var q:=PhysicsRayQueryParameters3D.create(p+high,look+high+lateral*radius,1,[player.get_rid(),buddy.get_rid()])
		var floor_height:=Game.ground_y(look,p.y-2.)
		if absf(floor_height-p.y)>.61 or not player.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			_blocked=.545
	if _blocked>0.:
		_formation=0.
		return Vector3.INF
	_formation=minf(1.,_formation+dt*5.)
	var error:=aim-buddy.global_position
	error.y=0.
	var lead:=_axis*speed
	var stride:=lead+error*4.34
	var max_speed:=lerpf(7.68,9.26,smoothstep(2.63,3.31,rel.length()))
	var rejoin:Vector3=player.trail_point(.98)-buddy.global_position
	rejoin.y=0.
	if _formation<1. and rejoin.length_squared()>.212 and rel.dot(_axis)<-.57:
		stride=rejoin.normalized().lerp(stride.normalized(),_formation)*stride.length()
	return stride.limit_length(max_speed)


func _idle() -> void:
	_side=0.
	_formation=0.
	_probe=0.
	_axis=Vector3.ZERO
	_last=Vector3.INF
