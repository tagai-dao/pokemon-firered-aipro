extends "live_world.gd"
## Revisit normal gameplay camera controls and bracket direct and ambient
## light on one frozen game tick. No model overrides, no extra light nodes.
const MARKS := {
	"pallet_town":[
		["qing",Vector3(-8.3,0.,-4.2),Vector3.ZERO],
		["observatory",Vector3(-8.3,0.,-4.2),Vector3(-105.5678,-14.68577,.201412)],
		["meridian",Vector3(-8.3,0.,-4.2),Vector3(-124.4235,-19.67777,-.716)]],
	"viridian_city":[
		["academy",Vector3(5.8,.112309,-130.4258),Vector3.ZERO],
		["arena",Vector3(10.30209,.001375,-153.1786),Vector3(-22.574533,-16.289888,-.269953)]],
	"windward_cape":[
		["citrus_bar",Vector3(115.4814,1.390388,-.127917),Vector3(22.918357,-8.250098,-.716)],
		["pavilion-under",Vector3(94.8,3.61,-5.64),Vector3.ZERO]],
	"route_21":[
		["beachpea_1",Vector3(28.7,0.,103.74),Vector3.ZERO],
		["windpalm_0",Vector3(28.7,0.,103.74),Vector3(135.517379,-18.327356,-.435479)]],
	"route_25":[["skywatch",Vector3(607.,0.,-534.),Vector3.ZERO]]
}
const LEVELS := [
	Vector2.ONE, Vector2(.82,1.), Vector2(.71,1.), Vector2(.61,1.), Vector2(.51,1.),
	Vector2(.79,.87), Vector2(.68,.87), Vector2(.57,.87), Vector2(.68,.76), Vector2(.54,1.08)
]
# Direct, fill and the existing post-process lift / white / mid / chroma.
const GRADES := [
	[Vector2.ONE,Vector4.ZERO],
	[Vector2(.69,1.),Vector4(.048,.872,-.04,.845)],
	[Vector2(.73,.95),Vector4(.046,.902,-.055,.856)],
	[Vector2(.65,.95),Vector4(.058,.90,-.022,.818)],
	[Vector2(.58,.98),Vector4(.052,.927,-.026,.848)],
	[Vector2(.78,1.),Vector4(.056,.868,-.069,.848)],
	[Vector2(.86,1.),Vector4(.052,.936,.038,.83)],
	[Vector2(.94,1.),Vector4(.07,.967,.08,.81)],
	[Vector2(.59,1.),Vector4(.041,.859,.013,.803)],
	[Vector2(.72,1.),Vector4(.036,.904,-.078,.909)]
]
var frames := 0

func _want(zone:String) -> bool:
	return zone in MARKS and super._want(zone)


func _outside(place:String) -> void:
	_time(12)
	await create_timer(2.14).timeout
	await _arrival(place)
	_silent()
	await process_frame
	var actor:Node3D = game.get_player()
	var rig:Node = game.get_camera_rig()
	var sun:DirectionalLight3D = current_scene.get_node("Sun")
	var air:Environment = current_scene.get_node("WorldEnvironment").environment
	var clock:Node = current_scene.get_node("TimeOfDay")
	if not check(sun!=null and air!=null and clock!=null,place+" light nodes"):
		return
	for entry:Array in MARKS[place]:
		var key:String=entry[0]
		var turn:Vector3=entry[2]
		if key.contains("-") and not args.has("gates"):continue
		actor.global_position=entry[1]
		actor.velocity=Vector3.ZERO
		motion.reset_interp(actor)
		rig._user_yaw=turn.x
		rig._user_pitch=turn.y
		rig._user_zoom=turn.z
		rig.snap()
		await create_timer(.79).timeout
		await RenderingServer.frame_post_draw
		print("METER ",key," eye=",root.get_camera_3d().global_position," sun=",sun.light_energy," ambient=",air.ambient_light_energy," period=",clock.period," scale=",sun.energy_scale)
		var direct:=sun.light_energy
		var fill:=air.ambient_light_energy
		var plates:=args.has("grades")
		var post:Node=current_scene.get_node("PostFX")
		for i in (GRADES.size() if plates else (LEVELS.size() if args.has("bracket") else 1)):
			var level:Vector2=GRADES[i][0] if plates else LEVELS[i]
			if plates:post.set_room_curve(GRADES[i][1])
			sun.light_energy=direct*level.x
			air.ambient_light_energy=fill*level.y
			var exposure:Image=audit._take(root)
			check(exposure.save_webp(out.path_join(key+"-%02d.webp"%i),true,.975)==OK,key+" exposure")
			frames+=1
		if plates:post.set_room_curve(Vector4.ZERO)
		sun.light_energy=direct
		air.ambient_light_energy=fill
		if args.has("periods") and key in ["academy","qing","citrus_bar"]:
			for cycle:String in ["morning","midday","afternoon","sunset","night","midday"]:
				clock.apply_period(cycle,0.)
				await create_timer(.3).timeout
				await RenderingServer.frame_post_draw
				print("PERIOD ",key," ",cycle," direct=",sun.light_energy," scale=",sun.energy_scale," ambient=",air.ambient_light_energy)
				var exposure:Image=audit._take(root)
				check(exposure.save_webp(out.path_join(key+"-"+cycle+".webp"),true,.975)==OK,key+" "+cycle)
	if place=="windward_cape" and args.has("gates"):
		await _gate_walk(actor,rig)
	game.get_hud().show()


func _walk_to(actor:Node3D,x:float)->void:
	Input.action_press("move_right")
	for i in 242:
		if actor.global_position.x>=x:break
		await physics_frame
	Input.action_release("move_right")
	await create_timer(.63).timeout
	check(absf(actor.global_position.x-x)<.48,"walk to gate "+str(x))


func _gate_walk(actor:Node3D,rig:Node)->void:
	var cape:=get_first_node_in_group("coast_cape")
	if not check(is_instance_valid(cape),"cape resident"):return
	var gate:MeshInstance3D=cape._port
	var paint:BaseMaterial3D=cape.kits._wood
	actor.global_position=Vector3(17.9,.04,-2.)
	actor.velocity=Vector3.ZERO
	motion.reset_interp(actor)
	rig._user_zoom=0.
	rig._user_pitch=0.
	for stage:String in ["approach","under","clear"]:
		rig._user_yaw=-90. if stage=="approach" else 0.
		rig.snap()
		await create_timer(.79).timeout
		if stage!="approach":
			await _walk_to(actor,23. if stage=="under" else 31.)
			if stage=="clear":
				rig._user_yaw=90.
				rig.snap()
				await create_timer(.76).timeout
		_silent()
		await RenderingServer.frame_post_draw
		var parts:=[]
		var lens:=root.get_camera_3d()
		for mesh:MeshInstance3D in actor._model_visual._motion.find_children("*","MeshInstance3D",true,false):
			if mesh.is_visible_in_tree() and mesh.layers&lens.cull_mask:parts.append([mesh])
		var body:Dictionary=audit._step(root,parts)
		var visible:Dictionary=audit._step(root,[[gate]])
		var faded:bool=gate.material_override!=paint
		var twin:MeshInstance3D=gate.get_meta("shadow_twin") if gate.has_meta("shadow_twin") else null
		check(body.count>256 and visible.count>68,"arch or player missing "+stage)
		if OS.has_feature("web"):
			check(faded==(stage=="under"),"gate opacity not restored "+stage)
			if faded:check(twin!=null and twin.visible,"gate shadow")
			check(paint.albedo_color.a==1. and paint.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"shared wood")
		var path:=out.path_join("gate-"+stage)
		check(body.normal.save_webp(path+".webp",true,.975)==OK,stage)
		check(body.missing.save_webp(path+"-actor-hidden.webp",true,.975)==OK,stage+" hidden")
		print("GATE ",stage," actor=",body.count," gate=",visible.count," faded=",faded," x=",actor.global_position.x)
	check(game.event_zone(actor)=="windward_cape" and not game.menu_open,"gate exit")


func _end()->void:
	check(frames>0,"meter readings")
	print("DAYLIGHT frames=",frames," failures=",errors)
	await super._end()
