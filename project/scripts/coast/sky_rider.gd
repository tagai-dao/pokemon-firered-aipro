extends Node3D
## Adapt the project's existing, textured companion rig to a prone flight
## pose. MountRig retains heading, bank, speed, bob, movement and collision.
## All modifications live on this particular instance of the skeleton.
const Model:=preload("res://scripts/aipro_model_visual.gd")
const MEASURE:=2.511
const WAIST:="waist_66"
const TAIL:=["tail_01_50","tail_02_49","tail_03_48","tail_04_47","tail_05_46","tail_06_45"]
const LEFT:=["left_wing_01_37","left_wing_02_36","left_wing_03_35","left_wing_04_34","left_wing_05_33"]
const RIGHT:=["right_wing_01_42","right_wing_02_41","right_wing_03_40","right_wing_04_39","right_wing_05_38"]
const NECK:="neck_18"
const HEAD:="head_17"
var model:Node3D
var sk:Skeleton3D
var seat:Node3D
var idx:Dictionary={}
var base:Dictionary={}
var _basis:=Basis.IDENTITY
var _frame:=Transform3D.IDENTITY
var _wings:Array=[]
var _tail:Array=[]
var _feet:Array=[]
var _arms:Array=[]
var _feelers:Array=[]
var _init_done:=false
var _phase:=Vector4.ZERO
var _prior_pose:=-1
var _photo:=false


func fit(shiny:bool)->bool:
	if not ResourceLoader.exists("res://assets/aipro_3d/kanto/149.glb"):return false
	var carrier:=Sprite3D.new()
	carrier.name="Flight"
	add_child(carrier)
	model=Model.attach(carrier,"Dragonite",MEASURE,shiny)
	if not model or not model._model_ready:return false
	var skeletons:=model.find_children("*","Skeleton3D",true,false)
	if skeletons.is_empty():return false
	sk=skeletons[0]
	var clip:AnimationPlayer=model._animation
	if not clip or not clip.has_animation("Idle"):return false
	model.set_enabled(true)
	if model._contact_shadow:model._contact_shadow.hide()
	clip.play("Idle")
	clip.seek(.18,true)
	clip.pause()
	for part:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		part.extra_cull_margin=3.8
	for i in sk.get_bone_count():idx[sk.get_bone_name(i)]=i
	for key in TAIL+LEFT+RIGHT+[WAIST,HEAD,NECK]:
		if not idx.has(key):return false
	var center:Vector3=to_local(sk.to_global(sk.get_bone_global_pose(idx[WAIST]).origin))
	model.position=Vector3(0.,.956,-.043)-center
	_frame=global_transform.affine_inverse()*sk.global_transform
	_basis=_frame.basis.orthonormalized()
	_twist(idx[WAIST],Vector3.RIGHT,1.157)
	_twist(idx[NECK],Vector3.RIGHT,-.46)
	_twist(idx[HEAD],Vector3.RIGHT,-.726)
	for key in TAIL:_tail.append(idx[key])
	for names in [LEFT,RIGHT]:
		var ids:=[]
		for part in names:ids.append(idx[part])
		var root:int=ids[0]
		sk.set_bone_pose_scale(root,sk.get_bone_pose_scale(root)*1.251)
		_wings.append(ids)
	for side in ["left_","right_"]:
		_feet.append([_find(side+"leg_01_"),_find(side+"leg_02_"),_find(side+"foot_"),_find(side+"toe_")])
		_arms.append([_find(side+"arm_01_"),_find(side+"arm_02_"),_find(side+"hand_")])
		_feelers.append([_find(side+"feeler_01_"),_find(side+"feeler_02_")])
	for items in _feet+_arms+_feelers:
		if -1 in items:return false
	# Keep the knees relaxed under the body. Toes trail behind in the wind.
	for i in 2:
		var flip:=1. if i==0 else -1.
		var foot:Array=_feet[i]
		_aim(foot[0],foot[1],Vector3(flip*.084,-.553,-.825))
		_aim(foot[1],foot[2],Vector3(flip*.097,-.342,-.935))
		_twist(foot[2],Vector3.RIGHT,1.178)
		var arm:Array=_arms[i]
		_aim(arm[0],arm[1],Vector3(.635*flip,-.478,-.677))
		_aim(arm[1],arm[2],Vector3(.223*flip,-.631,-.798))
	for key in _tail+_wings[0]+_wings[1]+_feelers[0]+_feelers[1]+[idx[NECK],idx[HEAD]]:
		base[key]=sk.get_bone_pose_rotation(key)
	seat=Node3D.new()
	seat.name="RiderSeat"
	add_child(seat)
	seat.position=Vector3(0.,1.535,-.264)
	_init_done=true
	fly(.0,.0,.0,.0)
	return true


func _find(prefix:String)->int:
	for key:String in idx:
		if key.begins_with(prefix):return int(idx[key])
	return -1


func point(j:int)->Vector3:
	return _frame*sk.get_bone_global_pose(j).origin


# Only change local rotation. Decomposing a matrix in global space on
# each frame feeds round-off back into the animated segment scales.
func _turn(j:int,delta:Quaternion)->void:
	var local:=sk.get_bone_global_pose(j).basis.orthonormalized().get_rotation_quaternion()
	var arc:=local.inverse()*delta*local
	sk.set_bone_pose_rotation(j,(sk.get_bone_pose_rotation(j)*arc).normalized())


func _twist(j:int,axis:Vector3,radians:float)->void:
	_turn(j,Quaternion((_basis.inverse()*axis).normalized(),radians))


func _aim(a:int,b:int,dir:Vector3)->void:
	var now:=sk.get_bone_global_pose(a)
	var segment:=(sk.get_bone_global_pose(b).origin-now.origin).normalized()
	var goal:=(_basis.inverse()*dir).normalized()
	_turn(a,Quaternion(segment,goal))


func fly(time:float,beat:float,glide:float,bank:float)->void:
	if not _init_done:return
	_phase=Vector4(time,beat,glide,bank)
	for j:int in base:sk.set_bone_pose_rotation(j,base[j])
	var weight:=1.-.931*glide
	# Primaries lag the shoulder. The outer two joints fold on the return
	# stroke and fan out on the downstroke. Bank lifts the outside shoulder.
	for i in 2:
		var sign_x:=1. if i==0 else -1.
		var wing:Array=_wings[i]
		for k in 4:
			var lag:=float(k)*.288
			var wave:=sin(beat-lag)*weight
			var bend:=.5+.5*cos(beat-lag)
			var rise:float=[.211,.294,-.167,-.458][k]+wave*(.721+.041*k)
			var sweep:float=[-.111,-.112,-.346,-.491][k]-.279*weight*bend
			rise+=sign_x*bank*.393+.051*glide
			_aim(wing[k],wing[k+1],Vector3(cos(rise)*sign_x,sin(rise),sweep))
		for j in 2:
			_twist(_feelers[i][j],Vector3.RIGHT,-.232+.094*sin(time*4.27+j*1.12+i))
	for k in 5:
		var wave:=time*2.417-float(k)*.628
		var pitch:float=[-.296,-.137,.012,.14,.22][k]+sin(wave)*(.036+k*.024)
		var across:=bank*(.357+k*.194)+sin(wave+.84)*(.054+k*.041)
		_aim(_tail[k],_tail[k+1],Vector3(across,pitch,-1.))
	_twist(idx[NECK],Vector3.RIGHT,.022*sin(beat+.242)*weight)
	_twist(idx[HEAD],Vector3.BACK,-bank*.557)
	_twist(idx[HEAD],Vector3.UP,-bank*.414+.043*sin(time*1.539))

# Hold the wings clear of the trainer during a photograph, and return
# exactly to this instance's prior beat without advancing world time.
func frame(eye:Vector3,look:bool)->void:
	var original:=_phase
	if not _photo:_prior_pose=model.expression.pose
	_photo=true
	model.expression.change(0)
	fly(original.x,4.079,.454,original.w)
	_phase=original
	if look:
		var local:Vector3=to_local(eye)-point(idx[HEAD])
		var angle:=clampf(atan2(local.x,local.z),-.672,.672)
		_twist(idx[NECK],Vector3.UP,angle*.37)
		_twist(idx[HEAD],Vector3.UP,angle*.63)
		_twist(idx[HEAD],Vector3.RIGHT,-clampf(local.y*.039,-.13,.17))


func resume()->void:
	fly(_phase.x,_phase.y,_phase.z,_phase.w)
	model.expression.change(_prior_pose)
	_photo=false
