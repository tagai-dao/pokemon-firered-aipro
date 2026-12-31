extends "live_activities.gd"
## Close views of the instrument table and saddle hardware. Only the test
## camera moves. Leave the rider, companion, wake, lights and rig in place.
const SUBJECTS:={"town_map":"atlas_junk","Lapras":"saddle_sea","Arcanine":"saddle_land","Dragonite":"saddle_sky"}
const LENSES:={
	"town_map":[Vector3(.15,.47,1.),.612,.0],
	"Lapras":[Vector3(-1.,.46,-.34),2.71,.385],
	"Arcanine":[Vector3(1.,.29,.33),2.62,.372],
	"Dragonite":[Vector3(-1.,.55,.42),2.46,.332]
}

func prove(place:String,scope:Node,_keys:=PackedStringArray())->void:
	if not SUBJECTS.has(place):return
	var key_id:String=SUBJECTS[place]
	var lens:Array=LENSES[place]
	var direction:Vector3=lens[0]
	if place!="town_map":
		if not check(is_instance_valid(visitor.mount.gear),"active tack "+place):return
		direction=visitor.mount.gear.global_basis.orthonormalized()*direction
		_silent()
	audit.inspection[key_id]={"direction":direction.normalized(),"distance":lens[1],"offset":Vector3.UP*lens[2]}
	audit.scan(place,scope,false,PackedStringArray([key_id]))
	if check(audit.made.has(key_id),place+" detail"):
		var render:Dictionary=audit.made[key_id]
		print("HARDWARE ",key_id," place=",place," changed=",render.pixels," bounds=",render.bounds)
