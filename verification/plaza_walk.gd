extends SceneTree
func _initialize():
	call_deferred("run")
func run():
	var g = root.get_node("Game")
	await g.start_checkpoint("pallet")
	root.get_node("Clock").set_time(0,18,41)
	var p=g.get_player()
	var rig=g.get_camera_rig()
	p.global_position=Vector3(-10.7,0,-0.9)
	var b=await g.send_out(0,p.global_position + Vector3.LEFT)
	await create_timer(0.9).timeout
	var props=load("res://scripts/world/props.gd")
	var lamps=[]
	for inst in props.faders_near(p.global_position,12.0):
		if inst.has_meta("sight_bounds") and absf(inst.global_position.z-2.1)<0.01:
			lamps.append(inst)
	if lamps.size()!=2:
		printerr("Expected 2 lamps, found ",lamps.size())
		quit(1)
		return
	var transitions:=[0,0]
	var hidden:=[false,false]
	var masked:=[0,0]
	var found:=[0,0]
	var start:Vector3=p.global_position
	p.debug_move=Vector2.RIGHT
	for i in 240:
		await physics_frame
		if p.global_position.x >= -2.75:
			p.debug_move=Vector2.ZERO
		for j in 2:
			var lamp=lamps[j]
			if hidden[j]==lamp.visible:
				hidden[j]=not lamp.visible
				transitions[j]+=1
				print("lamp x=",lamp.global_position.x," frame=",i," visible=",lamp.visible," player=",p.global_position," buddy=",b.global_position)
			if hidden[j]:
				masked[j]+=1
			if absf(lamp.global_position.x-p.global_position.x)<0.15 and not lamp.visible:
				found[j]+=1
	p.debug_move=Vector2.ZERO
	print("Plaza dusk actual physics walk from ",start," to ",p.global_position," transitions=",transitions," frames hidden=",masked," center checks=",found," final hidden=",hidden)
	await preload("compact.gd").settle(self)
	quit(0 if transitions == [2, 2] and not hidden[0] and not hidden[1] and found[0]>0 and found[1]>0 else 1)
