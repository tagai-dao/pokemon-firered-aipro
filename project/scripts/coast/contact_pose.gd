extends RefCounted
## The contact radius belongs to the original small footprints. The two
## animated bodies can be much wider. Balance them around the original
## contact point after both simulations have advanced, without moving either
## collision shape, altering the damage ray or extending the hit window.
var _first:Node3D
var _second:Node3D

func release()->void:
	for actor in [_first,_second]:
		if is_instance_valid(actor):
			actor.position.x=0.
			actor.position.z=0.
	_first=null
	_second=null

func frame()->void:
	if is_instance_valid(_first) or is_instance_valid(_second):release()
	if not Battle.in_battle or Battle.online or Battle.online_guest or Battle._intro or Battle._ending:return
	if Battle._switching or Battle._foe_switching or not Battle.guest_allies.is_empty() or not Battle.extra_foes.is_empty():return
	if not is_instance_valid(Battle.partner) or not is_instance_valid(Battle.wild):return
	var a:Node3D=Battle.partner
	var b:Node3D=Battle.wild
	if not a.is_inside_tree() or not b.is_inside_tree():return
	var line:=a.global_position-b.global_position
	if line.length_squared()>6.25:return
	var first:Node3D=a.get("_model_visual")
	var second:Node3D=b.get("_model_visual")
	if not is_instance_valid(first) or not is_instance_valid(second) or not first.visible or not second.visible:return
	var left:=clampf(float(first.display_height)*float(a.cast_scale),.24,2.67)
	var right:=clampf(float(second.display_height)*float(b.cast_scale),.24,2.67)
	var lift:=absf(line.y)
	var contact_height:=minf(left,right)
	if lift>=contact_height*.84:return
	line.y=.0
	var gap:=line.length()
	if gap<.005:return
	var room:=(left+right)*.393
	# Contact is allowed at the paws, horns and leading edge of a strike.
	# Bound correction by the smaller body so a tiny target cannot slide.
	var allowance:=minf(contact_height*.26,.207)
	var correction:=clampf((room-gap)*.5,0.,allowance)*(1.-smoothstep(.24,.84,lift/contact_height))
	if correction<.001:return
	var delta:=line*(correction/gap)
	_first=first
	_second=second
	_place(first,delta)
	_place(second,-delta)

func _place(actor:Node3D,delta:Vector3)->void:
	var axis:=actor.get_parent_node_3d().global_basis
	if absf(axis.determinant())<.0001:return
	var local:=axis.inverse()*delta
	actor.position.x=local.x
	actor.position.z=local.z
