extends MeshInstance3D
## Ribbons in world space. One draw for the whole arena, no collision,
## gameplay timers or random numbers from the battle simulation.
const Data := preload("res://scripts/dex.gd")
const GLINT := Color("fff4c2")
const PEARL := Color("eafffd")
const COLORS := {
	"water":"29c7ff", "ice":"85f0fe", "fire":"ff6b35", "fighting":"f9875b",
	"electric":"ffd73f", "grass":"8ee752", "bug":"a7de69", "ground":"df9b56",
	"poison":"c282ff", "psychic":"ff83c4", "ghost":"a58df7", "fairy":"ffbdcd",
	"dragon":"8e97ff", "steel":"b2d4ee", "normal":"ffce87", "rock":"c6a473",
	"flying":"9ddaff", "dark":"947cca"
}
var arena := false
var _events: Array[Dictionary] = []
var _ribbons := ImmediateMesh.new()
var _eye := Vector3.BACK
var _right := Vector3.RIGHT
var _up := Vector3.UP
var _light: OmniLight3D
var _budget := false
var _begun := false

func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mesh = _ribbons
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.disable_fog = true
	mat.render_priority = 3
	material_override = mat
	_budget = Settings.quality == 0 or Settings.mobile_web
	if not _budget:
		_light = OmniLight3D.new()
		_light.visible = false
		_light.shadow_enabled = false
		_light.omni_range = 2.95
		_light.light_specular = .34
		add_child(_light)
	if arena:
		Moves.move_used.connect(_gather)
		Moves.move_released.connect(_release)
		Moves.hit_landed.connect(_land)
	add_to_group("encounter_sparks")
	set_process(false)

func _queue(kind: String, at: Vector3, element: String, length: float, power: float, heading := Vector3.FORWARD, actor: Node3D = null) -> void:
	if not at.is_finite() or length <= 0. or is_queued_for_deletion():return
	# Multi-hit moves can issue a cluster in the same physics tick.
	if _events.size() >= (5 if _budget else 10):_events.pop_front()
	var hue := Color(COLORS.get(element,"70dfd0"))
	_events.append({"kind":kind,"at":at,"type":element,"age":0.0,"life":length,
			"tone":hue, "axis":heading, "power":power, "actor":actor})
	set_process(true)

func launch(to: Vector3, species: String, orb: Node3D) -> void:
	var tags: Array = Data.species(species).get("types",[]) if not species.is_empty() else []
	var element := str(tags[0]) if not tags.is_empty() else "aqua"
	_queue("summon", to + Vector3.UP * .038, element, 2.2, 1., Vector3.UP, orb)

func blossom(to: Vector3) -> void:
	for i in range(_events.size() - 1, -1, -1):
		var e := _events[i]
		if e.kind == "summon" and e.at.distance_to(to) < .25:
			_events.remove_at(i)
			_queue("bloom", to + Vector3.UP * .035, e.type, .79, 1.)
			return

func _fighter(body: Node) -> bool:
	if not is_instance_valid(body) or not body.is_inside_tree() or not Battle.in_battle or Battle._ending or Battle._arena != get_parent():return false
	return body == Battle.wild or body == Battle.partner or Battle.allies.has(body) or Battle.extra_foes.has(body) or Battle.guest_allies.has(body)

func _center(actor: Node3D) -> Vector3:
	var base := actor.global_position
	var top: Vector3 = actor.model_nameplate_anchor() if actor.has_method("model_nameplate_anchor") else base + Vector3.UP
	return base.lerp(top,.45)

func _heading(actor: Node3D) -> Vector3:
	var face: Vector3 = actor.facing
	return face.normalized() if face.length_squared() > .001 else Vector3.FORWARD

func _gather(user: Node, mv: Dictionary) -> void:
	if not _fighter(user):return
	var delay := Data.prepare_time(mv) / maxf(.1, float(user.speed_factor()))
	if delay < .14:return
	_queue("charge",_center(user),mv.get("type","normal"),minf(3., delay),.78,_heading(user),user)
	_events.back()["move"] = str(mv.get("id",""))

func _release(user: Node, mv: Dictionary) -> void:
	if not _fighter(user):return
	var cat := String(mv.get("category","status"))
	var effect := "slash" if cat == "physical" else ("ripple" if cat == "status" else "pulse")
	_queue(effect,_center(user),mv.get("type","normal"),.38 if cat != "status" else .62,.8,_heading(user),user)

func _land(user: Node, target: Node, info: Dictionary) -> void:
	if not _fighter(user) or not _fighter(target) or int(info.get("damage",0)) <= 0:return
	var mv := Data.move(str(info.get("move","")))
	var accent := 1.27 if info.get("crit",false) or float(info.get("eff",1.)) > 1. else .92
	var h := _center(user).direction_to(_center(target))
	if h.length_squared() < .01:h = _heading(user)
	var pos := _center(target)
	var scale := clampf(pos.distance_to(target.global_position) * .58 + .68, .75, 1.38)
	_queue("spray",pos - h * scale * .20,mv.get("type","normal"),.52,accent * scale,h)
	_events.back()["floor"] = Vector3(pos.x, target.ground_y() + .04 if target.has_method("ground_y") else target.global_position.y + .04, pos.z)

func _process(delta: float) -> void:
	if arena and (not Battle.in_battle or Battle._arena != get_parent()):
		queue_free()
		return
	if Battle.in_battle and Battle._battle_paused:return
	_ribbons.clear_surfaces()
	_begun = false
	var cam := get_viewport().get_camera_3d()
	if cam:
		_eye = cam.global_basis.z
		_right = cam.global_basis.x
		_up = cam.global_basis.y
	if _light:
		_light.visible = false
		_light.light_energy = .0
	for i in range(_events.size() - 1,-1,-1):
		var e := _events[i]
		e.age += delta
		if e.age >= e.life or not _valid(e):
			_events.remove_at(i)
			continue
		if not cam:continue
		var t := clampf(e.age/e.life,0.,1.)
		match e.kind:
			"summon": _summon(e, minf(1., e.age / .43))
			"bloom": _bloom(e,t)
			"charge": _charge(e,t)
			"slash", "pulse", "ripple": _cast(e,t)
			"spray": _impact(e,t)
	if _begun:_ribbons.surface_end()
	if _events.is_empty():
		set_process(false)
		if not arena:queue_free()

func _valid(e: Dictionary) -> bool:
	if e.kind in ["spray","bloom"]:return true
	if not is_instance_valid(e.actor) or not e.actor.is_inside_tree():return false
	if e.kind == "charge" and e.age > .05 and e.actor.combat.prepare_id != e.move:return false
	if e.kind != "summon" and not _fighter(e.actor):return false
	return true

func _lamp(at:Vector3, tone:Color, intensity:float) -> void:
	if not _light or intensity <= _light.light_energy:return
	_light.light_color = tone
	_light.light_energy = intensity
	_light.global_position = at
	_light.visible = true

func _point(p:Vector3, c:Color) -> void:
	if not _begun:
		_begun = true
		_ribbons.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_ribbons.surface_set_color(c)
	_ribbons.surface_add_vertex(p)

func _strip(a:Vector3, b:Vector3, left:Vector3, right:Vector3, ca:Color, cb:Color) -> void:
	_point(a-left,ca)
	_point(a+left,ca)
	_point(b+right,cb)
	_point(a-left,ca)
	_point(b+right,cb)
	_point(b-right,cb)

func _comet(a:Vector3,b:Vector3,w:float,col:Color,alpha:float) -> void:
	var axis := (b-a).cross(_eye)
	if axis.length_squared() < .000002:return
	var dir := axis.normalized()*w
	_strip(a,b,dir * .045,dir,Color(col,.025),Color(col,alpha))

func _star(at:Vector3, r:float, col:Color, alpha:float, skew:=.54) -> void:
	var v := _up*r
	var u := _right*r*skew
	var edge := Color(col,.12*alpha)
	var middle := Color(col.lerp(PEARL,.55),alpha)
	_strip(at-v,at,u*.001,u*.29,edge,middle)
	_strip(at,at+v,u*.29,u*.001,middle,edge)
	if not _budget:
		_strip(at-u,at,v*.001,v*.096,edge,middle)
		_strip(at,at+u,v*.096,v*.001,middle,edge)

# A tapered arc in any plane. Rise offsets its end along the normal to
# give a helix. Compute both ends in the same basis so segments meet.
func _arc(pos:Vector3,u:Vector3,v:Vector3,r:float,start:float,sweep:float,width:float,col:Color,opacity:float,rise:=Vector3.ZERO,band:=Vector3.ZERO) -> void:
	if r < .01 or opacity < .025:return
	var count := clampi(ceili(absf(sweep)*(2.8 if _budget else 4.7)),5,34)
	var prev := Vector3.ZERO
	var side := Vector3.ZERO
	var before := Color.TRANSPARENT
	for j in range(count+1):
		var f := float(j)/count
		var theta := start + sweep*f
		var axis := u*cos(theta)+v*sin(theta)
		var edge := sin(f*PI)
		var at := pos + axis*r + rise*f
		var lip := (band if band != Vector3.ZERO else axis)*width*edge
		var tone := Color(col.lerp(PEARL, .37*f), opacity*(.19+.81*edge))
		if j > 0:_strip(prev,at,side,lip,before,tone)
		prev=at
		side=lip
		before=tone

func _summon(e:Dictionary,t:float) -> void:
	var at:Vector3 = e.at
	var tone:Color = e.tone
	var orb:Vector3 = e.actor.global_position
	var ramp := smoothstep(.0,.24,t)
	var phase:float = e.age * 6.4
	var rad := .46+.338*(1.-t*t)
	var entry := e.get("path",[]) as Array
	if entry.is_empty() or Vector3(entry.back()).distance_squared_to(orb) > .0008:
		entry.append(orb)
	if entry.size() > 8:entry.pop_front()
	e.path=entry
	for i in range(1,entry.size()):
		var f := float(i)/entry.size()
		var a:Vector3 = entry[i-1]
		var b:Vector3 = entry[i]
		_strip(a,b,_up*.068*f,_up*.076*f,Color(tone,f*f*.55),Color(PEARL,.72*f*f))
	for j in 3:
		var turn := phase+j*TAU/3.
		_arc(at,Vector3.RIGHT,Vector3.BACK,rad,turn,1.93,.031,tone,ramp*.95)
		var end := at+Vector3(cos(turn+1.9),0,sin(turn+1.9))*rad
		_star(end+Vector3.UP*.041,.093,GLINT,ramp)
	if not _budget:
		_arc(at,Vector3.RIGHT,Vector3.BACK,rad*.84,-phase,5.83,.009,PEARL,.91*ramp)
		for j in 9:
			var f := fposmod(t*.78+j*.441,1.)
			var a := j*2.39996 + phase*.4
			var axis := Vector3(cos(a),0,sin(a))
			_star(at + axis*rad*(.42+.72*f)+Vector3.UP*f*.9,.09*sin(PI*f),tone,ramp)
	_lamp(at+Vector3.UP*.54,tone,ramp*(.25+.72*t))

func _bloom(e:Dictionary,t:float) -> void:
	var at:Vector3 = e.at
	var col:Color = e.tone
	var ease_out := 1.-pow(1.-t,3.)
	var fall := 1.-smoothstep(.18,.96,t)
	for j in 2:
		var a := PI * j + ease_out*4.
		var rad := .26+(.44+j*.105)*ease_out
		var height := .96+ease_out*.67
		var origin := at+Vector3.UP*t*t*.61
		_arc(origin,Vector3.RIGHT,Vector3.BACK,rad,a,3.98,.055,col,fall*.81,Vector3.UP*height,Vector3.UP)
		if not _budget:
			_arc(origin+Vector3.UP*.078,Vector3.RIGHT,Vector3.BACK,rad,a,3.98,.012,GLINT,fall,Vector3.UP*height,Vector3.UP)
	_arc(at,Vector3.RIGHT,Vector3.BACK,.32+.88*ease_out,t*4.,TAU,.044*fall+.007,PEARL,fall)
	for i in (9 if _budget else 19):
		var theta := float(i)*2.39996+.55*ease_out
		var f := fposmod(i*.47,.97)
		var axis := Vector3(cos(theta),0,sin(theta))
		var p := at+axis*((.39+f*.55)*ease_out)+Vector3.UP*(.31+ease_out*(1.91-.9*f)-t*t*.46)
		_star(p,.047+.084*f,col if i%3 else GLINT,fall, .66)
	_lamp(at+Vector3.UP*.84+_eye*.62,col,1.04*fall)

func _charge(e:Dictionary,t:float) -> void:
	var center := _center(e.actor)
	var axis := _heading(e.actor)
	var col:Color=e.tone
	var size := clampf(center.distance_to(e.actor.global_position), .4,1.5)
	var hot := center + axis*size*.63
	for j in (5 if _budget else 9):
		var a := j*2.39996+1.7*t
		var d := _up*sin(a)+_right*cos(a)
		var f := fposmod(t*1.57+j*.37,1.)
		var p := hot + (d*.83+axis*.42)*size*(1.1-f)
		_comet(p,p-d*.112,.013,col,sin(f*PI))
		_star(p,.096*size,col,sin(f*PI))
	_lamp(hot+_eye*.4,col,.5*t)

func _cast(e:Dictionary,t:float) -> void:
	var center := _center(e.actor)
	var col:Color = e.tone
	var forwards:Vector3 = e.axis
	var reach := clampf(center.distance_to(e.actor.global_position),.43,1.27)
	var transverse := forwards.cross(Vector3.UP).normalized()
	if transverse.length_squared()<.1:transverse = _right
	var arc := 1.-pow(1.-t,2.)
	var fade := 1.-smoothstep(.19,1.,t)
	if e.kind=="slash":
		for j in (1 if _budget else 3):
			var sweep := Vector3.UP.rotated(forwards,.76)
			var origin := center+(j-1)*.135*transverse
			_arc(origin,forwards,sweep,reach*(1.19+j*.13),-1.84+1.57*arc-j*.17,1.86,.025 if j!=1 else .043,col,fade*.82)
		_lamp(center+forwards*reach,col,.61*fade)
	elif e.kind=="pulse":
		var muzzle := center+forwards*reach*(.65+.88*arc)
		var up := transverse.cross(forwards).normalized()
		for j in 2:
			_arc(muzzle,transverse,up,(.16+arc*.34)*reach,arc*4.+j*PI,2.7,.026,col,.94*fade)
		_lamp(muzzle+_eye*.15,col,.78*fade)
	else:
		for j in 2:
			_arc(center-Vector3.UP*reach*.42,Vector3.RIGHT,Vector3.BACK,reach*1.23,arc*4.05+PI*j,2.3,.027,col,fade,Vector3.UP*arc*.68,Vector3.UP)

func _impact(e:Dictionary,t:float) -> void:
	var at:Vector3=e.at
	var pos:Vector3=e.floor
	var axis:Vector3=e.axis
	var tone:Color=e.tone
	var kick:float=e.power
	var fade := 1.-smoothstep(.18,1.,t)
	var f := 1.-pow(1.-t,2.7)
	var electric:bool = e.type=="electric"
	var wet:bool = e.type in ["ice","water"]
	var rising:bool = e.type in ["fire","dragon","flying","ghost"]
	var leaf:bool = e.type in ["grass","bug"]
	var lift := (1.18 if rising else .62) * f - (.26 if rising else .61)*t*t
	var count := 8 if _budget else 15
	for j in count:
		var angle := TAU*(float(j)/count)+.55
		var radial := _right*cos(angle)+_up*sin(angle)
		var grain := fposmod(j*.3969,.97)
		var color := tone.lerp(PEARL if wet or electric else GLINT, grain*.76)
		var speed := (.58+grain*.63)*kick
		var dir := radial*.84-axis*.27
		var near := at+_eye*.165+Vector3.UP*lift
		var p := near+dir*speed*(.081+f)
		var tail := near+dir*speed*(f-.12)
		if electric:
			var kink := (tail+p)*.5+_up*(.18*cos(angle*3.))
			_comet(tail,kink,.024,color,fade)
			_comet(kink,p,.027,GLINT,fade)
		elif leaf:
			var plane := _up.rotated(_eye,angle+t*9.)*.041
			_strip(tail,(p+tail)*.5,Vector3.ZERO,plane,Color(tone,.28*fade),Color(tone,fade))
			_strip((p+tail)*.5,p,plane,Vector3.ZERO,Color(tone,fade),Color(GLINT,.67*fade))
		else:
			_comet(tail,p,.023 if wet else .017,color,fade)
			if j%2==1:_star(p,.042+grain*.054,color,fade)
	if e.type=="water":
		_crown(at,axis,kick,t,fade,pos.y)
	if wet:
		for i in 2:
			_arc(pos,Vector3.RIGHT,Vector3.BACK, (.22+f*(.79-.26*i))*kick,i*PI,5.94,.024,tone,fade*.89)
	elif not _budget:
		_arc(pos,Vector3.RIGHT,Vector3.BACK,(.16+f*.88)*kick,t*TAU,5.96,.019,tone,fade*.59)
	_lamp(at+_eye*.54,tone,.82*fade*kick)

# Water that hits a combatant fans out in the plane of impact, with a
# little backspray towards the nozzle. Only triggered by positive damage.
# Draw into the existing arena mesh. No spawned bodies or emitters.
func _crown(at:Vector3,axis:Vector3,kick:float,t:float,fade:float,floor_y:float)->void:
	var right:=axis.cross(Vector3.UP).normalized()
	if right.is_zero_approx():right=_right
	var sky:=right.cross(axis).normalized()
	var count:=7 if _budget else 13
	var elapsed:=t*.52
	var start:=at-axis*.18+_eye*.09
	for i in count:
		var q:=fposmod(float(i)*.618034+.092,1.)
		var angle:=float(i)*TAU/count+.21
		var fan:=(right*cos(angle)+sky*sin(angle))
		var dir:=(fan*(1.57+q*1.72)-axis*(.63+q*1.12)+Vector3.UP*1.66)*kick
		var front:=elapsed+.038
		var wake:=maxf(0.,front-.17*(1.-t*.74))
		var tint:=Color("0786d4").lerp(Color("60ecff"),q)
		var a:=start+dir*wake-Vector3.UP*6.5*wake*wake
		for j in 3:
			var phase:=(j+1)/3.
			var step:=lerpf(wake,front,phase)
			var b:=start+dir*step-Vector3.UP*6.5*step*step
			if a.y<floor_y or b.y<floor_y:break
			var u:=(b-a).cross(_eye).normalized()*kick*(1.-t*.68)
			var w0:=u*float([.007,.060,.042][j])
			var w1:=u*float([.060,.042,.008][j])
			_strip(a,b,w0,w1,Color(tint,fade*(.14+phase*.52)),Color(tint.lerp(PEARL,phase*.81),fade*.87))
			_strip(a,b,w0*.33,w1*.33,Color(PEARL,fade*.32),Color(PEARL,fade*.92))
			a=b
		var bead:=start+dir*(front+.032)-Vector3.UP*6.5*pow(front+.032,2.)
		if bead.y<floor_y:continue
		var r:=kick*(.021+.028*q)*(1.-.56*t)
		_strip(bead-_up*r,bead,Vector3.ZERO,_right*r*.85,Color(tint,fade),Color(PEARL,fade))
		_strip(bead,bead+_up*r,_right*r*.85,Vector3.ZERO,Color(PEARL,fade),Color(tint,fade))
