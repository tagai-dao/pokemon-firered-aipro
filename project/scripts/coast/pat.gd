extends SkeletonModifier3D
## One field gesture per successful pat. Gameplay still owns the cooldown,
## rewards, body collision, locomotion, and the companion's original reaction.
const ID := &"field_pat"
const Props := preload("res://scripts/world/props.gd")
var player: Node3D
var buddy: CharacterBody3D
var visual: Node3D
var partner: Node3D
var _start := Vector3.ZERO
var _spot := Vector3.ZERO
var _clock := .0
var _at := -1.
var _captured := false
var _contact := Vector3.ZERO
var _amount := 0.
var _label := {}
var _frame := Basis.IDENTITY
var _units := 1.
var hand_error := 1.
var ankle_error := 0.
var palmed := false

func begin(kit:Node, companion:CharacterBody3D) -> bool:
	player=kit._player
	buddy=companion
	visual=kit._visual
	partner=companion.get("_model_visual")
	if companion.combat!=null and companion.combat.fish:return false
	if not is_instance_valid(partner) or not partner.visible or not is_instance_valid(visual) or not visual.visible:return false
	if not player.controls_enabled or player.riding_slot()>=0 or Game.biking or Battle.in_battle or kit.raised:return false
	var gap:=buddy.global_position-player.global_position
	if absf(gap.y)>.386:return false
	gap.y=.0
	if gap.length_squared()>4.42 or gap.length()<.11:return false
	var sk:Skeleton3D=kit._pose.get_skeleton()
	for key in ["Waist","Spine1","Spine2","Neck","Head","RArm","RForeArm","RHand","RFingerB1","RFingerC1","RFingerE1","LThigh","LLeg","LFoot","RThigh","RLeg","RFoot","LArm","LForeArm"]:
		var j:=sk.find_bone(key)
		if j<0:return false
		_label[key]=j
	var direction:=gap.normalized()
	_start=player.global_position
	var radius:=minf(.69,float(buddy.body_radius()))
	_spot=_start+direction*clampf(.549+radius*.834,.665,1.162)
	if absf(Game.ground_y(_spot,_start.y-2.)-_start.y)>.31:return false
	var wall:=PhysicsRayQueryParameters3D.create(_start+Vector3.UP*.58,buddy.global_position+Vector3.UP*.58,1,[player.get_rid(),buddy.get_rid()])
	if not player.get_world_3d().direct_space_state.intersect_ray(wall).is_empty():return false
	# The right hand is just off the centreline. Turn to meet that side.
	player.face_toward(_start+direction.rotated(Vector3.UP,.186),false)
	name="FieldPat"
	sk.add_child(self)
	add_to_group("coast_pat")
	buddy.set_meta(ID,self)
	kit._wave_clock=maxf(kit._wave_clock,1.4)
	return true

func steering(delta:float)->Vector3:
	var to:=_spot-buddy.global_position
	to.y=0.
	if _at<.0 and to.length()>.052:
		return to.normalized()*minf(3.23,to.length()/maxf(.063,delta))
	var back:=player.global_position-buddy.global_position
	back.y=0.
	if back.length_squared()>.001:buddy.facing=back.normalized()
	return Vector3.ZERO

func _clear()->void:
	if is_instance_valid(buddy) and buddy.has_meta(ID) and buddy.get_meta(ID)==self:
		buddy.remove_meta(ID)

func _exit_tree()->void:_clear()

func _end(react:bool)->void:
	_clear()
	_amount=.0
	if react and is_instance_valid(buddy) and buddy.is_inside_tree() and not buddy.hopping and not buddy.leaving and not buddy.evolving:
		buddy.react_pet()
	queue_free()

func _process(delta:float)->void:
	if is_queued_for_deletion():return
	_clock+=delta
	if not is_instance_valid(buddy) or not buddy.is_inside_tree() or not is_instance_valid(partner) or not is_instance_valid(player):
		_end(false)
		return
	if Game.is_busy() or not player.controls_enabled or player.riding_slot()>=0 or Game.biking or buddy.piloted or buddy.evolving or buddy.leaving or buddy.hopping or not partner.visible:
		_end(false)
		return
	if _start.distance_squared_to(player.global_position)>.013:
		# Input always wins. Keep the local feedback without holding the follower.
		partner.expression.smile(.52)
		_end(false)
		return
	if _at<.0:
		var lateral:=buddy.global_position-_spot
		lateral.y=0.
		if lateral.length()>.072 and (buddy.global_position-_start).length()>(_spot-_start).length():
			if _clock>.71:_end(true)
			return
		_at=.0
	_at+=delta
	_amount=smoothstep(.015,.41,_at)*(1.-smoothstep(.891,1.238,_at))
	if not _captured and _at>.248:
		_capture()
		_captured=true
	if not palmed and _at>.402:
		partner.expression.smile(.947)
		visual.expression.smile(.675)
		palmed=true
	if _at>1.246:_end(true)

func _target()->Vector3:
	if _captured:return partner.to_global(_contact)
	var h:=clampf(float(partner.display_height)*.965,.392,1.132)
	var toward:=(_start-buddy.global_position)
	toward.y=0.
	return buddy.global_position+Vector3.UP*h+toward.normalized()*clampf(float(buddy.body_radius())*.78,.064,.398)

func _capture()->void:
	# Sample once, after the buddy turns to face the player. Follow the local
	# surface from then on. A large creature gets a shoulder pat at reach.
	var goal:=_target()
	var best:=goal
	var best_cost:=INF
	var to_hand:=visual.global_basis.orthonormalized().inverse()
	if DisplayServer.get_name()!="headless":
		for part:MeshInstance3D in Props.meshes(partner):
			if not part.is_visible_in_tree() or part.mesh==null or part.name==&"ContactShadow":continue
			var source:Mesh=part.bake_mesh_from_current_skeleton_pose() if part.skin!=null else part.mesh
			if source==null:continue
			var world:=part.global_transform
			for k in source.get_surface_count():
				var points:PackedVector3Array=source.surface_get_arrays(k)[Mesh.ARRAY_VERTEX]
				var stride:=maxi(1,points.size()/730)
				for j in range(0,points.size(),stride):
					var p:=world*points[j]
					var rel:=to_hand*(p-_start)
					if rel.y<.26 or rel.y>1.235 or rel.z<.245 or rel.z>.829:continue
					var cost:=p.distance_squared_to(goal)+2.31*pow(rel.z-.558,2.)+.39*pow(rel.x+.108,2.)-.047*rel.y
					if cost<best_cost:
						best_cost=cost
						best=p
	_contact=partner.to_local(best)

func _p(b:String)->Vector3:
	return get_skeleton().get_bone_global_pose(_label[b]).origin

func _turn(b:String,q:Quaternion)->void:
	var sk:=get_skeleton()
	var t:=sk.get_bone_global_pose(_label[b])
	t.basis=Basis(q)*t.basis
	sk.set_bone_global_pose(_label[b],t)

func _bend(key:String,axis:Vector3,angle:float)->void:
	_turn(key,Quaternion((_frame*axis).normalized(),angle*_amount))

func _solve(a:String,b:String,c:String,want:Vector3,pole:Vector3)->void:
	var origin:=_p(a)
	var u:=origin.distance_to(_p(b))
	var v:=_p(c).distance_to(_p(b))
	if minf(u,v)<.00001 or origin.is_equal_approx(want):return
	var dir:=origin.direction_to(want)
	var side:=(pole-dir*dir.dot(pole)).normalized()
	if side.is_zero_approx():return
	var distance:=clampf(origin.distance_to(want),absf(u-v)+.000002,u+v-.000002)
	var along:=(distance*distance+u*u-v*v)/(2.*distance)
	var hinge:=origin+dir*along+side*sqrt(maxf(.0,u*u-along*along))
	_turn(a,Quaternion(origin.direction_to(_p(b)),origin.direction_to(hinge)))
	_turn(b,Quaternion(_p(b).direction_to(_p(c)),_p(b).direction_to(origin+dir*distance)))

func _process_modification()->void:
	if _amount<=.0001 or not is_instance_valid(visual) or not is_instance_valid(partner) or not is_instance_valid(buddy):return
	var sk:=get_skeleton()
	var inv:=sk.global_transform.affine_inverse()
	_frame=sk.global_basis.orthonormalized().inverse()*visual.global_basis.orthonormalized()
	_units=1./maxf(.001,sk.global_basis.x.length())
	var target:=_target()
	var height:=target.y-_start.y
	var low:=1.-smoothstep(.44,1.106,height)
	var feet:=[sk.get_bone_global_pose(_label.LFoot),sk.get_bone_global_pose(_label.RFoot)]
	var waist:=sk.get_bone_global_pose(_label.Waist)
	waist.origin+=_frame*Vector3(.0,-(.03+low*.211),.058-.065*low)*_amount*_units
	sk.set_bone_global_pose(_label.Waist,waist)
	for i in 2:
		var side:String=["L","R"][i]
		var foot:Transform3D=feet[i]
		_solve(side+"Thigh",side+"Leg",side+"Foot",foot.origin,_frame*Vector3(.287 if not i else -.287,.0,1.))
		var idx:int=_label[side+"Foot"]
		var pin:=sk.get_bone_global_pose(idx)
		ankle_error=maxf(ankle_error,pin.origin.distance_to(foot.origin)/_units)
		pin.basis=foot.basis
		sk.set_bone_global_pose(idx,pin)
	var lean:=.289+.454*low
	_bend("Spine1",Vector3.RIGHT,.74*lean)
	_bend("Spine2",Vector3.RIGHT,.26*lean)
	_bend("Spine2",Vector3.UP,.227)
	_bend("Head",Vector3.RIGHT,.119-.45*lean)
	_bend("Head",Vector3.UP,-.196)
	_bend("LArm",Vector3.RIGHT,-lean-.156)
	_bend("LArm",Vector3.BACK,.243)
	_bend("LForeArm",Vector3.RIGHT,.227)
	var wave:=sin(clampf((_at-.406)/.48,.0,1.)*TAU*1.5)
	var raise:=.008+.024*wave*wave+.115*(1.-_amount)
	var crown:=inv*target+_frame*Vector3(.0,raise+.015,.039*wave)*_units
	var aim:=(_frame*Vector3(.035,-.095,1.)).normalized()
	var reach:=_p("RHand").distance_to(_p("RFingerC1"))
	var goal:=_p("RHand").lerp(crown-aim*reach*.799,_amount)
	_solve("RArm","RForeArm","RHand",goal,_frame*Vector3(-.766,-.954,-.391))
	var palm:=sk.get_bone_global_pose(_label.RHand)
	var forward:=palm.origin.direction_to(_p("RFingerC1"))
	var thumb:=_p("RFingerE1").direction_to(_p("RFingerB1"))
	var from:=Basis(thumb,forward.cross(thumb),forward).orthonormalized()
	var toward:=Basis(_frame.x,aim.cross(_frame.x),aim).orthonormalized()
	var orientation:=(toward*from.inverse()).get_rotation_quaternion()
	_turn("RHand",Quaternion.IDENTITY.slerp(orientation,_amount))
	if _amount>.99:
		var finger:=_p("RHand").lerp(_p("RFingerC1"),.799)
		hand_error=finger.distance_to(crown)/_units
