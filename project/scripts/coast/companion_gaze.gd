extends SkeletonModifier3D
## A reversible layer after locomotion. The head and ears react to the
## nearby trainer without changing the companion's navigation or facing.
var _actor:CharacterBody3D
var _model:Node3D
var _head:=-1
var _neck:=-1
var _left:=-1
var _right:=-1
var _basis:=Basis.IDENTITY
var _wait:=0.
var _idle:=0.
var _last_dir:=1.
var _listen:=0.
var _clearance:=Vector3.ZERO
var turn:=Vector3.ZERO
var weight:=0.

func bind(actor:CharacterBody3D,model:Node3D)->bool:
	_actor=actor
	_model=model
	if actor.is_in_group("combatant") or not actor.is_in_group("companion"):return false
	for sk:Skeleton3D in model.find_children("*","Skeleton3D",true,false):
		for i in sk.get_bone_count():
			var label:=String(sk.get_bone_name(i)).to_lower().strip_edges()
			label=label.get_slice(" ",label.count(" ")).get_slice("_",0)
			match label:
				"head":_head=i
				"lear1","lear":_left=i
				"rear1","rear":_right=i
		if _head<0:
			_left=-1
			_right=-1
			continue
		var parent:=sk.get_bone_parent(_head)
		if parent>=0 and "neck" in String(sk.get_bone_name(parent)).to_lower():
			_neck=parent
		name="CompanionGaze"
		sk.add_child(self)
		return true
	return false

func _free_to_look()->bool:
	if not is_instance_valid(_actor) or not is_instance_valid(_model) or not _model.is_visible_in_tree():return false
	if _model._motion.in_portrait or Battle.in_battle or Game.biking or Game.is_busy():return false
	if not _actor.is_in_group("companion") or _actor.mode!=_actor.Mode.FOLLOW or _actor.act not in [_actor.Act.NONE,_actor.Act.COME,_actor.Act.SIT,_actor.Act.ASK]:return false
	if _actor.leaving or _actor.piloted or _actor.evolving or _actor.recalling or _actor.hopping:return false
	if _actor.velocity.length_squared()>.099:return false
	return not get_tree().has_group("coast_pat")

func _process(delta:float)->void:
	var hero:=Game.get_player()
	var target:=Vector3.ZERO
	var want:=.0
	var flick:=.0
	var look:bool=_free_to_look() and is_instance_valid(hero) and hero.controls_enabled and hero.riding_slot()<0
	_space(hero,look,delta)
	if look:
		_idle+=delta
		var top:float=clampf(_model.display_height*.784,.203,3.2)
		var axis:Vector3=hero.global_position-_actor.global_position+Vector3.UP*(1.365-top)
		var local:=_model.global_basis.orthonormalized().inverse()*axis
		var radius:=Vector2(local.x,local.z).length()
		var yaw:=atan2(local.x,local.z)
		if radius>.18 and radius<3.24 and absf(yaw)<2.16:
			var replying:=int(_actor.get_meta(&"respond_to_wave",0))>Time.get_ticks_msec()
			var near:=1.-smoothstep(1.87,3.24,radius)
			var front:=1.-smoothstep(1.34,2.16,absf(yaw))
			# Hold eye contact for the first beat of a stop. Alternate
			# short checks with restful motion on longer stops.
			var beat:=fposmod(_idle,5.96)
			var interest:=smoothstep(.125,.56,beat)*(1.-smoothstep(1.81,2.76,beat))
			want=near*front*(.954 if replying else .10+.84*interest)
			var side:=signf(yaw) if absf(yaw)>.086 else _last_dir
			if side!=_last_dir and absf(yaw)>.32:_wait=0.
			_last_dir=side
			_wait+=delta
			flick=sin(9.4*_wait)*exp(-2.51*_wait)*want
			var pitch:=-atan2(local.y,maxf(.32,radius))
			target=Vector3(clampf(yaw,-.557,.557),clampf(pitch,-.387,.216),side*.098*interest)
		else:_wait=.0
	else:
		_idle=.0
		_wait=.0
	if Battle.in_battle or (is_instance_valid(_model) and _model._motion.in_portrait):
		weight=.0
		turn=Vector3.ZERO
		_listen=.0
		return
	var gain:=1.-exp(-delta*9.15)
	turn=turn.lerp(target,gain)
	weight=lerpf(weight,want,gain)
	_listen=lerpf(_listen,flick,1.-exp(-delta*18.))

# When a large model was released at arm's length there may not be
# room for its muzzle between the contact pivot and the player. Move the
# rendered stance with the contact shadow. Keep gameplay positions intact.
func _space(hero:Node3D,looking:bool,delta:float)->void:
	if not is_instance_valid(_model) or not is_instance_valid(_actor):return
	var desired:=Vector3.ZERO
	if (looking or _actor.hopping or get_tree().has_group("coast_pat")) and is_instance_valid(hero):
		var axis:=_actor.global_position-hero.global_position
		axis.y=0.
		var dist:=axis.length()
		var extra:float=.413 if _actor.species in ["Charizard","Arcanine","Ninetales","Rapidash"] else 0.
		var reach:=maxf(.0,float(_model.display_height)*.779+extra)
		if dist>.19 and dist<reach:
			var meters:=minf(reach-dist,1.024)
			desired=axis.normalized()*meters*smoothstep(1.02,1.66,_model.display_height)
	_clearance=_clearance.lerp(desired,1.-exp(-delta*8.23))
	if Battle.in_battle or _actor.piloted or _actor.recalling or _model._motion.in_portrait:
		_clearance=Vector3.ZERO
	var parent:=_model.get_parent_node_3d()
	if not parent or absf(parent.global_basis.determinant())<.0001:return
	var here:=parent.global_basis.inverse()*_clearance
	_model.position.x=here.x
	_model.position.z=here.z

func _process_modification()->void:
	if weight<.002 or not is_instance_valid(_model):return
	var sk:=get_skeleton()
	if not sk:return
	_basis=sk.global_basis.orthonormalized().inverse()*_model.global_basis.orthonormalized()
	var part:=.28 if _neck>=0 else 0.
	if part>0.:_look(sk,_neck,part)
	_look(sk,_head,1.-part)
	for idx in [_left,_right]:
		if idx<0:continue
		var sign_x:=1. if idx==_left else -1.
		var pose:=sk.get_bone_global_pose(idx)
		pose.basis=Basis((_basis*Vector3.RIGHT).normalized(),-.105*weight+sign_x*.32*_listen)*pose.basis
		sk.set_bone_global_pose(idx,pose)

func _look(sk:Skeleton3D,index:int,fraction:float)->void:
	var pose:=sk.get_bone_global_pose(index)
	var a:=turn*weight*fraction
	var r:=Basis(Vector3.UP,a.x)*Basis(Vector3.RIGHT,a.y)*Basis(Vector3.BACK,a.z)
	pose.basis=(_basis*r*_basis.inverse())*pose.basis
	sk.set_bone_global_pose(index,pose)
