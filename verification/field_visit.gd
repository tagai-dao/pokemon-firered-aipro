extends "natural_routes.gd"
## A second walk for models that were only a few pixels across in the
## establishing shots. Stand a real player on unobstructed ground, use
## the limits of the field camera and keep each original image pair intact.
## Positions are world-space landmarks in the existing playable maps.
const MARKS:={
	"pallet_town":[
		[Vector3(7.2,1.73,4.14),3.52,["observatory_porch","lab_board"]],
		[Vector3(7.03,5.35,1.44),8.74,["meridian"]],
		[Vector3(7.85,1.13,-5.635),3.41,["song_porch"]]],
	"viridian_city":[[Vector3(10.3,1.41,-141.42),5.18,["guild"]]],
	"cerulean_city":[[Vector3(462.91,2.444,-433.818),5.62,["lintel_red"]]],
	"celadon_city":[[Vector3(325.,4.602,-286.522),10.82,["row_rose"]]],
	"cinnabar_island":[[Vector3(55.5,3.,231.39),8.78,["basalt_2","basalt_0"]]]
}
var best:={}
var capsule:=CapsuleShape3D.new()

func _room(at:Vector3)->bool:
	var q:=PhysicsShapeQueryParameters3D.new()
	q.shape=capsule
	q.transform=Transform3D(Basis.IDENTITY,at+Vector3.UP*.82)
	q.collision_mask=visitor.collision_mask
	q.exclude=[visitor.get_rid()]
	return visitor.get_world_3d().direct_space_state.intersect_shape(q,1).is_empty()

func _move_to_clear_ground(spot:Vector3,target:Vector3,tilt:float,pan:float)->bool:
	spot.y=motion.ground_y(spot,INF)
	if not is_finite(spot.y) or spot.y<-.75 or spot.y>8.:return false
	spot.y+=.023
	if not _room(spot):return false
	look(spot,target,-1.17,tilt)
	rig._user_yaw=wrapf(rig._user_yaw+pan,-180.,180.)
	rig.snap()
	return true

func _store(place:String,zone:Node,keys:Array,lag:float)->void:
	if game.is_busy() or not is_instance_valid(zone):return
	await document(place,zone,keys,lag)
	for key:String in keys:
		if not audit.made.has(key):continue
		var row:Dictionary=audit.made[key]
		var b:Array=row.bounds
		var w:float=row.width
		var h:float=row.height
		var x:float=(b[0]+b[2]+1.)/(2.*w)
		var y:float=(b[1]+b[3]+1.)/(2.*h)
		var border:=minf(minf(b[0],w-1-b[2]),minf(b[1],h-1-b[3]))
		var center:=Vector2(x,y).distance_to(Vector2(.5,.5))
		var weight:float=sqrt(float(row.pixels))*maxf(.11,1.-1.39*center)
		if border<4:weight*=.19
		if weight>best.get(key,{}).get("weight",0.):
			var path:=out.path_join(key)
			row.pose["yaw"]=rig._user_yaw
			best[key]={"record":row,"weight":weight,"both":[FileAccess.get_file_as_bytes(path+".webp"),FileAccess.get_file_as_bytes(path+"-hidden.webp")]}
		audit.made.erase(key)

func _street(place:String)->void:
	var manager:=get_first_node_in_group("zone_streamer")
	var zone:Node=manager.loaded.get(place)
	if not check(is_instance_valid(zone),"visit "+place):return
	get_tree_hud(false)
	for landmark:Array in MARKS[place]:
		var target:Vector3=landmark[0]
		var span:float=landmark[1]
		var route:Array=landmark[2]
		var turn:=1.38 if place=="cinnabar_island" else .0
		for i in 5:
			var angle:float=turn+[.19,-.53,.74,-.16,1.21][i]
			var mark:Vector3=target+Vector3(sin(angle),0.,cos(angle))*(span+[.0,1.03,1.72,2.44,1.01][i])
			var pitch:=rad_to_deg(atan2(1.23-target.y,span+2.94))-7.25
			if not _move_to_clear_ground(mark,target,pitch,9.4 if i%2==0 else -11.3):continue
			await _store(place,zone,route,.512)
			if route.all(func(key:String):return best.get(key,{}).get("weight",.0)>72.):break
	get_tree_hud(true)

func _flowers()->void:
	var cape:=get_first_node_in_group("coast_cape")
	if not check(is_instance_valid(cape),"cape walk"):return
	get_tree_hud(false)
	for species in 3:
		var key:="butterfly_"+str(species)
		for i in range(species,mini(cape._insects.size(),12),3):
			var insect:Node3D=cape._insects[i]
			var base:Vector3=insect.get_meta("perch")
			var road:Vector3=Path.road(base.x)
			var side:=(base-road).normalized()
			var spot:=base-.29*side
			if not _move_to_clear_ground(spot,insect.global_position,4.,18.):continue
			await _store("butterfly_path",cape,[key],.364)
			await _store("butterfly_path",cape,[key],.264)
			if float(best.get(key,{}).get("weight",.0))>19.:break
	get_tree_hud(true)

func _run()->void:
	_boot()
	Path=load("res://scripts/coast/headland.gd")
	capsule.radius=.245
	capsule.height=1.39
	for entry:String in TOWNS:
		var place:String=TOWNS[entry]
		if not MARKS.has(place) or not _want(place):continue
		await game.start_checkpoint(entry)
		await setup(place)
		await _street(place)
	if _want("windward_cape"):
		await motion.go_to(WORLD,"cape_gate",true,.106,true)
		await setup("windward_cape")
		await _flowers()
	for key:String in best:
		audit.made[key]=best[key].record
		for i in 2:
			var path:=out.path_join(key+[".webp","-hidden.webp"][i])
			var file:=FileAccess.open(path,FileAccess.WRITE)
			file.store_buffer(best[key].both[i])
			file.close()
		print("FIELD_VISIT ",key," ",audit.made[key].pixels," ",audit.made[key].bounds)
	audit._write()
	check(best.size()>0,"closer field views")
	await _end()
