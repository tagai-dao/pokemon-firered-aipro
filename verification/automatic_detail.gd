extends "close_check.gd"
## Exercise the shipped actor's own frame callback. Change the test camera
## and wait real engine ticks, without calling the mesh selector or forcing a
## tier. The stage never opens a window and is used for logic, not photos.
const FRACTIONS:=[.07,.19,.30,.22,.12,.09,.30,.32,.09]
const EXPECTED:={0:"001100010",1:"011110010"}
const TURNED_AWAY:=6

func _one(id:String,kind:String)->void:
	var pawn:=Node3D.new()
	stage.add_child(pawn)
	var sprite:=Sprite3D.new()
	pawn.add_child(sprite)
	var rig:Node3D=actor.attach(sprite,kind,1.60,false,true)
	if not check(is_instance_valid(rig) and rig._model_ready and is_instance_valid(rig._close_mesh),id,"initialization"):
		pawn.free()
		return
	if id in ["chase","green","red","elaine"]:
		var kit:=load("res://scripts/coast/field_kit.gd").new() as Node
		kit.equip(sprite,rig)
		kit.set_process(false)
	var selection:RefCounted=rig._close_mesh
	var initial:={}
	var settings:=root.get_node("Settings")
	var old_quality:int=settings.quality
	var traces:=[]
	lens.make_current()
	for node:MeshInstance3D in rig.find_children("*","MeshInstance3D",true,false):
		if not node.mesh:continue
		var mats:=[]
		for i in node.mesh.get_surface_count():mats.append(node.get_active_material(i))
		initial[node]=[node.mesh,node.skin,mats]
	for tier in [0,1]:
		settings.quality=tier
		var states:=""
		for index in FRACTIONS.size():
			var size:float=FRACTIONS[index]
			var height:=float(rig.display_height)
			lens.position=Vector3(0.,height*.51,height/(2.*size*tan(deg_to_rad(lens.fov*.5))))
			lens.rotation=Vector3(0.,PI if index==TURNED_AWAY else 0.,0.)
			lens.force_update_transform()
			# One complete interval for even the most staggered update.
			for i in 8:
				await process_frame
			states+="1" if selection.fine else "0"
			check(rig.visible and rig.is_processing() and sprite.layers==0,id,"inactive rig")
			if not selection._checked:continue
			for part:MeshInstance3D in selection._parts:
				var prior:Array=initial[part]
				check((part.mesh!=prior[0])==bool(selection.fine) and part.skin==prior[1],id,"live mesh or skin")
				for i in part.mesh.get_surface_count():
					check(part.get_active_material(i)==prior[2][i],id,"live material")
					if part.has_meta(&"expression_frame"):
						var channels:=Mesh.ARRAY_FORMAT_TEX_UV2 | Mesh.ARRAY_FORMAT_COLOR
						check((part.mesh.surface_get_format(i)&channels)==channels,id,"expression coordinates")
						var live:=part.get_active_material(i) as ShaderMaterial
						if live and live.has_meta(&"bind_expression"):
							check(live in rig.expression._marks and live.get_shader_parameter("mark_count")>0,id,"expression material")
		traces.append(states)
		check(states==EXPECTED[tier],id,"camera tier "+str(tier)+" states "+states)
	settings.quality=old_quality
	var source:String=selection._model.scene_file_path
	results.append({"id":id,"kind":kind,"source":source,"file":selection._file,
		"low":traces[0],"high":traces[1],"parts":selection._parts.size(),"triangles":selection.triangles})
	print("AUTOMATIC ",id," ",traces," parts=",selection._parts.size())
	pawn.free()
