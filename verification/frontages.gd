extends "streetlight.gd"
## A second set of views for the street album. Shift the building away from
## the centre of the screen so the trainer need not cover the doorway. Only
## ordinary field rotation, zoom and collision-tested ground are used.

const SETS:={
	# Angles around the subject, distance, horizontal offset as a screen fraction.
	# Walk around the fountain or the eaves in front of these doors. Where
	# the street is narrow, the camera arm should extend along the street.
	"qing":[
		[-.34,8.24,-.206],[-.29,9.336,-.21],[-.442,8.31,.19],
		[.06,9.59,.186],[.33,7.86,.19],[-.23,8.31,-.177],[.136,8.152,.216]],
	"teahouse":[
		[-.407,6.51,-.202],[-.56,6.023,-.195],[-.736,6.294,-.198],
		[-.81,5.77,.238],[.2,6.853,.224],[-.152,7.18,-.234],[-.62,8.77,.24]],
	"academy":[
		[.42,10.75,-.19],[.314,10.27,.184],[.13,10.89,-.22],
		[-.306,10.88,.19],[.078,11.96,.208],[-.2,9.7,-.17],
		[.462,11.4,-.18],[.005,9.91,-.179],[.128,8.81,.161]],
	"citrus_bar":[
		[-.75,3.13,-.22],[-.62,2.77,-.245],[-2.26,2.69,.23],
		[-.96,3.21,-.205],[-.91,2.62,-.235],[-2.05,3.32,.217],
		[-.44,2.78,-.245],[-1.9,3.01,.2],[-1.01,2.45,-.226]],
	"harbour_beacon":[
		[PI,14.02,.235],[PI,14.81,-.226],[PI-.05,13.78,.274],
		[PI+.04,14.09,-.245],[PI,16.76,.235],[PI-.03,12.84,.215]],
	"museum":[
		[.37,11.98,.124],[-.37,12.417,-.146],[.32,12.036,.177],
		[.095,12.37,.146],[.19,12.02,-.137],[.246,11.39,.163],
		[.446,11.112,.166],[.325,13.66,.174],[.489,12.210,.18],
		[.11,11.31,.15],[.008,11.67,-.136],[.12,8.55,.185],
		[-.061,9.51,-.195],[.266,10.21,.188],[.002,8.63,-.161],
		[.386,9.906,-.167],[-.517,10.66,.193],[.516,11.42,-.186]]
}

func _compose(row:Dictionary,small:bool)->float:
	var box:Array=row.bounds
	var width:float=row.width
	var height:float=row.height
	var gap:float=minf(minf(box[0],width-1.-box[2]),minf(box[1],height-1.-box[3]))
	var center:=Vector2((box[0]+box[2]+1.)/(2.*width),(box[1]+box[3]+1.)/(2.*height))
	var projected:float=(box[2]-box[0]+1.)/width
	var tall:float=(box[3]-box[1]+1.)/height
	var goal:=Vector2(minf(.25,.46-projected*.5),.457)
	var error:=Vector2(absf(center.x-.5),center.y)-goal
	var value:=maxf(.2,1.-error.length()*2.34)
	if gap<4.:value*=.135
	elif gap<20.:value*=.6
	value*=lerpf(.28,1.,smoothstep(.055,.165,absf(center.x-.5)))
	var amount:float=row.pixels
	value*=minf(1.,sqrt(amount/(52000. if small else 115000.)))
	return value*minf(1.,tall/.608)

func _stop(place:String,scope:Node,entry:Array)->void:
	var unit:String=entry[0]
	var focus:Vector3=entry[1]
	var span:float=entry[2]
	var port:=unit=="harbour_beacon"
	var cart:=unit=="citrus_bar"
	var close:=port or cart
	var trials:Array=SETS.get(unit,[
		[.38,span+.49,-.206],[-.37,span+.26,.202],[.14,span+.59,-.18],
		[-.21,span+1.74,.211],[.63,span+1.14,-.225],[-.62,span+1.76,.24],
		[-.123,span+2.42,-.185],[.16,span+1.38,.183],[.74,span+2.4,-.222],
		[.013,span+3.05,.206],[-.25,span+.19,-.165]])
	var high:=.0
	var chosen:={}
	var zoom:=-.58 if cart else .0
	rig._user_zoom=zoom
	await _period(12)
	for trial:Array in trials:
		var angle:float=trial[0]
		var radius:float=trial[1]
		var mark:=focus+Vector3(sin(angle),0.,cos(angle))*radius
		var ground:float=motion.ground_y(mark,INF)
		if not is_finite(ground) or ground<-.2:continue
		# Project the subject to the left or the right third, compensating
		# for the camera arm as well as the distance to the building.
		var arm:=3.97+zoom
		var desired:=atan(float(trial[2])*(1.765 if port else 1.62))
		var turn:=desired+asin(clampf(arm*sin(desired)/radius,-.79,.79))
		var reach:=sqrt(arm*arm+radius*radius+2.*arm*radius*cos(turn))
		var pitch:=rad_to_deg(atan2(ground+1.26-focus.y,reach))-7.36
		if port:pitch=-21.96
		if cart:pitch=-7.86
		if unit=="museum":pitch-=2.08
		if unit=="academy":pitch-=3.25
		if not _move_to_clear_ground(mark,focus,pitch,rad_to_deg(turn)):continue
		rig._user_zoom=zoom
		rig.snap()
		await create_timer(.798).timeout
		var delta:=visitor.global_position-mark
		if Vector2(delta.x,delta.z).length()>.35 or game.event_zone(visitor)!=place:continue
		var moment:=await _measure(place,scope,unit)
		if moment.is_empty():continue
		var grade:=_compose(moment.sample,close)
		if grade>high:
			chosen=moment
			high=grade
		if high>.859:break
	if not check(not chosen.is_empty(),"unseen facade "+unit):return
	visitor.global_position=chosen.actor
	visitor.velocity=Vector3.ZERO
	motion.reset_interp(visitor)
	rig._user_pitch=chosen.pitch
	rig._user_yaw=chosen.yaw
	rig._user_zoom=zoom
	rig.snap()
	await _period(21)
	await create_timer(.38).timeout
	var dark:=await _measure(place,scope,unit)
	if not check(not dark.is_empty(),"night visibility "+unit):return
	_save(unit,chosen,"")
	_save(unit,dark,"-night")
	sites[unit]={"day":chosen.sample,"night":dark.sample}
	audit.made[unit]=chosen.sample
	print("STREET ",unit," ",place," day=",chosen.sample.pixels," night=",dark.sample.pixels,
			" bounds=",chosen.sample.bounds," drift=",chosen.actor.distance_to(dark.actor)," quality=",high)
