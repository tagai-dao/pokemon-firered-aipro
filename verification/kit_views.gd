extends "natural_routes.gd"
## Compare what is attached to each kind of pack from behind and both
## sides. Optional calibration data is taken from the actual skinned bags.

func _run()->void:
	_boot()
	var styles:Script=load("res://scripts/coast/travel_style.gd")
	game.flags.erase(styles.FLAG)
	await motion.go_to(WORLD,"start",true,.106,true)
	await setup("pallet_town")
	get_tree_hud(false)
	for i in 4:
		var key:String=styles.KEYS[i]
		if not check(styles.apply(i),"wear "+key):continue
		await create_timer(.89).timeout
		var kit:=visitor.get_node_or_null("FieldKit")
		var s:Skeleton3D=visitor._model_visual._motion.find_children("*","Skeleton3D",true,false).front()
		print("PACK ",key," roll=",is_instance_valid(kit._bedroll)," flask=",is_instance_valid(kit._flask)," skin=",s.global_basis.x.length())
		if args.has("fit"):_fit_pack(s,key)
		if args.has("visual"):
			for yaw:float in [180.,129.,-132.,84.,-84.]:
				rig._user_yaw=yaw
				rig._user_pitch=-5.8
				rig._user_zoom=-1.25
				rig.snap()
				await shot(key+str(int(yaw)),.55)
			if args.has("proof"):await document("pallet_town",visitor,["bedroll","canteen","tidewatch"],.37)
		if args.has("travel"):await _stride(kit,s,key)
	get_tree_hud(true)
	await _end()

func _stride(kit:Node,s:Skeleton3D,key:String)->void:
	if not check(is_instance_valid(kit._flask) and is_instance_valid(kit._bedroll),key+" needs both accessories"):return
	var start:Vector3=visitor.global_position
	var bone:="BagA3" if key=="chase" else "Bag3"
	var index:=s.find_bone(bone)
	if not check(index>=0 and kit._bedroll.get_parent().bone_name==bone and kit._flask.get_parent().bone_name==bone,"bag bone "+key):return
	var home:Transform3D=s.global_transform*s.get_bone_global_pose(index)
	var rp:Vector3=home.affine_inverse()*kit._bedroll.global_position
	var bp:Vector3=home.affine_inverse()*kit._flask.global_position
	var loft:=.0
	var bob:=.0
	var sway:=0.
	var ready:=0
	for sprint in [false,true]:
		var label:String=key+("-run" if sprint else "-walk")
		rig._user_yaw=149. if sprint else -151.
		rig._user_pitch=-3.8
		rig._user_zoom=-1.25
		rig.snap()
		visitor.debug_move=Vector2.DOWN
		if sprint:Input.action_press("run")
		for i in 24:
			await process_frame
			if not is_instance_valid(kit) or not is_instance_valid(kit._flask):
				if sprint:Input.action_release("run")
				check(false,"lost pack "+label)
				return
			var actual:Transform3D=s.global_transform*s.get_bone_global_pose(index)
			var expected:Vector3=actual*rp
			loft=maxf(loft,expected.distance_to(kit._bedroll.global_position))
			bob=maxf(bob,(actual*bp).distance_to(kit._flask.global_position))
			sway=maxf(sway,absf(kit._flask.rotation.y))
			if visitor.velocity.length()>1.:ready+=1
			if args.has("visual") and i==14:await shot(label,0.)
		visitor.debug_move=Vector2.ZERO
		if sprint:Input.action_release("run")
		await create_timer(.14).timeout
		visitor.global_position=start
		visitor.velocity=Vector3.ZERO
		motion.reset_interp(visitor)
		await create_timer(.33).timeout
	visitor.row=0
	rig.center_orbit()
	rig.snap()
	await create_timer(.46).timeout
	print("STRIDE ",key," active=",ready," rollGap=",loft," flaskGap=",bob," sway=",sway)
	check(ready>=14 and maxf(loft,bob)<.002 and sway>.03,key+" stays attached during walk and run")

func _fit_pack(s:Skeleton3D,key:String)->void:
	var start:Vector3=visitor.global_position
	for i in s.get_bone_count():
		var label:=s.get_bone_name(i)
		if not (label.begins_with("Bag") or label in ["LHand","Spine2","Head"]):continue
		var t:Transform3D=s.global_transform*s.get_bone_global_pose(i)
		print("JOINT ",label," ",(t.origin-start).snapped(Vector3.ONE*.001)," ",t.basis.orthonormalized())
	var data:PackedVector3Array=[]
	for obj:MeshInstance3D in visitor._model_visual._motion.find_children("*","MeshInstance3D",true,false):
		if not obj.skin or not obj.mesh:continue
		if not "bag" in obj.name.to_lower():
			if key=="green":print("OTHER ",obj.name)
			continue
		var bind:Array[Transform3D]=[]
		for slot in obj.skin.get_bind_count():
			var joint:=obj.skin.get_bind_bone(slot)
			if joint<0:joint=s.find_bone(obj.skin.get_bind_name(slot))
			if not check(joint>=0,"valid "+key+" binding"):return
			bind.append(s.get_bone_global_pose(joint)*obj.skin.get_bind_pose(slot))
		for surf in obj.mesh.get_surface_count():
			var geom:=obj.mesh.surface_get_arrays(surf)
			var points:PackedVector3Array=geom[Mesh.ARRAY_VERTEX]
			var bones:PackedInt32Array=geom[Mesh.ARRAY_BONES]
			var weights:PackedFloat32Array=geom[Mesh.ARRAY_WEIGHTS]
			var count:=int(bones.size()/points.size())
			for i in points.size():
				var pos:=Vector3.ZERO
				for j in count:
					var k:=i*count+j
					if weights[k]>.0:pos+=(bind[bones[k]]*points[i])*weights[k]
				data.append(s.to_global(pos)-start)
	if not check(not data.is_empty(),"sampled "+key):return
	var stream:=FileAccess.open(out.path_join(key+".bin"),FileAccess.WRITE)
	stream.store_buffer(data.to_byte_array())
	stream.close()
	print("SKIN ",key," ",data.size())
