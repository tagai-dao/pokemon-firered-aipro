extends MeshInstance3D
## A depth-tested stream for the existing moving Water Gun projectile.
## Only the spout changes with the pose. The far end is the true projectile
## position, including deflections, misses and impact. No simulation RNG.
const DEEP:=Color("086cba")
const AZURE:=Color("19bffa")
const FOAM:=Color("e5ffff")
var _surface:=ImmediateMesh.new()
var _small:=false
var _rig:Skeleton3D
var _jaw:=-1
var _head:=-1
var _scale:=1.0
var _base:=Vector3.ZERO
var _nose:=Vector3.ZERO
var _forward:=Vector3.FORWARD
var _side:=Vector3.RIGHT
var _high:=Vector3.UP
var _ray:=Vector3.FORWARD
var _wing:=Vector3.UP
var _speed:=.0
var _length:=.0
var _span:=.0
var _radius:=.0
var _start:=.0
var source:=Vector3.ZERO
var tip:=Vector3.ZERO
var source_joint:=""

func bind(actor:Node3D, h:float, aim:Vector3)->void:
	name="PressureJet"
	add_to_group("water_jet")
	top_level=true
	transform=Transform3D.IDENTITY
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	_small=Settings.quality==0 or Settings.mobile_web
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.disable_fog=true
	mat.render_priority=2
	material_override=mat
	mesh=_surface
	_forward=aim.normalized()
	_scale=clampf(h,.52,2.2)
	# Moves attaches the projectile before placing it. Its transform in
	# _ready is still the arena origin. Work from the *caster* instead.
	_base=actor.global_position+Vector3.UP*(h*.58)+_forward*.29
	_nose=_base
	if not actor.has_method("model_nameplate_anchor"):return
	var skin:Node3D=actor.get("_model_visual")
	if not is_instance_valid(skin) or not skin.visible:return
	for bones:Skeleton3D in skin.find_children("*","Skeleton3D",true,false):
		for i in bones.get_bone_count():
			var label:=String(bones.get_bone_name(i)).to_lower().strip_edges()
			label=label.get_slice(" ",label.count(" ")).get_slice("_",0)
			if label in ["jaw","lowerjaw"]:_jaw=i
			if label=="head":_head=i
		if _jaw>=0 or _head>=0:
			_rig=bones
			source_joint=String(bones.get_bone_name(_jaw if _jaw>=0 else _head))
			_nose=_mouth()
			return

func _mouth()->Vector3:
	if not is_instance_valid(_rig) or not _rig.is_inside_tree():return _nose
	var origin:=_rig.to_global(_rig.get_bone_global_pose(_jaw if _jaw>=0 else _head).origin)
	if not origin.is_finite() or origin.distance_to(_base)>_scale*1.13:return _nose
	# Some rigs end at the hinge and some only have a head joint.
	var reach:=.098 if _jaw>=0 else .16
	return origin+(_forward*reach+Vector3.UP*(.009 if _jaw>=0 else -.053))*_scale

func trace(cam:Camera3D,world:Vector3,clock:float,tail:float,shown:bool)->void:
	_surface.clear_surfaces()
	visible=shown and tail<1. and world.is_finite() and not cam.is_position_behind(world)
	if not visible:return
	# Keep the nozzle attached through recoil, but never tow the deflected
	# stream across the arena if the caster dashes or is switched out.
	var mouth:=_mouth()
	var change:=mouth-_nose
	source=_nose+change.limit_length(_scale*.28)
	tip=world
	_ray=world-source
	_length=_ray.length()
	if _length<.025 or cam.is_position_behind(source):return
	var axis:=_ray/_length
	_side=axis.cross(Vector3.UP).normalized()
	if _side.is_zero_approx():_side=cam.global_basis.x
	_high=_side.cross(axis).normalized()
	_wing=axis.cross(cam.global_basis.z).normalized()
	if _wing.is_zero_approx():_wing=cam.global_basis.y
	_start=smoothstep(.0,.98,tail)
	_speed=clock*28.
	_radius=clampf(.035+.047*_scale,.061,.124)*minf(1.,_length*5.)*(1.-tail*.63)
	_span=minf(.118,_length*.026)
	_surface.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps:=12 if _small else 24
	# The clear core refracts to cobalt at the lower lip. Two helical
	# filaments curl in opposite phase outside the core.
	_layer(0,steps,1.12,DEEP,.76)
	_layer(1,steps,.81,AZURE,.94)
	_layer(2,steps,.36,FOAM,.96)
	_layer(3,steps,.16,FOAM,.85)
	if not _small:_layer(4,steps,.137,Color("7dffff"),.92)
	for i in (7 if _small else 17):
		var seed:=fposmod(i*.618034,1.)
		var f:=fposmod(clock*(1.67+seed*.89)+i*.3782,1.)
		if f<_start:continue
		var angle:=float(i)*2.39996
		var out:=_side*cos(angle)+_high*sin(angle)
		var a:=_curve(f)+(out*(1.33+seed*3.6)-Vector3.UP*1.25*f)*sqrt(f)*_radius
		var b:=a-axis*(.037+.123*seed)+Vector3.UP*.014*f
		var span:=_wing*_radius*(.131+.226*seed)
		var tint:=Color(FOAM,sin(f*PI)*.87)
		_quad(b,a,span*.035,span,Color(AZURE,.18),tint)
		_quad(a,a+axis*_radius*.24,span,Vector3.ZERO,tint,Color(FOAM,.37))
	# Round the front with a bright bead at the actual leading point. An
	# elongated core tapers into the stream along the projected velocity.
	var facing:=cam.global_basis.z
	var course:=_wing.cross(facing).normalized()
	if course.dot(axis)<0.:course=-course
	var r:=_radius*(1.32+.105*sin(_speed*1.3))
	_drop(tip,course*r,_wing*r,.0,DEEP,Color("81ebff"))
	_drop(tip+facing*r*.07,course*r*.82,_wing*r*.82,.0,AZURE,FOAM)
	_drop(tip+facing*r*.12+_wing*r*.19,course*r*.63,_wing*r*.38,.0,Color("78ebff"),FOAM)
	if not _small:
		for i in 5:
			var fraction:=fposmod(_speed*.126+float(i)*.6317,1.)
			var sign_y:=-1. if i%2==0 else 1.
			var fluid:=tip-course*(.22+2.27*fraction)*r+_wing*r*sign_y*(.55+1.57*fraction)
			_drop(fluid,course*r*.34,_wing*r*.18,fraction,AZURE,FOAM)
	_surface.surface_end()

func _drop(at:Vector3,x:Vector3,y:Vector3,fade:float,edge:Color,inner:Color)->void:
	var steps:=8 if _small or fade>0. else 16
	var a:=at+x
	for i in steps:
		var phase:=(i+1)*TAU/steps
		var b:=at+x*cos(phase)+y*sin(phase)
		_vertex(a,Color(edge,(1.-fade)*.68))
		_vertex(b,Color(edge,(1.-fade)*.68))
		_vertex(at+x*.31,Color(inner,1.-fade))
		a=b

func _curve(f:float)->Vector3:
	var swell:=sin(f*PI)
	var u:=f*_length*4.37-_speed
	return source+_ray*f+(_high*(_span+_radius*.21*cos(u)) + _side*_radius*.29*sin(u*1.19))*swell

func _layer(layer:int,steps:int,weight:float,tone:Color,alpha:float)->void:
	var prev:=Vector3.ZERO
	var last:=Vector3.ZERO
	var before:=Color.TRANSPARENT
	for k in steps+1:
		var f:=lerpf(_start,1.,float(k)/steps)
		var a:=_length*f*4.24-_speed
		var size:=_radius*(.63+.48*f)*(.88+.084*sin(a)+.091*cos(1.74*a+.16))
		var center:=_curve(f)
		if layer==2:
			center+=_wing*size*(.12+.25*sin(a))
		elif layer>2:
			a+=(0. if layer==3 else PI)
			center+=(_side*cos(a)+_high*sin(a))*size*(1.18+sin(PI*f)*.68)
		var width:=_wing*(size*weight*(.89+.28*cos(a+.5)) if layer>1 else size*weight)
		var col:=Color(tone,alpha*(.75+.23*cos(a*.48) if layer>2 else 1.))
		if k>0:_quad(prev,center,last,width,before,col)
		prev=center
		last=width
		before=col

func _vertex(point:Vector3,tint:Color)->void:
	_surface.surface_set_color(tint)
	_surface.surface_add_vertex(point)

func _quad(a:Vector3,b:Vector3,u:Vector3,v:Vector3,h:Color,t:Color)->void:
	_vertex(a-u,h)
	_vertex(a+u,h)
	_vertex(b+v,t)
	_vertex(a-u,h)
	_vertex(b+v,t)
	_vertex(b-v,t)
