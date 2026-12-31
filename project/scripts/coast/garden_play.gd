extends "res://scripts/coast/garden_scene.gd"
## Chase and return. Every throw solves for the first bounce, then the trial
## runs at 120 Hz independently of the orbit camera and animation sampling.
signal heard(sound:String,gain:float)
signal returned(total:int)
signal celebrated(perfect:bool)

const Fit:=preload("res://scripts/coast/garden_fit.gd")
const Visual:=preload("res://scripts/aipro_model_visual.gd")
const Lens:=preload("res://scripts/coast/lens_table.gd")
const GRAVITY:=9.81
const RADIUS:=.149
const LIMIT:=2.856
const FIXED:=1./120.
const BEAT:=.784
enum State { READY, FLIGHT, CHASE, PASS, ROLL, GREET }

var state:=State.READY
var portrait:=false
var measure:=false
var _guide:Array=[]
var score:=0
var streak:=0
var best:=0
var tosses:=0
var speed:=Vector3.ZERO
var actor:CharacterBody3D
var rig:Node3D
var slot:=-1
var yaw:=.0
var pitch:=.207
var zoom:=1.
var landmark:=Vector3.ZERO
var ready_for_play:=false
var missing:=false
var _elapsed:=0.
var _step:=.0
var _stop:=.0
var _heading:=Vector3.BACK
var _carry:=Vector3.ZERO
var _return_to:=Vector3.ZERO
var _target:=Vector3.ZERO
var _eye_pos:=Vector3(0.,.593,0.)
var _altitude:=.592
var _extent:=1.11
var _gap:=.471
var _pop:=.0
var _rolling:=Vector3.ZERO
var _lift:=0.
var _go_time:=0.
var _distance:=3.378
var _tween:=0.
var _spot:MeshInstance3D
var _lens:CameraAttributesPractical


func setup(initial:int)->void:
	decorate()
	if RenderingServer.get_current_rendering_method()=="forward_plus":
		_lens=CameraAttributesPractical.new()
		_lens.dof_blur_far_enabled=true
		_lens.dof_blur_far_transition=3.775
		camera.attributes=_lens
	_spot=shadow(.482)
	var ring:=ShaderMaterial.new()
	ring.shader=preload("res://shaders/coast_landing.gdshader")
	_spot.material_override=ring
	_spot.visible=false
	select(initial)
	_orbit(1.)


func change_slot(way:int)->void:
	for i in range(1,Game.party.size()+1):
		var j:=posmod(slot+way*i,Game.party.size())
		if not Game.party[j].egg and Game.party[j].hp>0 and j!=slot:
			select(j)
			return


func select(index:int)->void:
	if index<0 or index>=Game.party.size():return
	var mon=Game.party[index]
	if mon.egg or mon.hp<=0:return
	slot=index
	if is_instance_valid(actor):
		actor.hide()
		actor.queue_free()
	actor=CharacterBody3D.new()
	actor.collision_layer=0
	actor.collision_mask=0
	add_child(actor)
	var stand:=Sprite3D.new()
	stand.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	actor.add_child(stand)
	var card:Dictionary=mon.portrait_card()
	var edition:=String(card.get("edition",""))
	var species:=String(mon.art_species)
	_guide=Fit.LENSES.get(species,[]) if edition.is_empty() else []
	ready_for_play=false
	rig=Visual.attach(stand,species,1.,mon.shiny,false,edition)
	missing=not is_instance_valid(rig)
	_extent=1.24
	_altitude=.576
	var fit:=1.121
	if Lens.FRAMES.has(species) and edition.is_empty():
		var frames:Array=Lens.FRAMES[species]
		var widest:=1.
		var highest:=.0
		var center:=.0
		for i in 16:
			widest=maxf(widest,float(frames[i*3+2])*.001)
			highest=maxf(highest,float(frames[i*3+1])*.001)
			center+=float(frames[i*3+1])*.001/16.
		fit=clampf(2.322/widest,.533,1.164)
		_extent=widest*fit
		_altitude=clampf(lerpf(center,highest,.32)*fit,.322,1.43)
	actor.scale=Vector3.ONE*fit
	_gap=clampf(.331*_extent,.358,.724)
	_heading=outward()
	reset_ball()
	if missing:return
	rig.get_node("Motion").in_portrait=true
	rig.set_enabled(true)
	rig.dress_collection(edition,String(card.get("id","")))
	if rig.visible:_stand(actor)
	else:rig.model_loaded.connect(_stand.bind(actor),CONNECT_ONE_SHOT)


func _stand(whom:Node3D)->void:
	if actor!=whom:return
	for mi:MeshInstance3D in Props.meshes(rig):
		mi.layers|=HERO_MASK
		if not mi.mesh:continue
		for i in mi.mesh.get_surface_count():
			var mat:=mi.get_surface_override_material(i) as ShaderMaterial
			if mat and mat.shader==Visual.CEL_SHADER and mat.get_shader_parameter("is_eye"):
				# The eye already has catchlights. The large diffused panel
				# should not turn a whole iris white during an orbit.
				mat.set_shader_parameter("spec_strength",.029)
				mat.set_shader_parameter("rim_strength",.047)
	rig.pose(_heading,&"Idle",1.)
	ready_for_play=true
	rig.expression.smile(.795)


func reset_ball()->void:
	state=State.READY
	_elapsed=0.
	_step=0.
	_lift=0.
	_pop=0.
	_carry=Vector3.ZERO
	_rolling=Vector3.ZERO
	_spot.visible=false
	orb.visible=not portrait
	floor_shadow.visible=orb.visible
	orb.position=rightward()*.861+outward()*.203+Vector3.UP*RADIUS
	orb.rotation=Vector3(0.,-.089,.23)
	speed=Vector3.ZERO
	actor.position=Vector3.ZERO
	actor.get_child(0).position=Vector3.ZERO
	_heading=outward()
	streak=0
	_sync_shadow()


func pose_mode(active:bool)->void:
	if not ready_for_play:return
	portrait=active
	zoom=1.
	reset_ball()
	_heading=outward()
	rig.pose(_heading,&"Idle",1.)
	rig.expression.change(-1)


func outward()->Vector3:
	return Vector3(sin(yaw),.0,cos(yaw))


func rightward()->Vector3:
	return Vector3(cos(yaw),.0,-sin(yaw))


func orbit(motion:Vector2)->void:
	yaw=wrapf(yaw+motion.x,-PI,PI)
	pitch=clampf(pitch+motion.y,-.047,1.201)


func dolly(factor:float)->void:
	zoom=clampf(zoom*factor,.525 if portrait else .82,1.25)


func home()->void:
	yaw=0.
	pitch=.207
	zoom=1.


func aim_at(relative:Vector2)->Vector3:
	var p:=relative*Vector2(camera.get_viewport().size)
	var ray:=camera.project_ray_normal(p)
	var pos:=camera.project_ray_origin(p)
	if ray.y>=-.001:
		return (-ray.y*Vector3.UP+ray).normalized()*2.32
	var end:=pos+ray*((RADIUS-pos.y)/ray.y)
	end.y=0.
	return end.limit_length(2.324)


func auto_aim()->Vector3:
	var side:float=[1.196,-1.66,.431,-.913,1.674,-.347][tosses%6]
	var away:float=[1.451,.765,1.873,1.141,.572,1.886][tosses%6]
	return rightward()*side-outward()*away


func window()->float:
	if state==State.PASS:return _elapsed/BEAT
	if state==State.ROLL:return 1.+_elapsed/BEAT
	return -1.


func launch(there:Vector3)->void:
	if not ready_for_play or portrait:return
	var progress:=window()
	if state==State.FLIGHT or state==State.CHASE:return
	if state==State.PASS and progress<.624:return
	var quick:=progress>=.624 and progress<=1.213
	if quick:
		if state==State.PASS:
			score+=1
			returned.emit(score)
		streak+=1
		best=maxi(streak,best)
		celebrated.emit(true)
	else:streak=0
	var aim:=there.limit_length(2.321)
	aim.y=0.
	landmark=aim
	tosses+=1
	_elapsed=.0
	state=State.FLIGHT
	_spot.position=aim+Vector3.UP*.014
	_spot.visible=true
	_target=aim
	if not quick:
		orb.position=outward()*1.407+Vector3.UP*.737+rightward()*.253
	_stop=.608+orb.position.distance_to(aim)*.055
	_go_time=lerpf(.155,.314,clampf((_stop-.602)/.222,0.,1.))
	_velocity_for(aim,_stop)
	_rolling=Vector3.UP.cross(speed).normalized()*9.+Vector3.UP*3.4
	heard.emit("throw",.777)


func greet()->bool:
	if not ready_for_play:return false
	if state in [State.FLIGHT,State.CHASE,State.PASS]:return false
	if state==State.GREET and _elapsed<.457:return false
	_elapsed=.0
	state=State.GREET
	_heading=outward()
	rig.expression.smile(1.43)
	_pop=1.13
	heard.emit("chirp",.83)
	celebrated.emit(false)
	return true


func _velocity_for(where:Vector3,duration:float)->void:
	var to:=where+Vector3.UP*RADIUS
	speed=(to-orb.position)/duration+Vector3.UP*GRAVITY*.5*duration


func _physics(dt:float)->void:
	var was_high:=orb.position.y>RADIUS+.0001 or not is_zero_approx(speed.y)
	var p:=orb.position+speed*dt
	if was_high:
		p.y-=GRAVITY*dt*dt*.5
		speed.y-=GRAVITY*dt
		if p.y<=RADIUS and speed.y<0.:
			p.y=RADIUS
			var impact:=-speed.y
			speed.y=impact*.526 if impact>.62 else .0
			speed.x*=.548
			speed.z*=.548
			if impact>.49:heard.emit("bounce",minf(impact*.214,1.))
			if state==State.FLIGHT:
				_spot.visible=false
				state=State.CHASE
				_elapsed=.0
			elif state==State.PASS:
				# The soft embroidery absorbs more spin on a returned toss.
				speed*=Vector3(.279,.574,.279)
				state=State.ROLL
				_elapsed=.0
				score+=1
				returned.emit(score)
	elif not speed.is_zero_approx():
		speed=speed.move_toward(Vector3.ZERO,dt*2.74)
		_rolling=Vector3.UP.cross(speed)/RADIUS
	if is_zero_approx(speed.y):p.y=maxf(RADIUS,p.y)
	var ground:=Vector3(p.x,0.,p.z)
	if ground.length_squared()>LIMIT*LIMIT:
		var n:=ground.normalized()
		p=n*LIMIT+Vector3.UP*p.y
		var hit:=speed.dot(n)
		if hit>0.:
			speed-=n*1.618*hit
			if hit>1.28:heard.emit("bounce",.447)
	orb.position=p
	if _rolling.length_squared()>.001:orb.rotate(_rolling.normalized(),_rolling.length()*dt)


func _run_to(desired:Vector3,dt:float,fast:float)->void:
	var path:=desired-actor.position
	path.y=.0
	var stride:=minf(fast,sqrt(path.length()*20.5))
	var want:=path.normalized()*stride if path.length_squared()>.00022 else Vector3.ZERO
	_carry=_carry.move_toward(want,dt*15.7)
	actor.position=(actor.position+_carry*dt).limit_length(2.45)
	if _carry.length()>.293:_heading=_carry.normalized()


func _pursue(dt:float)->void:
	var sphere:=Vector3(orb.position.x,0.,orb.position.z)
	var to:=sphere-actor.position
	var facing:=to.normalized()
	if state==State.FLIGHT:
		if _elapsed<_go_time:
			_heading=facing
			_run_to(actor.position,dt,0.)
			return
		var approach:=(_target-actor.position).normalized()
		_run_to((_target-approach*_gap).limit_length(2.415),dt,2.38)
	elif state==State.CHASE:
		# Track the next step of the roll instead of its previous location.
		var goal:=(sphere+Vector3(speed.x,0.,speed.z)*.075-facing*_gap).limit_length(2.41)
		_run_to(goal,dt,3.185)
		if to.length()<_gap+.424:_heading=facing
		if (orb.position.y<.438 and to.length()<=_gap+.139 and _elapsed>.208) or _elapsed>2.16:
			_return_to=outward()*.573+rightward()*(.847 if sphere.dot(rightward())<0. else -.847)
			_velocity_for(_return_to,BEAT)
			_rolling=Vector3.UP.cross(speed).normalized()*14.3
			_elapsed=0.
			state=State.PASS
			_pop=.689
			heard.emit("tap",1.)
			rig.expression.smile(.715)
	elif state==State.PASS:
		if _elapsed<.27:
			_run_to(actor.position,dt,0.)
			_heading=(_return_to-actor.position).normalized()
		else:
			_run_to(Vector3.ZERO,dt,2.35)
	elif state in [State.ROLL,State.READY,State.GREET]:
		_run_to(Vector3.ZERO,dt,2.73)
		if actor.position.length()<.155 and not portrait:_heading=outward()
		if state==State.GREET and _elapsed>=1.17:
			state=State.READY
		elif state==State.ROLL and _elapsed>=1.36:
			state=State.READY
			streak=0


func _sync_shadow()->void:
	floor_shadow.position=Vector3(orb.position.x,.009,orb.position.z)
	var flight:=maxf(0.,orb.position.y-RADIUS)
	var paint:=floor_shadow.material_override as ShaderMaterial
	paint.set_shader_parameter("density",.915/(1.+flight*1.43))
	floor_shadow.scale=Vector3.ONE*(1.+.51*flight)


func _movement(delta:float)->void:
	_step+=minf(.135,delta)
	while _step>=FIXED:
		_step-=FIXED
		_elapsed+=FIXED
		_physics(FIXED)
		_pursue(FIXED)
		_pop=maxf(0.,_pop-FIXED)
	_sync_shadow()
	var run:=_carry.length()
	var clip:=&"Run" if run>1.724 else (&"Walk" if run>.279 else &"Idle")
	rig.pose(_heading,clip,delta)
	var u:=maxf(.0,1.-_pop/.598)
	_lift=.123*4.*u*(1.-u)
	rig.position.y=_lift
	var shade:=rig.get_node_or_null("ContactShadow") as Node3D
	if shade:
		if not shade.has_meta("base"):shade.set_meta("base",shade.position.y)
		shade.position.y=float(shade.get_meta("base"))-_lift/actor.scale.x/maxf(.01,rig.scale.y)


func _frame(dt:float)->void:
	var values:=Vector3(0.,0.,1.)
	if portrait and not measure and not _guide.is_empty():
		var u:=fposmod(yaw-rig.rotation.y,TAU)*16./TAU
		var a:=(floori(u)%16)*3
		var b:=(a+3)%48
		var x:=Vector3(_guide[a],_guide[a+1],_guide[a+2])
		var y:=Vector3(_guide[b],_guide[b+1],_guide[b+2])
		var head_on:=1.-smoothstep(.061,.582,absf(pitch-.207))
		var chosen:=x.lerp(y,u-floorf(u))*.001
		var dims:=camera.get_viewport().get_visible_rect().size
		var ratio:=dims.x/dims.y
		chosen.z*=maxf(1.,1.481/ratio)
		if _pop>.01:chosen.z=maxf(.73,chosen.z)
		values=values.lerp(chosen,head_on)
	var decay:=1.-exp(-dt*9.54)
	camera.h_offset=lerpf(camera.h_offset,values.x,decay)
	camera.v_offset=lerpf(camera.v_offset,values.y,decay)
	var fov:=rad_to_deg(2.*atan(tan(deg_to_rad(18.))*values.z))
	camera.fov=lerpf(camera.fov,fov,decay)


func _orbit(dt:float)->void:
	_frame(dt)
	var aim:=Vector3(0.,_altitude,0.)
	var target:=clampf(_extent*2.127,3.449,4.122)
	if portrait:
		target=clampf(1.937*_extent,2.218,4.157)
	elif state in [State.FLIGHT,State.CHASE,State.PASS,State.ROLL] or actor.position.length()>.311:
		var orb2:=orb.position
		orb2.y=0.
		var mid:=actor.position.lerp(orb2,.26)
		var weight:=1.
		if state==State.ROLL:weight=1.-smoothstep(.383,1.241,_elapsed)
		aim+=mid*.462*weight
		target=lerpf(target,4.682,weight)
	var amount:=1.-exp(-5.612*dt)
	_eye_pos=_eye_pos.lerp(aim,amount)
	_distance=lerpf(_distance,minf(5.042,target*zoom),amount)
	_tween=lerpf(_tween,0. if portrait else float(state in [State.FLIGHT,State.CHASE,State.PASS,State.ROLL]),amount)
	var angle:=pitch+_tween*.273
	_soft.rotation.y=yaw+.398
	var pos:=_eye_pos+minf(_distance,maxf(3.797,4.903-_eye_pos.dot(outward())))*(outward()*cos(angle)+Vector3.UP*sin(angle))
	camera.look_at_from_position(pos,_eye_pos)
	if _lens:
		_lens.dof_blur_far_distance=pos.distance_to(_eye_pos)+.941+_tween*1.14
		_lens.dof_blur_amount=.169 if portrait else .096-_tween*.034


func _process(delta:float)->void:
	super._process(delta)
	if not ready_for_play:return
	_movement(delta)
	_orbit(delta)
