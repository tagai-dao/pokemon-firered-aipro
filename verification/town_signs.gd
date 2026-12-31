extends "live_world.gd"
## Read the real 3D labels in streamed zones, including two different destinations in Cerulean.
const SIGNS := {
	"viridian":{"ViridianSign":["常青市","VIRIDIAN CITY"]},
	"pallet":{"PalletSign":["真新镇","PALLET TOWN"]},
	"cerulean":{"CeruleanSign":["华蓝市","CERULEAN CITY"],"CeruleanSouthSign":["华蓝市","CERULEAN CITY"],"CampGateSign":["华蓝训练营","CERULEAN TRAINING CAMP"]},
	"vermilion":{"CitySign":["枯叶市","VERMILION CITY"]},
	"lavender":{"CitySign":["紫苑镇","LAVENDER TOWN"]},
}
var total := 0

func _run()->void:
	_boot()
	DirAccess.make_dir_recursive_absolute(out)
	for entry:String in SIGNS:
		await game.start_checkpoint(entry)
		_time(21 if entry=="viridian" else 12)
		await create_timer(2.45).timeout
		var zone:Node=get_first_node_in_group("zone_streamer").loaded.get(TOWNS[entry])
		if not check(is_instance_valid(zone),"unloaded "+entry):continue
		var found:=0
		for sign in zone.find_children("*","Node3D",true,false):
			if sign.get("model")=="pallet_kit/town_sign":found+=1
		check(found==SIGNS[entry].size(),"board count "+entry+" "+str(found))
		for key:String in SIGNS[entry]:
			var sign:=zone.get_node_or_null("Signs/"+key) as Node3D
			if not check(is_instance_valid(sign),"missing "+key):continue
			var labels:=sign.find_children("*","Label3D",true,false)
			if not check(labels.size()==1,"label count "+key):continue
			var label:Label3D=labels[0]
			var expected:Array=SIGNS[entry][key]
			check(TranslationServer.translate(sign.talk_to(game.get_player())[0]).begins_with(expected[0]),"dialogue "+key)
			for locale in ["zh_CN","en","zh_CN"]:
				TranslationServer.set_locale(locale)
				await process_frame
				var actual:=label.text.replace(" ","").replace("\n","")
				var wanted:String=expected[int(locale=="en")].replace(" ","")
				print("SIGN ",entry," ",key," ",locale," ",actual)
				check(actual==wanted,key+" expected "+wanted+" saw "+actual)
				total+=1
			if DisplayServer.get_name()!="headless":
				await _photo(entry+"-"+key,label,entry=="viridian")
	check(total==21,"missing boards")
	print("SIGNS_DONE readings=",total," failures=",errors)
	await _end()

func _photo(key:String,label:Label3D,night:bool)->void:
	var player:Node3D=game.get_player()
	var center:=label.global_position
	player.global_position=Vector3(center.x-2.7,label.get_parent_node_3d().global_position.y,center.z+.6)
	if night:
		current_scene.get_node("TimeOfDay").apply_period("night",0.)
		get_first_node_in_group("weather").start_move_rain(Vector2(center.x,center.z),35.,30.)
	await create_timer(.7).timeout
	var camera:=Camera3D.new()
	current_scene.add_child(camera)
	camera.make_current()
	camera.fov=39.
	camera.global_position=center+Vector3(-1.25,1.65,6.25)
	camera.look_at(center+Vector3(-1.,.22,0.))
	# The north board faces a narrow lane. A six-metre camera offset
	# would put this inspection camera inside the opposite building.
	if key=="cerulean-CeruleanSign":
		camera.fov=53.
		camera.global_position=center+Vector3(0.,.08,1.29)
		camera.look_at(center)
	await create_timer(.6).timeout
	await RenderingServer.frame_post_draw
	check(label.is_visible_in_tree() and camera.is_position_in_frustum(center),"visibility "+key)
	check(root.get_texture().get_image().save_png(out.path_join(key+".png"))==OK,"capture "+key)
	camera.queue_free()
