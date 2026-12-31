extends Node
## Additive posing for the local player only. The imported animation and
## foot solver run first. SkeletonModifier3D restores the animated pose each frame.
const ROOT := "res://assets/coast/"
const Props := preload("res://scripts/world/props.gd")

class Greeting extends SkeletonModifier3D:
	var rig: Node3D
	var lift := 0.0
	var joy := 0.0
	var grin:=0.
	var phase := 0.0
	var attention := Vector3.ZERO
	var _frame := Basis.IDENTITY
	var _indices := {}

	func _joint(key: String) -> int:
		if not _indices.has(key):
			_indices[key] = get_skeleton().find_bone(key)
		return int(_indices[key])

	# Aim a bone's physical segment in trainer space, preserving its twist.
	# This also works for the different imported bind axes of the four avatars.
	func _aim(base: String, tip: String, heading: Vector3, amount: float) -> void:
		var joint := _joint(base)
		var end := _joint(tip)
		if joint < 0 or end < 0 or amount < .002:
			return
		var s := get_skeleton()
		var pose := s.get_bone_global_pose(joint)
		var now := (s.get_bone_global_pose(end).origin - pose.origin).normalized()
		var goal := (_frame * heading).normalized()
		var diff := Quaternion.IDENTITY.slerp(Quaternion(now,goal),amount)
		pose.basis = Basis(diff) * pose.basis
		s.set_bone_global_pose(joint,pose)

	func _nod(key: String, axis: Vector3, angle: float) -> void:
		var bone := _joint(key)
		if bone < 0 or absf(angle) < .001:
			return
		var s := get_skeleton()
		var pose := s.get_bone_global_pose(bone)
		pose.basis = Basis((_frame*axis).normalized(),angle) * pose.basis
		s.set_bone_global_pose(bone,pose)

	func _nudge(key:String,by:Vector3)->void:
		var joint:=_joint(key)
		if joint<0:return
		var s:=get_skeleton()
		var pose:=s.get_bone_global_pose(joint)
		pose.origin+=by
		s.set_bone_global_pose(joint,pose)


	func _smile(amount:float)->void:
		if amount<.002:return
		var left:=_joint("LSideLip")
		var right:=_joint("RSideLip")
		if left<0 or right<0:return
		var s:=get_skeleton()
		var across:Vector3=s.get_bone_global_pose(left).origin-s.get_bone_global_pose(right).origin
		var up:=(_frame*Vector3.UP).normalized()*across.length()*amount
		# Use the mouth width as the local unit to account for each face rig.
		_nudge("LSideLip",up*.153+across*.054*amount)
		_nudge("RSideLip",up*.153-across*.054*amount)
		_nudge("LowerJaw",-up*.084)
		_nudge("UpperLip",up*.013)
		for side in ["L","R"]:
			_nudge(side+"UpperLipA",up*.051)
			_nudge(side+"LowerLipA",up*.077)


	func _process_modification() -> void:
		if not is_instance_valid(rig) or not is_inside_tree():
			return
		_frame = get_skeleton().global_basis.orthonormalized().inverse() * rig.global_basis.orthonormalized()
		_nod("Spine2",Vector3.UP,attention.z)
		_nod("Head",Vector3.UP,attention.x*(1.-lift))
		_nod("Head",Vector3.RIGHT,attention.y*(1.-lift)+.378*lift)
		_smile(maxf(grin,joy*.857))
		if joy > .001:
			var beat := sin(phase * TAU * 2.32)
			_nod("Spine2",Vector3.UP,-.137*joy)
			_nod("Head",Vector3.BACK,.078*joy*beat)
			_aim("RArm","RForeArm",Vector3(-.81,-.069,.494),joy)
			_aim("RForeArm","RHand",Vector3(-.271+.28*beat,.93,.25),joy)
			_aim("RHand","RFingerC1",Vector3(-.188+.38*beat,.933,.25),joy)
			_nod("RHand",Vector3.UP,1.14*joy)
		if lift > .001:
			_nod("Spine2",Vector3.RIGHT,.092*lift)
			_aim("LArm","LForeArm",Vector3(.18,-.39,.87),lift)
			_aim("LForeArm","LHand",Vector3(-.82,.51,.36),lift)
			_aim("LHand","LFingerC1",Vector3(-.8,.33,.42),lift)

var _saved_pose:Dictionary={}


# Called by the camera while character animation is paused. Invalidate the
# modifier's skeleton cache without advancing, replacing or editing any clip.
func portrait(wave:bool,restore:=false,smile:=false)->void:
	if not is_instance_valid(_pose):return
	if _saved_pose.is_empty():
		if restore:return
		_saved_pose={"joy":_pose.joy,"phase":_pose.phase,"aim":_pose.attention,"lift":_pose.lift}
	_pose.joy=.983 if wave else _saved_pose.joy
	_pose.grin=1. if smile and not restore else .0
	_pose.phase=.11 if wave else _saved_pose.phase
	_pose.attention=Vector3.ZERO if not restore else _saved_pose.aim
	_pose.lift=_saved_pose.lift if restore else 0.
	if restore:_saved_pose.clear()
	var skeleton:=_pose.get_skeleton()
	if skeleton and skeleton.get_bone_count()>0:
		skeleton.set_bone_pose_rotation(0,skeleton.get_bone_pose_rotation(0))


# For a seated portrait the hips and legs must stay on the saddle. Turn
# the spine and neck within a comfortable range instead of yawing the root.
func seated_gaze(eye:Vector3,head:Vector3,on:bool)->void:
	if not is_instance_valid(_pose) or _saved_pose.is_empty():return
	var local:=_visual.global_basis.orthonormalized().inverse()*(eye-head).normalized()
	var turn:=clampf(atan2(local.x,local.z),-1.161,1.161)
	var pitch:=clampf(-asin(clampf(local.y,-1.,1.)),-.327,.317)
	_pose.attention=Vector3(turn*.761,pitch,turn*.239) if on else Vector3.ZERO
	var skeleton:=_pose.get_skeleton()
	if skeleton and skeleton.get_bone_count()>0:
		skeleton.set_bone_pose_rotation(0,skeleton.get_bone_pose_rotation(0))


var _player: Node3D
var _visual: Node3D
var _pose: Greeting
var _wave_clock := 1.6
var _delay := 0.
var _pending: Node3D
var _bedroll: Node3D
var _flask: Node3D
var _flask_phase := 0.
var raised := false
var wave_count := 0
var replies := 0


func equip(player: Node3D, rig: Node3D) -> void:
	name = "FieldKit"
	_player = player
	_visual = rig
	player.add_child(self)
	add_to_group("expedition_kit")
	if not is_instance_valid(rig):
		return
	if rig.find_children("*","Skeleton3D",true,false).is_empty():
		rig.model_loaded.connect(_bind,CONNECT_ONE_SHOT)
	else:
		_bind()


static func accessory(key: String) -> Node3D:
	var file := ROOT + key + ".glb"
	if not ResourceLoader.exists(file):
		return null
	var item := (load(file) as PackedScene).instantiate() as Node3D
	Props.coat_joinery(item)
	if key == "tidewatch":
		for mesh: MeshInstance3D in Props.meshes(item):
			if "Phosphor" in mesh.name:
				var mat := StandardMaterial3D.new()
				mat.vertex_color_use_as_albedo = true
				mat.emission_enabled = true
				mat.emission = Color("24b396")
				mat.emission_energy_multiplier = .73
				mesh.material_override = mat
	return item


func _bind() -> void:
	if not is_instance_valid(_visual) or _pose != null:
		return
	var rigs := _visual.find_children("*","Skeleton3D",true,false)
	if rigs.is_empty():
		return
	var s := rigs.front() as Skeleton3D
	_pose = Greeting.new()
	_pose.name = "FieldGesture"
	_pose.rig = _visual
	s.add_child(_pose)
	_fit(s,"LHand","tidewatch",Vector3(-.038,0.,0.),1.05)
	_equip_pack(s)


func _equip_pack(s: Skeleton3D) -> void:
	# Metres in each bag's moving bone frame. The local X axis points down.
	# Read the worn rig directly. During an outfit change the saved choice
	# still points to the previous model until the new rig has loaded.
	var outfit: Node = s
	while outfit != _visual and outfit.scene_file_path.is_empty():
		outfit = outfit.get_parent()
	var anchor := "Bag3"
	var roll := Vector3(-.137, .0, -.088)
	var bottle := Vector3(.029, -.165, -.033)
	var gain := .98
	match outfit.scene_file_path.get_file().get_basename():
		"lets_go_green":
			# The cross-body satchel faces the opposite direction.
			roll = Vector3(.157, .0, .084)
			bottle = Vector3(.096, -.14, .043)
			gain = .73
		"lets_go_chase":
			anchor = "BagA3"
			roll = Vector3(-.112, .0, -.066)
			bottle = Vector3(.035, -.121, -.066)
			gain = .82
		"lets_go_elaine":
			roll = Vector3(-.086, .0, -.062)
			bottle = Vector3(.05, -.163, -.069)
			gain = .85
	if s.find_bone(anchor) < 0:
		return
	_bedroll = _fit(s, anchor, "bedroll", roll, gain)
	_flask = _fit(s, anchor, "canteen", bottle, gain)
	if _bedroll:
		_bedroll.rotation.z = PI*.5
	if _flask:
		_flask.rotation.z = PI*.5


func _fit(s: Skeleton3D, bone: String, key: String, offset: Vector3, gain: float) -> Node3D:
	if s.find_bone(bone) < 0:
		return null
	var gear := accessory(key)
	if gear == null:
		return null
	var anchor := BoneAttachment3D.new()
	anchor.name = "Mount" + key.to_pascal_case()
	s.add_child(anchor)
	anchor.bone_name = bone
	var units := 1.0 / maxf(.0001,s.global_basis.x.length())
	anchor.add_child(gear)
	gear.position = offset * units
	gear.scale = Vector3.ONE * units * gain
	return gear


func _nearest() -> Node3D:
	var closest: Node3D
	var range_sq := 24.*24.
	for slot in Game.companions:
		var buddy = Game.companions.get(slot)
		if not is_instance_valid(buddy) or not buddy.is_inside_tree() or buddy.leaving or buddy.evolving or buddy.piloted:
			continue
		var d := _player.global_position.distance_squared_to(buddy.global_position)
		if d < range_sq:
			closest = buddy
			range_sq = d
	return closest


func pat(buddy:CharacterBody3D)->bool:
	if not is_instance_valid(_pose) or _pose.get_skeleton().get_node_or_null("FieldPat")!=null:return false
	var gesture:=preload("res://scripts/coast/pat.gd").new()
	if gesture.begin(self,buddy):return true
	gesture.free()
	return false

func wave() -> void:
	if is_instance_valid(_pose) and _pose.get_skeleton().has_node("FieldPat"):return
	if _wave_clock < 1.21 or raised or Game.is_busy() or Game.biking or _player.riding_slot() >= 0:
		return
	_wave_clock = 0.
	wave_count += 1
	_pending = _nearest()
	if not _pending:
		for slot in Game.party.size():
			var member = Game.party[slot]
			if member.hp > 0 and not member.egg:
				_pending = await Game.send_out(slot)
				break
	if not is_inside_tree():
		return
	_delay = .292
	if _pending:
		_pending.set_meta("respond_to_wave",Time.get_ticks_msec()+2700)


func _answer() -> void:
	if not is_instance_valid(_pending) or not _pending.is_inside_tree() or Game.is_busy():
		_pending = null
		return
	var to := _player.global_position-_pending.global_position
	to.y = 0.
	if to.length_squared() > 7.29 or _pending.hopping:
		_delay = .09
		if _wave_clock > 2.46:
			_pending = null
		return
	var friend = _pending
	_pending = null
	if friend.leaving or friend.evolving or friend.piloted or not friend.is_in_group("companion"):
		return
	if to.length() > .06:
		friend.facing = to.normalized()
	replies += 1
	Audio.cry(friend.species, friend.global_position,1.07,-8.0)
	friend.react_pet()


func _process(delta: float) -> void:
	_wave_clock += delta
	if is_instance_valid(_pending):
		_delay -= delta
		if _delay <= 0.:
			_answer()
	if not is_instance_valid(_pose) or not is_instance_valid(_visual):
		return
	var busy: bool = Battle.in_battle or not _player.controls_enabled or _player.riding_slot() >= 0 or Game.biking
	var greet := smoothstep(.0,.241,_wave_clock)*(1.-smoothstep(.918,1.286,_wave_clock))
	_pose.joy = 0. if busy else greet
	_pose.lift = move_toward(_pose.lift,float(raised),delta*4.8)
	_pose.phase = _wave_clock
	var aim := Vector3.ZERO
	if not busy and _player.velocity.length_squared() < .2:
		var buddy := _nearest()
		if buddy:
			var dir := _visual.global_basis.orthonormalized().inverse() * (buddy.global_position + Vector3.UP*.58 - _player.global_position-Vector3.UP*1.37)
			if dir.length_squared() < 10.9 and dir.z > -1.1:
				var weight := maxf(greet,.63+.32*sin(_wave_clock*1.9))
				aim = Vector3(clampf(atan2(dir.x,dir.z),-.49,.49),clampf(-dir.y*.41,-.13,.315),0.)*weight
	_pose.attention = _pose.attention.lerp(aim,1.-exp(-5.7*delta))
	if is_instance_valid(_flask):
		_flask_phase += delta*clampf(_player.velocity.length()*3.2,1.2,16.)
		_flask.rotation.y = sin(_flask_phase)*clampf(_player.velocity.length()*.031,.006,.14)
		_flask.rotation.z = PI*.5
