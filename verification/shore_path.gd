extends "streetlight.gd"
## Repeat the two waterline checks from a dry spot that supports the
## player's collision shape. The harbour deck and cave shelf are actual
## geometry. Never move the attraction, lower the water or add platforms.

const LANDINGS:={
	"cerulean":[
		"cerulean_city", "chalk_1", Vector3(437.93,4.37,-447.81),
		[[443.82,-440.06,-15.],[448.53,-443.34,14.],[438.,-436.,14.5],
		 [445.6,-439.,-17.],[441.63,-438.52,14.],[435.34,-438.26,-14.],
		 [445.,-435.8,-11.],[436.,-445.2,10.],[444.91,-454.62,-18.],[451.,-443.,-11.]]],
	"vermilion":[
		"vermilion_city", "pilot_station", Vector3(459.87,.6375,-53.997),
		[[458.71,-56.228,-22.],[458.6,-55.984,23.],[458.03,-57.327,21.],
		 [458.63,-57.579,-21.],[458.16,-55.01,24.],[458.07,-54.66,-26.],
		 [458.74,-58.87,-22.],[458.1,-57.147,-18.],[458.14,-56.47,20.]]]
}

func _run()->void:
	_boot()
	capsule.radius=.245
	capsule.height=1.39
	for point:String in LANDINGS:
		var stop:Array=LANDINGS[point]
		var zone:String=stop[0]
		if not _want(zone):continue
		var unit:String=stop[1]
		var focus:Vector3=stop[2]
		await game.start_checkpoint(point)
		await setup(zone)
		get_tree_hud(false)
		var world:Node=get_first_node_in_group("zone_streamer").loaded.get(zone)
		if not check(is_instance_valid(world),"region "+zone):continue
		var best_shot:={}
		var best_grade:=-1.
		var deck:=unit=="pilot_station"
		var zoom:=-.58 if deck else .0
		await _period(12)
		for option:Array in stop[3]:
			var mark:=Vector3(option[0],0.,option[1])
			var base:float=motion.ground_y(mark,INF)
			if not is_finite(base) or absf(base)>.23:continue
			var dist:=Vector2(mark.x-focus.x,mark.z-focus.z).length()
			var pitch:=rad_to_deg(atan2(base+1.23-focus.y,dist+3.94+zoom))-7.17
			if not _move_to_clear_ground(mark,focus,pitch,option[2]):continue
			rig._user_zoom=zoom
			rig.snap()
			await create_timer(.76).timeout
			if not (visitor as CharacterBody3D).is_on_floor():continue
			var delta:Vector3=visitor.global_position-(mark+Vector3.UP*base)
			if delta.length()>.14 or game.event_zone(visitor)!=zone:continue
			var take:=await _measure(zone,world,unit)
			if take.is_empty():continue
			var part:Dictionary=take.sample
			part.pose["ground"]=base
			part.pose["supported"]=true
			var bounds:Array=part.bounds
			var score:float=part.pixels
			if mini(mini(bounds[0],bounds[1]),mini(1279-bounds[2],719-bounds[3]))<12:score*=.23
			print("BANK ",unit," actor=",visitor.global_position," base=",base," region=",zone," bounds=",bounds," area=",part.pixels)
			if score>best_grade:
				best_grade=score
				best_shot=take
			if score>(18540 if deck else 40260):break
		if check(not best_shot.is_empty(),"no dry ground "+unit):
			_save(unit,best_shot,"")
			audit.made[unit]=best_shot.sample
			print("LANDING ",unit," supported=true actor=",best_shot.actor," pixels=",best_shot.sample.pixels)
		get_tree_hud(true)
	audit._write()
	await _end()
