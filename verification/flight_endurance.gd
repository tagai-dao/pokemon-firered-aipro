extends SceneTree
## Long flights and hundreds of consecutive camera drags must preserve
## bone lengths, wing span, scale and a repeatable pose at the same beat.

func _initialize()->void:call_deferred("_check")

func _check()->void:
	var rig:Node3D=load("res://scripts/coast/sky_rider.gd").new()
	root.add_child(rig)
	rig.position=Vector3(55.701,3.,193.623)
	# The mount also works outside a loaded world.
	if not rig.fit(false):
		print("RIG_CHECK no skeleton")
		quit(1)
		return
	var sk:Skeleton3D=rig.sk
	var track:Dictionary={}
	for i in rig.base:
		track[i]=[sk.get_bone_pose_scale(i),sk.get_bone_pose_position(i),sk.get_bone_global_pose(i)]
	var drift:=.0
	var gap:=.0
	var span:=.0
	var tries:=0
	for j in 12:
		for n in 590:
			var t:float=tries/60.
			tries+=1
			rig.fly(t,t*6.562,smoothstep(-.7,.8,sin(t)),sin(t*1.87)*.229)
			if n>480:
				rig.frame(rig.to_global(Vector3(4.*sin(t),2.,4.*cos(t))),true)
			var size:float=rig.point(rig._wings[0][4]).distance_to(rig.point(rig._wings[1][4]))
			span=maxf(span,size)
			if not is_finite(span) or span>5.8:break
		rig.resume()
		rig.fly(.0,.0,.0,.0)
		for i in track:
			drift=maxf(drift,sk.get_bone_pose_scale(i).distance_to(track[i][0]))
			drift=maxf(drift,sk.get_bone_pose_position(i).distance_to(track[i][1]))
			gap=maxf(gap,sk.get_bone_global_pose(i).origin.distance_to(track[i][2].origin))
		print("RIG_CHECK ",tries," span=",span," drift=",drift," rest=",gap)
		if drift>.16 or span>5.8:break
	var ok:=tries==7080 and span>2.74 and span<3.65 and gap<.0002 and drift<.0001
	rig.free()
	print("COAST_ENDURANCE_DONE poses=",tries," passed=",ok)
	quit(int(not ok))
