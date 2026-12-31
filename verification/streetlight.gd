extends "field_visit.gd"
## A closer walk through the nine building families and the two coastal stops.
## Only move the story actor onto clear ground and turn the field camera. No
## object, light, material or extra camera is created for this comparison.
const STOPS:={
	"pallet_town":[
		["qing",Vector3(-6.98,3.18,-8.66),7.48],
		["song",Vector3(7.4,2.36,-7.98),6.25],
		["observatory",Vector3(6.99,3.38,1.52),8.24]],
	"viridian_city":[
		["clinic",Vector3(5.8,2.71,-134.02),6.8],
		["teahouse",Vector3(5.97,2.56,-148.96),7.01],
		["academy",Vector3(14.73,3.49,-151.02),7.63],
		["arena",Vector3(14.94,3.26,-162.09),8.37]],
	"pewter_city":[["museum",Vector3(-17.21,5.57,-448.95),10.34]],
	"cerulean_city":[["apricot",Vector3(455.52,2.11,-423.15),5.23]],
	"vermilion_city":[["harbour_beacon",Vector3(458.5,6.60,-50.56),16.74]],
	"windward_cape":[["citrus_bar",Vector3(115.17,2.71,-2.42),3.33]]
}
var sites:={}

func _measure(place:String,scope:Node,unit:String)->Dictionary:
	if game.is_busy():return {}
	await document(place,scope,[unit],.0)
	if not audit.made.has(unit):return {}
	var row:Dictionary=audit.made[unit]
	audit.made.erase(unit)
	var file:=out.path_join(unit)
	row.pose["yaw"]=rig._user_yaw
	row.pose["period"]=str(current_scene.get_node("TimeOfDay").period)
	return {"sample":row,"actor":visitor.global_position,
			"yaw":float(rig._user_yaw),"pitch":float(rig._user_pitch),
			"images":[FileAccess.get_file_as_bytes(file+".webp"),FileAccess.get_file_as_bytes(file+"-hidden.webp")]}

func _score(row:Dictionary)->float:
	var bb:Array=row.bounds
	var w:float=row.width
	var h:float=row.height
	var size:float=(bb[3]-bb[1]+1.)/h
	var gap:float=minf(minf(bb[0],w-bb[2]-1.),minf(bb[1],h-bb[3]-1.))
	var center:=Vector2((bb[0]+bb[2]+1.)/(w*2.),(bb[1]+bb[3]+1.)/(h*2.))
	var weight:=maxf(.1,1.-center.distance_to(Vector2(.5,.485))*1.5)
	if gap<5.:weight*=.275
	if gap<18.:weight*=.69
	return weight*minf(1.,sqrt(float(row.pixels)/128000.))*minf(size/.635,1.)

func _save(unit:String,record:Dictionary,suffix:String)->void:
	for i in 2:
		var path:=out.path_join(unit+suffix+[".webp","-hidden.webp"][i])
		var file:=FileAccess.open(path,FileAccess.WRITE)
		file.store_buffer(record.images[i])
		file.close()

func _period(hour:int)->void:
	_time(hour)
	current_scene.get_node("TimeOfDay").apply_period("midday" if hour==12 else "night",0.)
	await create_timer(.47).timeout

func _stop(place:String,scope:Node,entry:Array)->void:
	var unit:String=entry[0]
	var focus:Vector3=entry[1]
	var span:float=entry[2]
	var port:=unit=="harbour_beacon"
	var angles:=[.22,-.27,.06,-.51,.68,-.81,.42,.0]
	var distances:=[.0,.88,2.11,1.65,.35,-1.24,3.13,4.72]
	if port:
		# The walkable pier is a narrow strip north of the lantern room.
		angles=[PI,PI-.033,PI+.024,PI,PI-.08,PI+.054,PI,PI-.028]
		distances=[.0,-2.16,2.65,-3.48,-5.67,4.12,6.28,-.91]
	if unit=="citrus_bar":
		angles=[.22,-.31,.074,-.7,.63,-1.1,.95,.0]
		distances=[.0,.18,-.6,1.24,-.54,.13,-.51,-1.07]
	var high:=.0
	var chosen:={}
	await _period(12)
	for i in angles.size():
		var angle:float=angles[i]
		var radius:float=span+distances[i]
		var mark:=focus+Vector3(sin(angle),0.,cos(angle))*radius
		var ground:float=motion.ground_y(mark,INF)
		if not is_finite(ground) or ground<-.2:continue
		var pitch:=rad_to_deg(atan2(ground+1.21-focus.y,radius+3.1))-7.5
		if not _move_to_clear_ground(mark,focus,pitch,[6.6,-7.8,-.83,8.11,-6.26,4.39,-.23,.61][i]):continue
		await create_timer(.53).timeout
		var delta:=visitor.global_position-mark
		if Vector2(delta.x,delta.z).length()>.35 or game.event_zone(visitor)!=place:continue
		var moment:=await _measure(place,scope,unit)
		if moment.is_empty():continue
		var score:=_score(moment.sample)
		if score>high:
			chosen=moment
			high=score
		if high>.799:break
	if not check(not chosen.is_empty(),"unseen street "+unit):return
	visitor.global_position=chosen.actor
	visitor.velocity=Vector3.ZERO
	motion.reset_interp(visitor)
	rig._user_pitch=chosen.pitch
	rig._user_yaw=chosen.yaw
	rig._user_zoom=-1.17
	rig.snap()
	await _period(21)
	var dark:=await _measure(place,scope,unit)
	if not check(not dark.is_empty(),"night visibility "+unit):return
	_save(unit,chosen,"")
	_save(unit,dark,"-night")
	sites[unit]={"day":chosen.sample,"night":dark.sample}
	audit.made[unit]=chosen.sample
	print("STREET ",unit," ",place," day=",chosen.sample.pixels," night=",dark.sample.pixels,
			" bounds=",chosen.sample.bounds," drift=",chosen.actor.distance_to(dark.actor)," quality=",high)

func _visit(place:String)->void:
	await setup(place)
	get_tree_hud(false)
	var scope:Node=get_first_node_in_group("coast_cape") if place=="windward_cape" else get_first_node_in_group("zone_streamer").loaded.get(place)
	if check(is_instance_valid(scope),"unloaded street "+place):
		for entry:Array in STOPS[place]:
			await _stop(place,scope,entry)
	get_tree_hud(true)

func _run()->void:
	_boot()
	Path=load("res://scripts/coast/headland.gd")
	capsule.radius=.245
	capsule.height=1.39
	for checkpoint:String in TOWNS:
		var place:String=TOWNS[checkpoint]
		if not STOPS.has(place) or not _want(place):continue
		await game.start_checkpoint(checkpoint)
		await _visit(place)
	if _want("windward_cape"):
		await motion.go_to(WORLD,"cape_gate",true,.106,true)
		await _visit("windward_cape")
	var report:=FileAccess.open(out.path_join("street.json"),FileAccess.WRITE)
	report.store_string(JSON.stringify(sites,"\t")+"\n")
	report.close()
	audit._write()
	await _end()
