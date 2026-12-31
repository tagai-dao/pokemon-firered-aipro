extends "live_world.gd"
## Test-only checkpoints and normal camera controls. Use an earlier inspection
## run as a list of landmarks, never its images, visibility or drawables.
## Never reparent a model or set an inspection camera in this pass.
var book:Dictionary
var hero:CharacterBody3D
var rig:Node3D
var area:String
var home:Vector3
var indoors:=false
var shape:Shape3D
var wide:=false

func _boot()->void:
	super._boot()
	var path:="res://verification/landmarks.json" if OS.has_feature("web") else out.get_base_dir().path_join("targets.json")
	for a in args:
		if a.begins_with("targets="):path=a.substr(8)
	book=JSON.parse_string(FileAccess.get_file_as_string(path))
	wide=args.has("wide")

func _want(place:String)->bool:
	if not super._want(place):return false
	for k:String in book:
		if _accept(k,place):return true
	return false

func _accept(key:String,place:String)->bool:
	return book[key].place==place and audit.desired.has(key) and (audit.include_only.is_empty() or key in audit.include_only) and (book[key].kind=="inspection" or wide) and not audit.made.has(key)

func _vector(s:String)->Vector3:
	var c:=s.trim_prefix("(").trim_suffix(")").split(",")
	return Vector3(float(c[0]),float(c[1]),float(c[2]))

func _outside(place:String)->void:
	_time(18 if place=="vermilion_city" else 12)
	await create_timer(2.14).timeout
	var streamer:=get_first_node_in_group("zone_streamer")
	var zone:Node=streamer.loaded.get(place) if streamer else null
	if not check(is_instance_valid(zone),"unloaded "+place):return
	indoors=false
	await _walk(place,zone)

func _inside(entry:String,room_key:="")->void:
	_time()
	await create_timer(1.2).timeout
	var room:=current_scene.get_node_or_null(room_key) if room_key!="" else current_scene
	if not check(is_instance_valid(room),"room "+entry):return
	indoors=true
	await _walk(entry,room)

func _space(at:Vector3)->bool:
	if not shape:return true
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=shape
	query.collision_mask=hero.collision_mask
	query.transform=Transform3D(Basis.IDENTITY,at+Vector3.UP*.826)
	query.exclude=[hero.get_rid()]
	return hero.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func _view(base:Vector3,mark:Vector3,j:int)->bool:
	# Turn through the field-camera limits of this build. Reposition the
	# same story actor on ground for a deterministic QA mark, not a cutscene.
	if not base.is_finite() or not mark.is_finite():return false
	var gap:=base.distance_to(mark)
	var solid:=(indoors and gap>7.8) or (not indoors and gap>11.8)
	var radius:=minf(14.4,gap*.687) if solid else (1.62 if indoors else 2.31)
	var toward:=Vector3.ZERO
	var pawn:Vector3=home
	if j>=0:
		var angle:float=[.135,-.48,1.25,-1.245,3.08,.79][j]
		if indoors:angle=[.16,-.53,.57,-.81,.0,.97][j]
		pawn=mark+Vector3(sin(angle),0,cos(angle))*(radius+([.0,.82,1.95,-.391,2.16,.3][j] if not indoors else [.16,.14,.62,-.31,1.12,.38][j]))
		if indoors and solid:pawn=home
		if area=="route_21" and pawn.distance_to(home)>10.:pawn=home
		if area=="windward_cape" and mark.y>7.:pawn=home
		var y:float=motion.ground_y(pawn,INF)
		if not is_finite(y) or y< -1.1 or y>8.:return false
		pawn.y=y+.017
		if not _space(pawn):return false
		var collider:=hero.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if collider and hero.test_move(Transform3D(hero.global_basis,pawn),Vector3(.012,0,.012)):return false
		hero.global_position=pawn
		hero.velocity=Vector3.ZERO
		motion.reset_interp(hero)
	else:
		hero.global_position=home
		hero.velocity=Vector3.ZERO
		motion.reset_interp(hero)
	var delta:=mark-pawn
	var offset:=(.265 if j%2==0 else -.248) if not solid else .086
	var yaw:=rad_to_deg(atan2(-delta.x,-delta.z)+offset)
	if area=="player_house" and mark.distance_to(pawn)<.66:yaw=182.
	rig._user_yaw=wrapf(yaw-rig._yaw_off,-180.,180.)
	rig._user_zoom=clampf((gap-radius)*.64-2.96,-.883,5.46) if solid else (-.716 if j!=2 else 1.11)
	var rise:=rad_to_deg(atan2(1.17-delta.y,maxf(1.4,Vector2(delta.x,delta.z).length()+3.1)))
	rig._user_pitch=clampf(rise*1.07-6.7,-23.,43.)
	rig.snap()
	return true

func _record(place:String,scope:Node,keys:PackedStringArray)->void:
	var cam:=root.get_camera_3d()
	if not is_instance_valid(cam) or keys.is_empty():return
	audit.pose={"actor":str(hero.global_position),"yaw":rig._user_yaw,"pitch":rig._user_pitch,"zoom":rig._user_zoom,"heading":rig.field_heading(),"zone":game.event_zone(hero)}
	audit.scan(place,scope,true,keys)

func _walk(place:String,scope:Node)->void:
	hero=game.get_player()
	rig=game.get_camera_rig()
	area=place
	home=hero.global_position
	shape=CapsuleShape3D.new()
	shape.radius=.242
	shape.height=1.37
	await _arrival(place)
	_silent()
	await process_frame
	var keys:=PackedStringArray()
	for key:String in book:
		if _accept(key,place):keys.append(key)
	var seen:=0
	print("PHOTOGRAPH ",place," ",keys," ",rig._trail_shot)
	if not keys.is_empty():
		_record(place,scope,keys)
	for key:String in keys:
		if audit.made.has(key):continue
		if key in ["bedroll","canteen"]:continue
		var r:Dictionary=book[key]
		var target:=_vector(r.center)
		var base:=_vector(r.eye)
		var hit:=0
		for i in range(-1,6):
			if not _view(base,target,i):continue
			await create_timer(.73 if i<0 else .523).timeout
			if not is_instance_valid(hero) or not is_instance_valid(scope) or game.is_busy():break
			var camera:=root.get_camera_3d()
			if not camera or camera.is_position_behind(target):continue
			var pt:=camera.unproject_position(target)
			if not root.get_visible_rect().grow(66.).has_point(pt):continue
			_record(place,scope,PackedStringArray([key]))
			hit+=1
			if audit.made.has(key):break
		if not audit.made.has(key):print("UNSEEN ",place," ",key," trials=",hit)
		else:seen+=1
	if is_instance_valid(hero):
		hero.global_position=home
		hero.velocity=Vector3.ZERO
		motion.reset_interp(hero)
		rig.center_orbit()
		rig.snap()
	game.get_hud().show()
	print("WALKED ",place," ",seen)
