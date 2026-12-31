extends "live_world.gd"
## Secondary views only. The ordinary player cameras remain the sole
## criterion for accepting a model. Re-use the loaded game nodes and their
## reversible pixel test, never an asset spawned in a separate scene.

const CHOICES := {
	"pallet_town":["ajisai_near","song","song_porch","vestibule","observatory_porch","elm_1"],
	"viridian_city":["chalk_2","elm_2"],
	"pewter_city":["fir_1","fir_2"],
	"saffron_city":["lane_0"],
	"cinnabar_island":["basalt_0","basalt_1","basalt_2"],
	"windward_cape":["skylark","flight_feathers"]
}

func _boot()->void:
	audit=Survey.new()
	super()

func _want(zone:String)->bool:
	return CHOICES.has(zone) and super(zone)

func _outside(place:String)->void:
	audit.include_only=PackedStringArray(CHOICES[place])
	await super(place)

class Survey:
	extends "in_scene.gd"

	func _check(key:String,nodes:Array,cam:Camera3D,place:String,frame_only:bool)->void:
		if frame_only:return
		var original:=cam.global_transform
		var lens:=cam.get_camera_transform()
		var view:=cam.get_viewport()
		var fov:=cam.fov
		var near:=cam.near
		var index:=0
		# The planting near the glasshouse has a clear view over the sill.
		var observer:=Vector3(10.,.44,4.32) if key=="ajisai_near" else original.origin
		var proximity:=INF
		for i in nodes.size():
			var part:AABB=nodes[i][1]
			var priority:=observer.distance_to(part.get_center())/maxf(.03,pow(part.size.length(),.49))
			if priority<proximity:
				index=i
				proximity=priority
		var anchor:GeometryInstance3D=nodes[index][0]
		var focus:AABB=nodes[index][1]
		var parent:Node=anchor
		while parent.get_parent() and parent.scene_file_path.is_empty():
			parent=parent.get_parent()
		var front:=0.
		if parent is Node3D and parent.scene_file_path==PREFIX+key+".glb":
			var direction:Vector3=(parent as Node3D).global_basis.z
			front=atan2(direction.x,direction.z)
			for part:Array in nodes:
				if parent.is_ancestor_of(part[0]):focus=focus.merge(part[1])
		var center:=focus.get_center()
		var size:=focus.size
		var goal:=maxf(.05,maxf(size.y,maxf(size.z,size.x)*.678))
		var distance:=goal*1.74+size.length()*.305
		var bird:=key in ["skylark","flight_feathers"]
		var rock:=key.begins_with("basalt") or key=="chalk_2"
		var tree_line:=key.begins_with("elm") or key.begins_with("fir")
		var angles:=[Vector2(.08,.13),Vector2(-.42,.21),Vector2(.75,.35),Vector2(-1.34,.33),
				Vector2(1.6,.37),Vector2(2.92,.28),Vector2(-2.39,.58),Vector2(.14,.86)]
		if rock:angles=[Vector2(-.7,.64),Vector2(1.24,.79),Vector2(3.,1.25),Vector2(2.02,.43),
				Vector2(-2.23,.81),Vector2(.68,1.15),Vector2(-1.41,.45)]
		if bird:angles=[Vector2(-.4,-.19),Vector2(1.24,-.31),Vector2(.82,.61),
				Vector2(2.85,.54),Vector2(-2.25,-.38),Vector2(1.94,-.43)]
		if bird:distance*=1.45
		if tree_line:distance*=1.13
		if rock:distance*=1.32
		var lens_width:=42.
		if key.begins_with("basalt"):
			# Rim_* is one instanced mesh for an entire volcanic slope. Frame its
			# shared summit from offshore, not a single rock amid nearby trees.
			center=Vector3(51.,4.7,226.6)
			var eyes:={"basalt_0":Vector3(29.,13.6,231.8),
				"basalt_1":Vector3(42.8,17.6,206.8),"basalt_2":Vector3(34.9,17.,242.6)}
			var lead:Vector3=eyes[key]-center
			distance=lead.length()
			angles=[Vector2(atan2(lead.x,lead.z),asin(lead.y/distance))]
			front=0.
		if key=="vestibule" and parent is Node3D and parent.scene_file_path==PREFIX+key+".glb":
			# Inspect the actual interior joinery from just inside the doors.
			var porch:=parent as Node3D
			center=porch.to_global(Vector3(-.07,1.16,-2.25))
			var forward:=porch.to_global(Vector3(.12,1.43,-.158))-center
			distance=forward.length()
			front=0.
			angles=[Vector2(atan2(forward.x,forward.z),asin(forward.y/distance))]
			lens_width=68.
		if key=="song":
			front=0.
			distance=9.45
			angles=[Vector2(.773,.368),Vector2(-.81,.431)]
		if key=="ajisai_near":
			front=0.
			angles=[Vector2(.42,.43),Vector2(.08,.395),Vector2(-.37,.41)]
		var best:=-INF
		var choice:Dictionary={}
		var best_eye:=Vector3.ZERO
		var trials:=[]
		for angle:Vector2 in angles:
			var yaw:=front+angle.x
			var tilt:=angle.y
			var dir:=Vector3(sin(yaw)*cos(tilt),sin(tilt),cos(yaw)*cos(tilt))
			var d:=maxf(distance,anchor.visibility_range_begin+1.)
			if anchor.visibility_range_end>0.:d=minf(d,anchor.visibility_range_end*.86)
			cam.fov=clampf(rad_to_deg(2.*atan(tan(deg_to_rad(lens_width*.5))*distance/d)),8.,71.)
			cam.near=minf(near,d*.033)
			cam.look_at_from_position(center+dir*d,center)
			cam.force_update_transform()
			RenderingServer.camera_set_transform(cam.get_camera_rid(),cam.get_camera_transform())
			RenderingServer.force_draw(false,.00001)
			var shot:=_step(view,nodes)
			var changed:int=shot.count
			trials.append(changed)
			if changed<MIN_PIXELS:continue
			var bounds:Array=shot.bounds
			var pixels:=Vector2(shot.normal.get_width(),shot.normal.get_height())
			var a:=Vector2(bounds[0],bounds[1])/pixels
			var b:=Vector2(bounds[2]+1,bounds[3]+1)/pixels
			var pos:=(a+b)*.5
			var shift:=pos.distance_to(Vector2(.5,.5))
			var edge:=minf(minf(a.x,a.y),minf(1.-b.x,1.-b.y))
			var coverage:=changed/(pixels.x*pixels.y)
			var weight:=sqrt(minf(.48,coverage))*maxf(.08,1.-shift*1.67)
			if edge<=.002:weight*=.42
			if coverage>.64:weight*=.22
			if weight>best:
				best=weight
				best_eye=cam.global_position
				choice=shot
			if weight>.306 and edge>.055 and shift<.106:break
		cam.fov=fov
		cam.near=near
		cam.global_transform=original
		cam.force_update_transform()
		RenderingServer.camera_set_transform(cam.get_camera_rid(),lens)
		traces[key]=trials
		if choice.is_empty():
			print("COVERED_OR_SMALL ",key," ",place," ",trials)
			return
		var file:=output.path_join(key)
		var a:Image=choice.normal
		var b:Image=choice.missing
		if a.save_webp(file+".webp",true,.925)!=OK or b.save_webp(file+"-hidden.webp",true,.925)!=OK:
			push_error("Write failed "+key)
		made[key]={"place":place,"node":String(anchor.get_path()),"drawables":nodes.size(),"src":nodes[index][2],
			"eye":str(best_eye),"center":str(center),"kind":"inspection","survey":true,
			"pixels":choice.count,"bounds":choice.bounds,"width":a.get_width(),"height":a.get_height()}
		print("PROOF ",key," ",place," ",choice.count," ",choice.bounds," candidates ",trials)
