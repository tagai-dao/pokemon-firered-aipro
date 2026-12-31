extends "res://scripts/ui/pokemon_model_preview.gd"
## Local trainer introductions use the field rigs, an actual hand prop and
## their own lens. No changes to the sprites, clips or combat skeletons.
const Kit := preload("res://scripts/coast/field_kit.gd")
const Ball := preload("res://scripts/capture_fx.gd")

class ReadyPose extends Kit.Greeting:
	var opponent:=false
	var reach:=.0
	var carries_gear:=false
	var large_pack:=false
	var orb:Node3D

	func _process_modification()->void:
		if not is_instance_valid(rig) or not is_inside_tree():return
		super()
		var side:=1. if opponent else -1.
		var sign_x:=-side if carries_gear else side
		var hand:="L" if sign_x>0 else "R"
		var other:="R" if sign_x>0 else "L"
		var s:=get_skeleton()
		var a:=_joint(hand+"Hand")
		if a<0:return
		_nod("Spine2",Vector3.UP,-side*.163*reach)
		_nod("Head",Vector3.RIGHT,-.094*reach+.143*sin(phase*3.35))
		_nod("Head",Vector3.UP,side*.139*reach)
		_nod("Head",Vector3.BACK,side*.036)
		_aim(other+"Arm",other+"ForeArm",Vector3(-sign_x*.516,-.75,-.21),.78)
		_aim(other+"ForeArm",other+"Hand",Vector3(sign_x*.282,-.57,.63),.72)
		var elbow:=Vector3(.09,-.9,.28) if carries_gear else Vector3(sign_x*.416,-.82,.431)
		var palm:=Vector3(.272+.454*reach,-.195+.971*reach,.84-.251*reach) if carries_gear else Vector3(sign_x*(.03+.251*reach),-.19+.979*reach,.917-.452*reach)
		if large_pack:
			elbow=Vector3(.146,-.874,.586)
			palm=Vector3(.232+.432*reach,-.163+.898*reach,.957-.241*reach)
		_aim(hand+"Arm",hand+"ForeArm",elbow,.928)
		_aim(hand+"ForeArm",hand+"Hand",palm,.976)
		_aim(hand+"Hand",hand+"FingerC1",Vector3(-sign_x*.62,.353,.82),.969)
		if not is_instance_valid(orb):return
		var wrist:Vector3=s.global_transform*s.get_bone_global_pose(a).origin
		var f:=_joint(hand+"FingerC1")
		var point:Vector3=s.global_transform*s.get_bone_global_pose(f).origin if f>=0 else wrist
		orb.global_position=wrist.lerp(point,.84)+Vector3(-sign_x*.003,.029,.022)
		orb.global_rotation=Vector3(-.205,-sign_x*.22,sign_x*.101*reach)

var opponent:=false
var short_intro:=false
var age:=.0
var _pose: ReadyPose
var _kit: Node
var _actor_key:=""

func _refresh_loaded_model()->void:
	super()
	if not is_instance_valid(_model) or not _model._model_ready:return
	var skeletons:=_model.find_children("*","Skeleton3D",true,false)
	if skeletons.is_empty() or is_instance_valid(_pose):return
	var s:Skeleton3D=skeletons[0]
	_actor_key=_model._motion.get_child(0).scene_file_path.get_file().get_basename().trim_prefix("lets_go_")
	_stage.msaa_3d=Viewport.MSAA_DISABLED if Settings.mobile_web else Viewport.MSAA_2X
	var matte:=ShaderMaterial.new()
	matte.shader=preload("res://shaders/duel_feather.gdshader")
	# Hold the gaze through the brief face-off, including the last held frame.
	# Only this stage owns these actors. Field and party reactions stay live.
	_model.expression.change(0)
	matte.set_shader_parameter("east",opponent)
	matte.set_shader_parameter("lift_midtones",RenderingServer.get_current_rendering_method()=="gl_compatibility")
	_preview.material=matte
	if not opponent:
		_kit=Kit.new()
		_kit.equip(_model.get_parent(),_model)
		_kit.set_process(false)
		_kit.remove_from_group("expedition_kit")
		var watch:=s.get_node_or_null("MountTidewatch")
		if watch and watch.get_child_count():watch.get_child(0).scale*=.63
	_pose=ReadyPose.new()
	_pose.rig=_model
	_pose.opponent=opponent
	# Respect props skinned to the left hand in these imported rigs.
	_pose.carries_gear=opponent and _actor_key in ["hiker","super_nerd"]
	_pose.large_pack=_actor_key=="hiker"
	if s.find_bone("LHand" if opponent and not _pose.carries_gear else "RHand")>=0:
		var orb:Node3D=Ball.make_ball("poke_ball")
		orb.scale=Vector3.ONE*.249
		_stage.add_child(orb)
		_pose.orb=orb
	s.add_child(_pose)
	_key_light.rotation_degrees=Vector3(-26.,38. if opponent else -38.,0.)
	_key_light.light_energy=.872
	_fill_light.rotation_degrees=Vector3(-16.,-45. if opponent else 45.,0.)
	_fill_light.light_energy=.418
	_rim_light.light_color=Color("a3f9ff") if opponent else Color("ffcb82")
	_rim_light.rotation_degrees=Vector3(-22.,-132. if opponent else 132.,0.)
	_rim_light.light_energy=1.41
	_fit_camera()

func _process(delta:float)->void:
	age+=delta
	var a:=age*(1.41 if short_intro else 1.)
	var sign_x:=-1. if opponent else 1.
	var begin:=.17 if opponent else .085
	var into:=smoothstep(begin,begin+.61,a)
	pose_facing=Vector3(sign_x*(.085+.615*into-.104*smoothstep(.8,1.5,a)),0,1)
	if is_instance_valid(_pose):
		_pose.phase=a
		_pose.reach=into+.072*sin((a-.341)*5.2)*into
	super(delta)
	_fit_camera()

func _fit_camera()->void:
	if not is_instance_valid(_stage) or not is_instance_valid(_model):return
	var camera:=_stage.get_node_or_null("PreviewCamera") as Camera3D
	if not camera:return
	var aspect:=float(_stage.size.x)/maxf(1.,_stage.size.y)
	var push:=smoothstep(.03,1.48,age*(1.42 if short_intro else 1.))
	var span:=maxf(.86-.116*push,.525/maxf(aspect,.4))
	var high:=1.092
	if _actor_key in ["psychic","hiker","swimmer_male","blue","trace","youngster"]:high=1.044
	if _actor_key=="bug_catcher":high=.995
	var target:=Vector3(.014 if opponent else -.014,high-span*.5,0)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=span
	camera.look_at_from_position(target+Vector3(0,.12-.35*push,5.),target)
