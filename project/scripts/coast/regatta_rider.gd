extends Node3D
## The rider lives in the race viewport. It owns no Mon and cannot evolve or
## change a party slot. A banked chassis supports the board and unfolding kite.
const R := preload("res://scripts/coast/regatta.gd")
const Visual := preload("res://scripts/aipro_model_visual.gd")
const Scenery := preload("res://scripts/coast/regatta_scenery.gd")
var camera: Camera3D
var _root: Node3D
var _pilot: Node3D
var _board: MeshInstance3D
var _wing: MeshInstance3D
var _mount: Array[Sprite3D] = []
var _rigs: Array[Node3D] = []
var _team := -1
var _form := -1
var _surge := .0
var _bank := .0
var _helm := .0
var _board_scale := .0
var _wings_scale := .0
var _reveal := 1.
var _stage := 0
var _charge := .0
var _swirl := .0
var _last_t := .0
var _boats: Array[MeshInstance3D] = []
var _trails: Array[MeshInstance3D] = []
var _ribbons: ShaderMaterial
var _wakes: Array[GPUParticles3D] = []
var _light: StandardMaterial3D
var _jets: StandardMaterial3D
var _shadow: MeshInstance3D
var _water_shadow: StandardMaterial3D
var _pennant: MeshInstance3D
var _aura: MeshInstance3D
var _scene: Scenery
var _rubber: StandardMaterial3D

func build(ocean: Scenery, route: R) -> void:
	name = "Windrider"
	_scene = ocean
	camera = Camera3D.new()
	camera.name = "Follow"
	camera.near=.087
	camera.far=509.
	camera.current=true
	add_child(camera)
	_root = Node3D.new()
	_root.name="Carriage"
	add_child(_root)
	_pilot=Node3D.new()
	_root.add_child(_pilot)
	_board=ocean.node_for(ocean.get_mesh("skimmer"),ocean._wood,Vector3.ZERO,true,_root)
	_wing=ocean.node_for(ocean.get_mesh("kite_wings"),ocean._wood,Vector3.ZERO,true,_root)
	_board.hide()
	_wing.hide()
	_make_effects()
	switch_team(route.team)
	pose(route,0.,1.,1.)

func switch_team(id: int) -> void:
	if id==_team:return
	_team=id
	_form=-1
	for mount in _mount:
		mount.queue_free()
	_mount.clear()
	_rigs.clear()
	for i in 3:
		var sprite := Sprite3D.new()
		sprite.name = "Form"+str(i)
		_pilot.add_child(sprite)
		var kind: String = R.TRAILS[id][i]
		var rig := Visual.attach(sprite,kind,R.HEIGHTS[id][i],false,true)
		if is_instance_valid(rig):
			var shadow := rig.get_node_or_null("ContactShadow") as Node3D
			if shadow:
				shadow.hide()
			rig.pose(Vector3.FORWARD,&"Idle",.23)
		else:
			# A streamed web request can still be resolving when the race opens.
			var data := preload("res://scripts/pokemon_sprites.gd")
			sprite.texture = data.icon(kind)
			sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			sprite.pixel_size = .025
			sprite.offset.y = 16.
		sprite.visible = i==0
		_rigs.append(rig)
		_mount.append(sprite)
	_jets.albedo_color = R.COLOR[id]
	_jets.emission = R.COLOR[id]
	_ribbons.set_shader_parameter("glow",R.COLOR[id])

func _make_effects() -> void:
	_light = _scene._material(Color("dbfaff"),.928,true)
	_light.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	_light.albedo_color = Color("d5f6ffcf")
	_jets = _scene._material(Color("92e3ff"),1.42,true)
	_jets.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_jets.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var ring := TorusMesh.new()
	ring.inner_radius = .908
	ring.outer_radius = .931
	ring.rings=45
	ring.ring_segments=6
	_aura = _scene.node_for(ring,_jets,Vector3(0.,.72,0.),false,_root)
	_ribbons = ShaderMaterial.new()
	_ribbons.shader = preload("res://shaders/coast_silk.gdshader")
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 18:
		var f := j/17.
		for x in 2:
			strip.set_uv(Vector2(x,f))
			strip.set_normal(Vector3.UP)
			strip.add_vertex(Vector3((x-.5)*.003,.0,3.43*f))
		if j: Scenery._grid_indices(strip,j*2+1,2)
	var tape := strip.commit()
	for side in [-1.,1.]:
		var jet := _scene.node_for(tape,_ribbons,Vector3.ZERO,false,_root)
		jet.extra_cull_margin = .78
		_trails.append(jet)
		var mist := GPUParticles3D.new()
		mist.amount = 72
		mist.lifetime=.294
		mist.randomness=.461
		mist.local_coords=false
		mist.fixed_fps=60
		mist.position=Vector3(side*.387,.013,.261)
		var spray := ParticleProcessMaterial.new()
		spray.direction=Vector3(side*.81,1.13,.64)
		spray.initial_velocity_min=1.748
		spray.initial_velocity_max=5.183
		spray.gravity=Vector3(0.,-16.42,.0)
		spray.spread=28.
		spray.scale_min=.25
		spray.scale_max=1.115
		var cloud := SphereMesh.new()
		cloud.radius=.098
		cloud.height=.196
		cloud.radial_segments=5
		cloud.rings=3
		cloud.material=_light
		mist.process_material=spray
		mist.draw_pass_1=cloud
		mist.visibility_aabb=AABB(Vector3(-3.,-2.,-3.),Vector3(6.,5.,20.))
		mist.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mist.emitting=false
		_root.add_child(mist)
		_wakes.append(mist)
	var decal := PlaneMesh.new()
	decal.size=Vector2(1.826,1.306)
	_water_shadow=StandardMaterial3D.new()
	_water_shadow.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	_water_shadow.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	var g:=Gradient.new()
	g.set_color(0,Color("122739b3"))
	g.set_color(1,Color("0f233500"))
	var ramp:=GradientTexture2D.new()
	ramp.width=96
	ramp.height=96
	ramp.gradient=g
	ramp.fill=GradientTexture2D.FILL_RADIAL
	ramp.fill_from=Vector2(.5,.5)
	ramp.fill_to=Vector2(.999,.5)
	_water_shadow.albedo_texture=ramp
	_shadow=_scene.node_for(decal,_water_shadow,Vector3.ZERO,false)

func pose(r: R, t: float, dt: float, orbit := .0, victory := .0) -> void:
	if r.team!=_team:switch_team(r.team)
	var change := _form!=r.form
	if change:
		_swirl = .827 if _form>=0 else .0
		_form=r.form
		for i in _mount.size():
			_mount[i].visible=i==_form
	_reveal=move_toward(_reveal,1.,dt*2.5)
	_swirl=maxf(.0,_swirl-dt)
	_bank=lerpf(_bank,clampf(-r.velocity*.037,-.389,.389),1.-exp(-9.9*dt))
	_helm=lerpf(_helm,clampf(r.velocity*.033,-.384,.384),1.-exp(-12.*dt))
	_surge=lerpf(_surge,smoothstep(.0,.179,r.turbo),1.-exp(-12.*dt))
	var d:=r.distance
	var sped:=1.-maxf(orbit,victory)
	var height: float=R.HEIGHTS[_team][_form]
	var pos := R.at(d,r.across)
	var forward := (R.at(d+1.,r.across)-R.at(d-.84,r.across)).normalized()
	var view_yaw := R.heading(d)
	var glide := smoothstep(R.SKY-4.,R.SKY+17.,d)
	var ramp := smoothstep(R.SURF-19.,R.SURF-5.,d)
	var winged := _team==1 and _form==2
	var lift := 2.79*sin(PI*smoothstep(R.SURF-17.5,R.SURF+9.,d))
	lift+=.89*sin(PI*smoothstep(R.SKY-7.,R.SKY+15.,d))
	_board_scale = ramp*(1.-glide if winged else 1.)
	_wings_scale = glide if not winged else .0
	_board.visible = _board_scale>.018
	_board.scale=Vector3.ONE*maxf(.013,_board_scale)*(1.+.139*_form)
	_wing.visible=_wings_scale>.018
	_wing.scale=Vector3(maxf(.01,_wings_scale),1.,maxf(.01,_wings_scale))*(1.+.108*_form)
	_root.position=pos+Vector3.UP*(lift+glide*.163*sin(t*4.93)+.179*glide)
	_root.rotation.y=view_yaw-_helm*sped
	_root.rotation.z=_bank*sped + .094*sin(36.*t)*r.hurt
	_root.rotation.x=asin(clampf(forward.y,-.6,.6))*.811 + .11*_board_scale*sin(t*4.13)
	_pilot.position.y=.197*_board_scale*(1.+.139*_form) + .049*glide
	_pilot.scale=Vector3.ONE*(1.-.22*smoothstep(.386,.827,_swirl))
	_pilot.rotation.y=smoothstep(.0,.827,_swirl)*TAU
	var clip := &"Run" if r.stage==0 and r.speed>1. else &"Idle"
	if r.stage==2 and winged:clip=&"Fly"
	if r.hurt>.67:clip=&"Hit"
	var rig := _rigs[_form]
	if rig!=null:
		rig.pose(Vector3.FORWARD,clip,dt)
	var shadow_size:= (1.+_form*.173)*clampf(1.-lift*.28,.23,1.)
	_shadow.visible = d<R.SURF + 1.7
	_shadow.position=pos+Vector3.UP*.039
	_shadow.rotation=Vector3(_root.rotation.x,view_yaw,0.)
	_shadow.scale=Vector3.ONE*shadow_size
	_aura.visible=_swirl>.01
	_aura.scale=Vector3.ONE*(1.+(.83-_swirl)*1.631)
	_aura.rotation=Vector3(PI*.33+_swirl,0.,_swirl*4.)
	_aura.position.z=1.52-_swirl*3.6
	_ribbons.set_shader_parameter("tick",t)
	_ribbons.set_shader_parameter("surge",_surge)
	for i in 2:
		var wing := _trails[i]
		var side := -1. if i==0 else 1.
		wing.position=Vector3(side*lerpf(.386,2.257,_wings_scale),lerpf(.314,.572,glide),.342)
		wing.rotation.y=.136*side+_helm*.43
		wing.visible = (_surge>.23 or _wings_scale>.165) and sped>.24
		_wakes[i].emitting = d>R.SURF+7. and d<R.SKY-3. and r.speed>5.
	var radius := 3.836+_form*.47+glide*.546+.269*_surge
	var back := -forward
	var boom := Vector3(back.x,0,back.z).normalized()*radius
	var eye := pos+boom+Vector3.UP*(2.015+.22*_form+glide*.429+lift*.462)
	eye.x-=r.across*.204
	eye.y+=clampf(R.surface(d-radius)-pos.y,-1.21,1.41)
	var centre := R.at(d+4.5,r.across*.841)
	centre.y = pos.y+height*.51+lift*.473+.414*glide + .861*clampf(R.surface(d+4.5)-pos.y,-1.58,1.444)
	if orbit>.0 or victory>.0:
		var fraction := maxf(orbit,victory)
		var phase:= orbit*(2.15+.087*sin(t*.756))-victory*(2.852+.174*sin(t*.426))
		var pivot:=_root.position
		var arm := Vector3(.0,1.017+height*.318,2.83+height*.211).rotated(Vector3.UP,phase+view_yaw)
		eye=eye.lerp(pivot+arm,fraction)
		centre=centre.lerp(pivot+Vector3.UP*(height*.549+.21*glide)+Vector3(-.17*orbit,0.,0.),fraction)
	camera.fov=lerpf(57.7+_surge*7.536+glide*3.24,40.8,maxf(orbit,victory))
	camera.look_at_from_position(eye,centre)
	camera.rotate_object_local(Vector3.BACK,_bank*.147*sped+.015*r.hurt*sin(58.1*t))
	_last_t=t
