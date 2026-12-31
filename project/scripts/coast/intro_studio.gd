extends SubViewportContainer
## One physical set for the original prologue. Dialogue timing, text, input,
## name entry and skipping remain owned by the front end.
const Actor:=preload("res://scripts/aipro_model_visual.gd")
const Gesture:=preload("res://scripts/coast/field_kit.gd").Greeting
const Effects:=preload("res://scripts/coast/combat_effects.gd")
const Ball:=preload("res://scripts/capture_fx.gd")
const Study:=preload("res://shaders/coast_study.gdshader")
const GALLERY:="res://assets/coast/gallery.glb"
const FOLIO:="res://assets/coast/folio.png"
const CAST:=["lets_go_oak","lets_go_blue","Nidorino"]
const SCALE:=[1.8,1.53,.759]
const SPOT:=[Vector3(0.,.015,0.),Vector3(.943,.015,.15),Vector3(-.852,.015,.457)]

class Speaker extends Gesture:
	var saying:=.0
	var present:=.0
	var study:=.0
	var time:=.0
	func _process_modification()->void:
		super._process_modification()
		if not is_instance_valid(rig) or not is_inside_tree():return
		var stress:=(.53+.32*cos(time*21.2)+.15*cos(time*34.2))*saying
		_nod("LowerJaw",Vector3.RIGHT,.111*stress)
		_nod("Head",Vector3.RIGHT,.025*sin(3.75*time)*saying+.031*stress)
		_nod("Head",Vector3.BACK,.037*sin(2.16*time))
		if present>.002:
			_aim("RArm","RForeArm",Vector3(-.326,-.69,.506),present)
			_aim("RForeArm","RHand",Vector3(-.597,.143+.156*sin(time*3.36),.67),present)
		if study>.002:
			_aim("LArm","LForeArm",Vector3(.167,-.765,.434),study)
			_aim("LForeArm","LHand",Vector3(-.575,.809,.316),study)

var view:SubViewport
var lens:Camera3D
var stage:Node3D
var host:Control
var bodies:Array[Node3D]=[]
var rigs:Array[Node3D]=[]
var acting:Array[Speaker]=[]
var _back:Node3D
var _ball:Node3D
var _sparks:Effects
var _start:=Vector3.ZERO
var _time:=0.
var _scene:="welcome"
var _age:=0.
var _opening:=0.
var _launched:=false
var _ready_for_play:=false
var _exit:=false

func setup(source:Control)->bool:
	if DisplayServer.get_name()=="headless" or not ResourceLoader.exists(GALLERY):return false
	host=source
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stretch=true
	view=SubViewport.new()
	view.own_world_3d=true
	view.msaa_3d=Viewport.MSAA_DISABLED if Settings.mobile_web else Viewport.MSAA_2X
	view.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	add_child(view)
	lens=Camera3D.new()
	lens.near=.051
	lens.far=39.
	lens.fov=30.4
	view.add_child(lens)
	_environment()
	if not _room():return false
	stage=Node3D.new()
	stage.position=Vector3(.45,.016,-.67)
	view.add_child(stage)
	for i in CAST.size():
		var body:=Node3D.new()
		body.name=CAST[i]
		body.position=SPOT[i]-Vector3.UP*.018
		stage.add_child(body)
		var sprite:=Sprite3D.new()
		body.add_child(sprite)
		var rig:Node3D=Actor.attach(sprite,CAST[i],SCALE[i],false,true)
		if not is_instance_valid(rig) or not rig._model_ready:return false
		rig._motion.in_portrait=true
		rig.set_enabled(true)
		rig.pose(Vector3.BACK,&"Idle",1.)
		rigs.append(rig)
		bodies.append(body)
		if i==2:continue
		var sk:=rig.find_children("*","Skeleton3D",true,false)
		if sk.is_empty():return false
		var speaker:=Speaker.new()
		speaker.rig=rig
		sk[0].add_child(speaker)
		acting.append(speaker)
	_ready_for_play=true
	_process(.0)
	return true

func _sun(rot:Vector3,energy:float,tone:Color)->void:
	var sun:=DirectionalLight3D.new()
	sun.rotation_degrees=rot
	sun.light_energy=energy
	sun.light_color=tone
	view.add_child(sun)

func _environment()->void:
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("ffe0ad")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("fff6ed")
	env.ambient_light_energy=.41
	lens.environment=env
	if not OS.has_feature("web") and Settings.quality>0 and RenderingServer.get_current_rendering_method()!="gl_compatibility":
		var soft:=CameraAttributesPractical.new()
		soft.dof_blur_far_enabled=true
		soft.dof_blur_far_distance=4.6
		soft.dof_blur_far_transition=3.1
		soft.dof_blur_amount=.16
		lens.attributes=soft
	_sun(Vector3(-36,36,-10),.796,Color("ffe9ce"))
	_sun(Vector3(-19,-47,8),.264,Color("cee8ff"))
	_sun(Vector3(-24,-137,3),.832,Color("a5fff3"))

func _room()->bool:
	var room:=load(GALLERY) as PackedScene
	if room==null:return false
	_back=room.instantiate()
	view.add_child(_back)
	for mesh:MeshInstance3D in _back.find_children("*","MeshInstance3D",true,false):
		var key:=String(mesh.name)
		if key.begins_with("Rafters") or key.begins_with("Antiquarium"):
			mesh.hide()
			continue
		var material:=ShaderMaterial.new()
		material.shader=Study
		material.set_shader_parameter("hall",true)
		material.set_shader_parameter("guide",Vector3(0,1,0))
		material.set_shader_parameter("fabric",Color("b8c8c5"))
		material.set_shader_parameter("warmth",.873)
		if key.begins_with("Illustrations") or key.begins_with("Engravings"):
			material.set_shader_parameter("folio",true)
			if ResourceLoader.exists(FOLIO):material.set_shader_parameter("pages",load(FOLIO))
		if key.begins_with("Boards"):
			material.set_shader_parameter("floorboards",true)
			material.set_shader_parameter("limestone",true)
		if key.begins_with("Pendants"):material.set_shader_parameter("incandescent",true)
		mesh.material_override=material
	return true

func compose(next:String)->void:
	_scene=next
	_age=0.

func _hand()->Vector3:
	var sk:=acting[0].get_skeleton()
	var joint:=sk.find_bone("RHand")
	if joint<0:return stage.to_global(Vector3(-.38,1.15,.36))
	return sk.to_global(sk.get_bone_global_pose(joint).origin)

func release()->void:
	compose("release")
	_launched=true
	_ball=Ball.make_ball("poke_ball")
	_ball.scale=Vector3.ONE*.464
	stage.add_child(_ball)
	_start=_hand()+Vector3(-.079,.075,.055)
	_ball.global_position=_start
	_sparks=Effects.new()
	stage.add_child(_sparks)
	_sparks.launch(bodies[2].global_position,"Nidorino",_ball)

func flight(t:float)->void:
	if not is_instance_valid(_ball):return
	var landing:=bodies[2].global_position+Vector3.UP*.17
	_ball.global_position=_start.lerp(landing,t)+Vector3.UP*sin(PI*t)*.493
	_ball.rotation=Vector3(t*5.45,-.38,0.)

func emerge()->void:
	compose("arrival")
	if is_instance_valid(_ball):
		_ball.hide()
		_ball.queue_free()
	if is_instance_valid(_sparks):_sparks.blossom(bodies[2].global_position)

func finish()->void:
	_exit=true
	_age=.0

func _process(delta:float)->void:
	if not _ready_for_play or not is_instance_valid(host):return
	_time+=delta
	_age+=delta
	var fade:=1.-exp(-delta*8.32)
	if _exit:
		modulate.a=1.-smoothstep(0.,.59,_age)
	var dialogue:bool=host._box.visible
	var saying:bool=dialogue and not host._box.line_complete()
	var rival:=_scene=="rival"
	var cast:=_scene in ["arrival","release"]
	var warm:=_scene=="welcome"
	var ending:=_scene=="center"
	var professor:=acting[0]
	var second:=acting[1]
	professor.time=_time
	second.time=_time
	professor.phase=_time*.76
	professor.joy=smoothstep(.14,.576,_time)*(1.-smoothstep(1.28,1.89,_time)) if warm else .0
	professor.saying=lerpf(professor.saying,1. if saying else .0,fade)
	var note:bool=warm and host._box.current_line()==1
	professor.study=lerpf(professor.study,.74 if note else 0.,fade)
	professor.present=lerpf(professor.present,.924 if (cast or warm and host._box.current_line()>=2 or ending) else .0,fade)
	professor.grin=.21+.045*cos(_time*2.6)
	professor.attention=professor.attention.lerp(Vector3(.35 if rival else (-.263 if cast else .03),.18 if cast else -.042,.116 if rival else .0),fade)
	second.phase=_age*.67
	second.joy=smoothstep(.478,.806,_age)*(1.-smoothstep(1.36,1.76,_age)) if rival else 0.
	second.attention=Vector3(-.245*(1.-smoothstep(.2,.73,_age)),.017,.0)
	second.grin=.46
	var walk:float=clampf(_age/.598,.0,1.)
	bodies[1].visible=rival or host._blue.modulate.a>.19
	bodies[1].position.x=SPOT[1].x+(1.-walk)*1.66 if rival else SPOT[1].x+smoothstep(.0,.451,_age)*1.22
	bodies[1].rotation.y=lerpf(-1.08,-.338,smoothstep(.24,.63,_age)) if rival else 1.
	bodies[0].rotation.y=lerpf(bodies[0].rotation.y,.32 if rival else (-.31 if _launched else .015),fade)
	bodies[2].rotation.y=.58+.082*sin(_time*1.32)
	bodies[2].visible=host._mon_out and host._mon.modulate.a>.025
	if bodies[2].visible:
		var jump:=sin(PI*smoothstep(.0,.5,_opening))
		_opening+=delta
		bodies[2].scale=Vector3.ONE*maxf(.02,host._mon.scale.x*host._mon.modulate.a)
		bodies[2].position.y=.015+jump*.172
	rigs[0].pose(Vector3.BACK,&"Idle",delta)
	if bodies[1].visible:rigs[1].pose(Vector3.BACK,&"Walk" if rival and walk<.986 else &"Idle",delta)
	if bodies[2].visible:rigs[2].pose(Vector3.BACK,&"Idle",delta)
	_direct(delta)

func _direct(delta:float)->void:
	# Framing leaves space on the left for the existing name and trainer
	# panels and below the eyes for the original dialogue system.
	var aim:=Vector3(-.117,1.319,.0)
	var radius:=2.17+.184*exp(-_time)
	var yaw:=-.123+.086*smoothstep(.0,4.,_time)
	var pitch:=.083
	match _scene:
		"arrival","release":
			aim=Vector3(-.454,.938,.117)
			radius=3.91
			yaw=.223
			pitch=.196
		"side":
			aim=Vector3(-1.128,.631 if host._box.visible else .843,.022)
			radius=5.168 if host._box.visible else 4.389
			yaw=.084
			pitch=.119
		"rival":
			aim=Vector3(.079,1.103,.032)
			radius=3.29
			yaw=.217
			pitch=.097
		"center":
			aim=Vector3(-.421,.636,.156)
			radius=5.008
			yaw=-.147
			pitch=.105
	if _exit:radius+=.705*smoothstep(.0,.63,_age)
	var gain:=1.-exp(-delta*(9.75 if _scene=="release" else 6.25))
	var at:=stage.to_global(aim)
	var eye:=at+Vector3(0,sin(pitch),cos(pitch)).rotated(Vector3.UP,yaw)*radius
	if delta<=0.:
		lens.look_at_from_position(eye,at)
	else:
		var target:=Transform3D(Basis.looking_at(at-eye,Vector3.UP),eye)
		lens.global_transform=lens.global_transform.interpolate_with(target,gain)
	if lens.attributes:lens.attributes.dof_blur_far_distance=radius+.38
