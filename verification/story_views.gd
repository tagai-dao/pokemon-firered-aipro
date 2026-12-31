extends "live_activities.gd"
## Survey original checkpoints with the normal gameplay cameras. No
## temporary lenses or actor substitutions. One row per loaded destination.
const GYMS:=["gym","cerulean_gym","vermilion_gym","celadon_gym","fuchsia_gym","saffron_gym","cinnabar_gym","viridian_gym"]
const INNER:=["mtmoon","mtmoon_moonlight","ss_anne_b1f","digletts_cave","rock_tunnel","rocket_hideout_b1f","lavender_tower_in","tower_6f","silph_co","silph_10f","saffron_dojo","safari_inside","power_plant","seafoam","cinnabar_volcano","victory_road","victory_road_2f"]
const FINALS:=["e4_lorelei","e4_bruno","e4_agatha","e4_lance","indigo_plateau","league","league_arena"]
var report:=[]
func _run()->void:
	_boot()
	var debug:=root.get_node("Debug")
	debug.auto_dialog=true
	debug.save_slot=0
	var cases:=[]
	if "gyms" in args:cases.append_array(GYMS)
	if "rooms" in args:cases.append_array(INNER)
	if "end" in args:cases.append_array(FINALS)
	for arg in args:
		if arg.begins_with("only="):cases.append_array(Array(arg.substr(5).split(",")))
	for code:String in cases:
		if not check(game.CHECKPOINTS.has(code),"missing "+code):continue
		print("LOADING ",code)
		if code=="gym":
			game._apply_checkpoint(game.CHECKPOINTS[code])
			await motion.go_to(BASE+"pewter_city_interiors.tscn","pw_gym_in",true,.213)
		else:await game.start_checkpoint(code)
		load("res://scripts/state/save_game.gd").enabled=false
		debug.no_trainers=true
		debug.no_encounters=true
		_time(12)
		visitor=game.get_player()
		if not check(is_instance_valid(visitor),"player "+code):continue
		var scene:=current_scene.scene_file_path
		var path:String=BASE+"pewter_city_interiors.tscn" if code=="gym" else game.CHECKPOINTS[code].get("scene",WORLD)
		check(path==scene,code+" destination")
		await create_timer(.87).timeout
		if code=="indigo_plateau" and args.has("wider"):
			# Use just the game's field zoom with its normal camera guard.
			# The actor does not move. No input is sent to the OS.
			var active:Node=game.get_camera_rig()
			var mark:Vector3=visitor.global_position
			await shot(code+"-arrival",.56)
			var prior:float=active._user_zoom
			var increments:=2
			for option in args:
				if option.begins_with("steps="):increments=int(option.get_slice("=",1))
			if args.has("inspect-zoom"):
				for step in [1,2,3,4,5,6,7,8,9,10]:
					active._user_zoom=prior+.58*float(step)
					await shot(code+"-distance-"+str(step),.9)
					var eye:=root.get_camera_3d()
					print("SHOES ",step," ",eye.unproject_position(mark)," ",eye.position)
			active._user_zoom=clampf(prior+increments*.58,-1.25,6.6)
			await create_timer(.71).timeout
			check(visitor.global_position.distance_to(mark)<.025,"actor stayed in place")
			check(is_equal_approx(active._user_zoom-prior,.58*increments),"field zoom steps")
			print("FIELD_ZOOM ",code," from=",prior," to=",active._user_zoom," at=",mark," steps=",increments)
		await shot(code,.56)
		var lens:=root.get_camera_3d()
		var pos:Vector2=lens.unproject_position(visitor.global_position)
		var height:float=pos.y-lens.unproject_position(visitor.global_position+Vector3.UP*1.6).y
		var asset:Node3D=visitor._model_visual
		var real:bool=is_instance_valid(asset) and asset._model_ready and asset.is_visible_in_tree()
		var meta:={"id":code,"room":game.event_zone(visitor),"path":scene,"body":real,"pixels":roundi(height),"center":str(pos.round()),"objects":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),"draws":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)}
		check(real,code+" player rig")
		if real and "bodies" in args:
			var actor_parts:=[]
			for mesh: MeshInstance3D in asset._motion.find_children("*","MeshInstance3D",true,false):
				if mesh.is_visible_in_tree() and mesh.layers&lens.cull_mask:
					actor_parts.append([mesh])
			var delta: Dictionary=audit._step(root,actor_parts)
			meta.actor_pixels=delta.count
			meta.actor_bounds=delta.bounds
			print("ACTOR ",code," ",delta.count," ",delta.bounds)
			if delta.count<256:print("CHECK_VIEW ",code)
			if "reverse" in args:
				# Both saved layers must use the exact A/B/A sample, without
				# advancing time or relying on the previous screenshot.
				check(delta.normal.save_webp(out.path_join(code+".webp"),true,.965)==OK,code+" visible")
				check(delta.missing.save_webp(out.path_join(code+"-actor-hidden.webp"),true,.965)==OK,code+" hidden")
		if current_scene.has_method("room_at"):
			var place: String = current_scene.room_at(visitor.global_position)
			var props := current_scene.get_node_or_null(place+"/Props")
			if props and props.has_meta("cavern_batches"):
				meta.rock=props.get_meta("cavern_batches")
				print("STRATA ",place," ",meta.rock)
				if "stones" in args:meta.batch=_stones(props,code)
				if "inspect" in args and props.has_node("MineralClusters"):
					var cards:=[]
					for prop in props.get_children():
						if str(prop.get("model")).get_file() in ["rock_card","rock_card_small"]:
							for mesh:MeshInstance3D in prop.find_children("*","MeshInstance3D",true,false):
								if not mesh.visible and mesh.has_meta("cluster_source"):cards.append(mesh)
					var sculpt:=props.get_node("MineralClusters") as MultiMeshInstance3D
					check(cards.size()==sculpt.multimesh.instance_count,code+" mineral cards")
					var detail:Dictionary=audit._step(root,[[sculpt]],cards)
					meta.clusters={"count":cards.size(),"pixels":detail.count}
					if detail.count>40 and "reverse" in args:
						check(detail.missing.save_webp(out.path_join(code+"-cards.webp"),true,.963)==OK,"rock cards")
				if "inspect" in args and props.has_node("Outcrop"):
					var original:=[]
					for prop in props.get_children():
						if str(prop.get("model")).ends_with("/void"):
							for mesh:MeshInstance3D in prop.find_children("*","MeshInstance3D",true,false):
								if not mesh.visible:original.append(mesh)
					check(original.size()==props.get_meta("outcrop").masks,code+" roof originals")
					var swap:Dictionary=audit._step(root,[[props.get_node("Outcrop")]],original)
					meta.roof=props.get_meta("outcrop").duplicate()
					meta.roof.pixels=swap.count
					if swap.count>40 and "reverse" in args:
						check(swap.missing.save_webp(out.path_join(code+"-mask.webp"),true,.963)==OK,"roof restore")
			var front := current_scene.get_node_or_null(place + "/Room/_Generated/Threshold") as Node3D
			if front and front.is_visible_in_tree():
				meta.section = place
				meta.parts = {}
				check(front.find_children("*","CollisionObject3D",true,false).is_empty(),code+" unexpected collision")
				for part: GeometryInstance3D in front.get_children():
					meta.parts[str(part.name)] = part.multimesh.instance_count if part is MultiMeshInstance3D else 1
				if "inspect" in args:
					meta.drawn = _inspect(front,code)
				if "back" in args and front.has_node("ApricotScreen"):
					var space := front.get_parent().get_parent() as Node3D
					var old: Vector3 = visitor.global_position
					var sz: Vector2 = space._layout_size()
					visitor.global_position = space.to_global(Vector3(0.,.325,3.425-sz.y*.5))
					await shot(code+"-rear",1.37)
					if "inspect" in args:
						meta.back = _inspect(front,code+"-rear")
					visitor.global_position = old
		if "lighting" in args and current_scene.has_method("room_at"):
			await _light_study(code,current_scene.room_at(visitor.global_position))
		report.append(meta)
		print("LENS ",meta)
		var log:=FileAccess.open(out.path_join("rooms.json"),FileAccess.WRITE)
		log.store_string(JSON.stringify(report,"\t")+"\n")
		log.close()
		if root.get_node("Battle").in_battle:
			print("BATTLE ",code)
			break
	await _end()

func _inspect(front:Node3D,code:String)->Dictionary:
	var report_parts:={}
	for part: GeometryInstance3D in front.get_children():
		var diff:Dictionary=audit._step(root,[[part]])
		report_parts[str(part.name)]=diff.count
		if diff.count > 40 and "reverse" in args:
			var pair:=out.path_join("%s-%s-hidden.webp"%[code,part.name])
			check(diff.missing.save_webp(pair,true,.958)==OK,code+" "+str(part.name))
	print("VISIBLE ",code," ",report_parts)
	return report_parts

func _stones(props:Node3D,code:String)->Dictionary:
	var grouped:=props.find_children("StoneCourse*","MeshInstance3D",false,false)
	var originals:=[]
	for m:MeshInstance3D in props.find_children("*","MeshInstance3D",true,false):
		if m.visible or not m.mesh or not m.mesh.get_surface_count():continue
		var mat:=m.get_active_material(0) as ShaderMaterial
		if mat and mat.shader and mat.shader.resource_path.ends_with("/cave_strata.gdshader"):
			originals.append(m)
	var count:int=props.get_meta("cavern_batches").grouped
	check(count==originals.size(),code+" original pieces")
	var collision_count:=props.find_children("*","CollisionShape3D",true,false).size()
	var frames:=[]
	var draws:=[]
	for mode in [true,false,true]:
		for n in grouped:n.visible=mode
		for n in originals:n.visible=not mode
		RenderingServer.force_draw(false,.00001)
		var im:Image=audit._take(root)
		frames.append(im.get_data())
		draws.append(root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
		if not mode and "reverse" in args:
			im.save_webp(out.path_join(code+"-individual.webp"),true,.97)
	var a:PackedByteArray=frames[0]
	var b:PackedByteArray=frames[1]
	var c:PackedByteArray=frames[2]
	var changed:=0
	for x in range(0,a.size(),4):
		if absi(a[x]-b[x])+absi(a[x+1]-b[x+1])+absi(a[x+2]-b[x+2])<54:continue
		if absi(a[x]-c[x])+absi(a[x+1]-c[x+1])+absi(a[x+2]-c[x+2])>10:continue
		changed+=1
	print("DRAW ",code," count=",count," groups=",grouped.size()," before=",draws[1]," after=",draws[2]," pixels=",changed)
	check(collision_count==props.find_children("*","CollisionShape3D",true,false).size(),code+" collision")
	check(changed*4.0/a.size()<.003,code+" batch silhouette")
	return {"draws":draws,"changed":changed,"collision_shapes":collision_count}

# A diagnostic contact sheet in a disposable process. Keep the same player
# position, architecture, time of day and lens for the whole sweep.
func _light_study(code:String,key:String)->void:
	var bucket:=current_scene.get_node_or_null(key)
	var world:=current_scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if not bucket or not world or not world.environment:return
	var original:=world.environment
	var local:=original.duplicate() as Environment
	var entries:=[]
	for node:Light3D in bucket.find_children("Lamp*","Light3D",true,false):
		entries.append([node,node.light_energy])
	print("ILLUMINATION ",code," environment=",original.resource_path," fill=",original.ambient_light_energy," sky=",original.ambient_light_sky_contribution," lamps=",entries.size())
	world.environment=local
	var variants:=[Vector3(.768,.898,1.),Vector3(.54,.778,1.),Vector3(.397,.65,1.),Vector3(.742,.417,1.),Vector3(.588,.839,.82),Vector3(.842,.58,.712)]
	for i in variants.size():
		var mixin:Vector3=variants[i]
		local.ambient_light_energy=original.ambient_light_energy*mixin.x
		local.tonemap_exposure=original.tonemap_exposure*mixin.z
		for row:Array in entries:row[0].light_energy=row[1]*mixin.y
		await shot("%s-lamp-%d"%[code,i],.077)
	for row:Array in entries:row[0].light_energy=row[1]
	world.environment=original
