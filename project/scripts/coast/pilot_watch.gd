extends "res://scripts/coast/glass_canvas.gd"
## Take control of the real rotating lens. Its light and these craft share
## the loaded harbour and camera depth, including the ferry and harbour walls.
signal finished
const Shore:=preload("res://scripts/coast/littoral.gd")
const WATER:=-.471
const START:=[Vector3(-10.814,WATER,2.076), Vector3(1.346,WATER,10.294),Vector3(9.397,WATER,8.71)]
const MOOR:=[Vector3(-6.384,WATER,-.115), Vector3(-.693,WATER,7.118),Vector3(6.93,WATER,4.697)]
const BEAM_RADIUS:=1.428
const AQUA:=Color("83fff1")
const DAWN:=Color("ffdc8d")
const INK_BLUE:=Color("092e3bf5")
const PIGMENT:=[Color("81e7cc"),Color("ffcb62"),Color("ff927c")]
const NAME_CN:=["听风","小满","赤霞"]
const NAME_EN:=["Breeze","Barley","Ember"]
const MODELS:=[
	"res://assets/coast/pilot_junk.glb",
	"res://assets/coast/pilot_tug.glb",
	"res://assets/coast/pilot_packet.glb"]
const ANSWERS:=[
	preload("res://assets/coast/sound/watchbell.wav"),
	preload("res://assets/coast/sound/whistle.wav"),
	preload("res://assets/coast/sound/twinbell.wav")]
const REPLY_GAIN:=[-9.5,-14.5,-7.5]
const THEME:="music/returning_lights"
const FOG:=preload("res://assets/coast/sound/bay.ogg")
const CHIME:=preload("res://assets/coast/sound/glass.wav")
const PING:=preload("res://assets/coast/sound/stamp.wav")
const EXIT:=Vector2(1208,67)
const KEY_CENTER:=Vector2(1102,646)
const REPLY_TIME:=3.69
enum Mode {OPEN, GUIDE, REPLY, HOME}

var station:Node3D
var tower:Node3D
var mode:=Mode.OPEN
var position_on_sea:=Vector3(.0,WATER,6.122)
var selected:=-1
var safely_home:=[false,false,false]
var known:=false
var trips:=0
var _owned:=false
var _watch:=false
var _stashed_menu:=false
var _base:Camera3D
var _camera:Camera3D
var _hud:CanvasLayer
var _clock:=.0
var _stage:=.0
var _water:Node3D
var _spot:MeshInstance3D
var _disc:ShaderMaterial
var _boats:Array[Node3D]=[]
var _lamps:Array[StandardMaterial3D]=[]
var _foam:Array[ShaderMaterial]=[]
var _glow:Array[OmniLight3D]=[]
var _path_from:=Vector3.ZERO
var _wind:=Vector2.ZERO
var _pan:=Vector2.ZERO
var _wish:=Vector3.ZERO
var _auto:=false
var _aiming:=-1
var _held:={}
var _pad:=false
var _touch:=false
var _miss:=.0
var _drag:=-1
var _sea:AudioStreamPlayer
var _chime:AudioStreamPlayer
var _click:AudioStreamPlayer
var _answer:AudioStreamPlayer
var _clean:=false
var _already:=-1
var _echo:=false
var _lock_time:=.0

func _ready()->void:
	name="PilotWatch"
	add_to_group("coast_guiding")
	tower=station.tower
	known=bool(Game.flags.get("coast_pilot",false))
	_hud=Game.get_hud()
	_stashed_menu=Game.menu_open
	_watch=tower._watch
	tower._prop.set_meta("guiding_harbour",true)
	for tag in tower._signs:tag.hide()
	Game.menu_open=true
	_hud.set_overworld_hud_visible(false)
	z_index=99
	mouse_filter=Control.MOUSE_FILTER_STOP
	fit()
	get_viewport().size_changed.connect(fit)
	_pad=Controls.is_pad()
	_touch=Controls.is_touch()
	_base=get_viewport().get_camera_3d()
	_water=Node3D.new()
	_water.name="SignalCraft"
	tower.add_child(_water)
	_water.global_transform=Transform3D(Basis.IDENTITY,tower.global_position)
	_camera=Camera3D.new()
	_camera.name="HarbourWatch"
	_camera.environment=_base.environment
	# Compatibility renders the stone waterfront in a brighter range.
	# Use a private lens profile so the town keeps following its own clock.
	if RenderingServer.get_current_rendering_method()=="gl_compatibility" and tower._dark<.89:
		var daylight:=_base.environment if _base.environment else _base.get_world_3d().environment
		if daylight:
			var view:=daylight.duplicate() as Environment
			view.tonemap_exposure*=lerpf(.58,1.,smoothstep(.0,.89,tower._dark))
			_camera.environment=view
	_camera.keep_aspect=Camera3D.KEEP_HEIGHT
	_camera.near=.077
	_camera.far=maxf(_base.far,446.) # Cover the 414 m sky and all three ridges.
	_water.add_child(_camera)
	_owned=true
	_outer_bay()
	for i in 3:_add_boat(i)
	_spot=_water_plane(_water,Vector2(4.716,4.716),preload("res://shaders/coast_signal.gdshader"))
	_disc=_spot.material_override
	_sea=_audio(FOG,"Ambience",-15.)
	_chime=_audio(CHIME,"SFX",-6.)
	_click=_audio(PING,"SFX",-5.)
	_answer=_audio(ANSWERS[0],"SFX",REPLY_GAIN[0])
	_sea.play()
	_aim_camera()
	_camera.make_current()
	Audio.push_music("coast_pilot",THEME,.506)
	UiKit.sfx("menu_open")

# Beyond the navigation boundary the old world has a green floor. Extend
# only the sea side of the harbour beyond it for the raised pilot's camera.
func _outer_bay()->void:
	var salt:=ShaderMaterial.new()
	salt.shader=preload("res://shaders/coast_outer_bay.gdshader")
	salt.set_shader_parameter("swells",preload("res://assets/coast/swells.png"))
	salt.set_shader_parameter("dark",tower._dark)
	for bounds_world:Rect2 in [Rect2(333.,-36.196,196.,113.196),Rect2(333.,-116.,99.764,79.804)]:
		var sheet:=PlaneMesh.new()
		sheet.subdivide_width=78
		sheet.subdivide_depth=64
		sheet.size=bounds_world.size
		var water:=MeshInstance3D.new()
		water.mesh=sheet
		water.material_override=salt
		water.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_water.add_child(water)
		var edge:=bounds_world.get_center()
		water.global_position=Vector3(edge.x,.168,edge.y)
	_breakwater()
	var rock:=ShaderMaterial.new()
	rock.shader=preload("res://shaders/coast_bedrock.gdshader")
	rock.set_shader_parameter("strata",preload("res://assets/coast/strata.png"))
	rock.set_shader_parameter("freestanding",true)
	for j in 21:
		var part:=load("res://assets/coast/basalt_%d.glb"%(j%3)) as PackedScene
		var cliff:=part.instantiate() as Node3D
		_water.add_child(cliff)
		var strand:=j%7
		var along:=Vector3([434.,445.,463.][floori(j/7.)],-.38,[-19.,-23.,-16.][floori(j/7.)])
		cliff.global_position=along+Vector3(1.871*strand,.0,sin(j*1.71)*1.71)
		cliff.rotation.y=3.662*j
		cliff.scale=Vector3(2.966+.379*sin(j),1.66+1.285*sin(4.76*j)+1.218*sin(PI*strand/6.),2.633)
		preload("res://scripts/world/props.gd").coat_joinery(cliff,rock)

# The quay's old water rectangle ends at x=432. Break up the elevated
# camera's view of that join with an uneven ledge rising towards the north.
func _breakwater()->void:
	var stones:={}
	var trees:={}
	for i in 49:
		var edge:=float(i)/48.
		var point:=Vector3(432.454+sin(i*.723)*.417,-.454,-38.4-i*1.619)
		var bulk:=1.+1.37*edge+pow(sin(i*.422),4.)*.831
		var width:=Vector3(1.938+.716*bulk,.751*bulk+.215*sin(i*2.912),2.635)
		var tr:=Transform3D(Basis(Vector3.UP,1.466*i).scaled_local(width),_water.to_local(point))
		Shore._bucket(stones,"basalt_"+str(i%3),tr)
		if i%3!=1:
			var heel:=point+Vector3(-.72-bulk*.654,.04,-.631)
			var shelf:=Vector3(1.63+bulk,.464*bulk,2.288+sin(i*.343))
			var toe:=Transform3D(Basis(Vector3.UP,2.1*i).scaled_local(shelf),_water.to_local(heel))
			Shore._bucket(stones,"basalt_"+str((i+1)%3),toe)
		if i>6 and i%5 in [0,1] and bulk>1.7:
			var leaf:=point+Vector3(-.468,.41*bulk,.194)
			var h:=bulk*1.553+.916*sin(i*1.351)
			var bush:=Transform3D(Basis(Vector3.UP,.773*i).scaled_local(Vector3(.73,1.,.73)*h),_water.to_local(leaf))
			Shore._bucket(trees,"elm" if i%5==1 else "pine",bush)
	for item in stones:Shore._emit(_water,item,stones[item],false)
	for item in trees:Shore._emit(_water,item,trees[item],true)

func _audio(sound:AudioStream,bus_name:String,gain:float)->AudioStreamPlayer:
	var node:=AudioStreamPlayer.new()
	node.bus=bus_name
	node.stream=sound
	node.volume_db=gain
	add_child(node)
	return node

func _water_plane(root:Node3D,extent:Vector2,effect:Shader)->MeshInstance3D:
	var tile:=MeshInstance3D.new()
	var geo:=PlaneMesh.new()
	geo.size=extent
	tile.mesh=geo
	tile.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fx:=ShaderMaterial.new()
	fx.shader=effect
	fx.render_priority=8
	tile.material_override=fx
	root.add_child(tile)
	return tile

func _add_boat(i:int)->void:
	var craft:=Node3D.new()
	_water.add_child(craft)
	var hull:Node3D=(load(MODELS[i]) as PackedScene).instantiate()
	craft.add_child(hull)
	preload("res://scripts/world/props.gd").coat_joinery(hull,tower._trim)
	var light:=StandardMaterial3D.new()
	light.emission_enabled=true
	light.emission=Color("ffc36b")
	light.emission_energy_multiplier=2.47
	var cabin:=hull.find_child("Lamp*",true,false) as MeshInstance3D
	cabin.material_override=light
	var source:=OmniLight3D.new()
	source.omni_range=2.899
	source.light_color=light.emission
	source.position=Vector3([1.645,1.42,1.82][i],1.228,.0)
	hull.add_child(source)
	var wake:=_water_plane(craft,Vector2(5.36,2.15 if i!=1 else 2.44),preload("res://shaders/coast_wake.gdshader"))
	wake.position=Vector3(-.364,.072,0.)
	_boats.append(craft)
	_lamps.append(light)
	_glow.append(source)
	_foam.append(wake.material_override)
	craft.position=START[i]
	var bearing:Vector3=MOOR[i]-START[i]
	craft.rotation.y=-atan2(bearing.z,bearing.x)

func _restore()->void:
	if not _owned:return
	_owned=false
	if is_instance_valid(Audio) and Audio.is_inside_tree():
		Audio.pop_music("coast_pilot",.614)
	if is_instance_valid(_base) and _base.is_inside_tree():_base.make_current()
	if is_instance_valid(_water):_water.queue_free()
	if is_instance_valid(tower) and tower.is_inside_tree():
		tower._prop.remove_meta("guiding_harbour")
		tower.release_channel()
		tower._watch=_watch
	if is_instance_valid(station):station.optic.rotation.x=-.222
	if is_instance_valid(_hud) and _hud.is_inside_tree():_hud.set_overworld_hud_visible(true)
	Game.menu_open=_stashed_menu

func _exit_tree()->void:
	if _owned:
		_restore()
		finished.emit()

func close()->void:
	if not _owned:return
	_restore()
	hide()
	finished.emit()
	queue_free()

func _ring(volume:float=1.,pitch:float=1.)->void:
	_chime.pitch_scale=pitch
	_chime.volume_db=-5.+linear_to_db(volume)
	_chime.play()

func _search()->void:
	_held.clear()
	_pan=Vector2.ZERO
	_wind=Vector2.ZERO
	_auto=false
	_drag=-1
	_stage=.0
	mode=Mode.GUIDE
	selected=-1
	_already=-1
	_lock_time=.0
	_aiming=-1

func _signal()->void:
	if not _owned:return
	if mode==Mode.HOME:
		close()
		return
	if mode==Mode.OPEN:
		if _stage>.36:_search()
		return
	if mode!=Mode.GUIDE:return
	if selected<0:
		_miss=1.65
		UiKit.sfx("cancel")
		return
	_click.play()
	_aiming=selected
	_stage=.0
	_echo=false
	mode=Mode.REPLY
	_path_from=_boats[selected].position
	_miss=.0
	_held.clear()
	_pan=Vector2.ZERO
	_drag=-1

func _arrived()->void:
	safely_home[_aiming]=true
	trips+=1
	var last:=_aiming
	_search()
	if trips==3:
		mode=Mode.HOME
		Game.flags["coast_pilot"]=true
		_ring(.866,1.581)
	else:
		position_on_sea=MOOR[last]
		position_on_sea.z=maxf(1.,position_on_sea.z)
		_ring(.729,1.+.139*trips)

func _steer(dt:float)->void:
	var step:=_pan
	for unit:Vector2 in _held.values():step+=unit
	if step.length_squared()>.008:
		_auto=false
		step=step.limit_length(1.)
	_wind=_wind.move_toward(step*7.92,dt*39.)
	position_on_sea+=Vector3(_wind.x,0.,_wind.y)*dt
	if _auto:
		position_on_sea=position_on_sea.move_toward(_wish,dt*21.1)
	position_on_sea.x=clampf(position_on_sea.x,-14.,13.24)
	position_on_sea.z=clampf(position_on_sea.z,-1.68,13.11)
	if absf(position_on_sea.x)<4.4:
		position_on_sea.z=maxf(position_on_sea.z,4.882)
	var d:=BEAM_RADIUS
	selected=-1
	for i in 3:
		if safely_home[i]:continue
		var gap:=_boats[i].position.distance_to(position_on_sea)
		if gap<=d:
			d=gap
			selected=i
	if selected!=_already:
		if selected>=0:_ring(.491,1.29)
		_already=selected
		_lock_time=.0
	else:_lock_time+=dt
	if selected>=0:_miss=0.

func _move_fleet()->void:
	for i in 3:
		var craft:=_boats[i]
		var t:=_clock+.773*i
		var ratio:=.0
		var wake:=.0
		var v:Vector3=MOOR[i]-START[i]
		var idle:=Vector3(sin(t*.531)*.312,.0,sin(t*.77)*.225)
		if safely_home[i]:
			craft.position=MOOR[i]+idle*.21
		elif mode==Mode.REPLY and i==_aiming:
			ratio=smoothstep(.42,3.26,_stage)
			craft.position=_path_from.lerp(MOOR[i],ratio)
			wake=sin(PI*ratio)
		else:craft.position=START[i]+idle
		craft.rotation.y=-atan2(v.z,v.x)+.064*cos(t*.731)*(1.-wake)
		var hull:=craft.get_child(0) as Node3D
		hull.position.y=.069*sin(t*1.956)+.026*sin(t*3.561)+.055*wake
		hull.rotation.x=.038*sin(t*2.18)+.017*cos(t*3.)
		hull.rotation.z=.034*cos(t*1.481)+.027*wake
		var returning:bool=safely_home[i] or (mode==Mode.REPLY and i==_aiming)
		var fire:=Color("84ffd7") if returning else Color("ffd17d")
		var pulse:=1.4+2.3*pow(.5+.5*cos(t*4.1),3.) if not returning else 3.96
		_lamps[i].emission=fire
		_lamps[i].emission_energy_multiplier=pulse
		_glow[i].light_color=fire
		_glow[i].light_energy=pulse*.622
		_foam[i].set_shader_parameter("clock_step",t)
		_foam[i].set_shader_parameter("speed",wake)

func _close_up()->float:
	return smoothstep(.0,.81,_stage)*(1.-smoothstep(2.815,REPLY_TIME,_stage))

func _aim_camera()->void:
	var at:=Vector3(0.,20.112,24.648)
	var target:=Vector3(.0,4.146,3.711)
	var fov:=50.356
	if mode==Mode.OPEN:
		var u:=smoothstep(.65,2.3,_stage)
		at=Vector3(2.783,1.908,-5.147).lerp(at,u)+Vector3.RIGHT*5.166*sin(PI*u)
		target=Vector3(1.38,1.162,-3.52).lerp(target,u)
		fov=lerpf(37.,fov,u)
	elif mode==Mode.REPLY:
		var centre:=_boats[_aiming].position+Vector3.UP*1.418
		var zoom:=_close_up()
		var arc:=Vector3([-3.171,-5.221,-5.44][_aiming],2.717,[8.22,6.677,7.431][_aiming])
		arc=arc.rotated(Vector3.UP,(_stage-1.795)*.141)
		at=at.lerp(centre+arc,zoom)
		target=target.lerp(centre,zoom)
		fov=lerpf(fov,39.296,zoom)
	elif mode==Mode.HOME:
		var u:=smoothstep(.0,2.912,_stage)
		at=at.lerp(Vector3(-2.67+.99*sin(_stage*.336),9.155,26.486),u)
		target=target.lerp(Vector3(-.478,4.711,1.11),u)
		fov=lerpf(fov,47.661,u)
	_camera.position=at
	_camera.fov=fov
	_camera.look_at(_water.to_global(target),Vector3.UP)

func _process(dt:float)->void:
	if not _owned:return
	if not is_instance_valid(tower) or not is_instance_valid(_water) or not station.is_inside_tree():
		close()
		return
	_clock+=dt
	_stage+=dt
	_miss=maxf(.0,_miss-dt)
	if mode==Mode.OPEN and _stage>2.311:_search()
	if mode==Mode.REPLY:
		if _stage>.42 and not _echo:
			_echo=true
			_answer.stream=ANSWERS[_aiming]
			_answer.volume_db=REPLY_GAIN[_aiming]
			_answer.play()
		if _stage>REPLY_TIME:_arrived()
	_move_fleet()
	if mode==Mode.GUIDE:_steer(dt)
	var focus:=position_on_sea
	if mode==Mode.REPLY:focus=_boats[_aiming].position
	elif selected>=0:focus=focus.lerp(_boats[selected].position,smoothstep(.0,.358,_lock_time)*.82)
	if mode==Mode.HOME:
		focus=Vector3(7.393*sin(_stage*1.035+.49),WATER,8.745+2.43*cos(_stage*1.735))
	_spot.position=focus+Vector3.UP*.111
	_spot.visible=mode!=Mode.HOME
	var pulse:=.5+.5*cos(7.78*_stage) if mode==Mode.REPLY else .0
	_disc.set_shader_parameter("phase",_clock)
	_disc.set_shader_parameter("lock",float(selected>=0))
	_disc.set_shader_parameter("reply",pulse)
	tower.point_at_channel(_water.to_global(focus),pulse,_close_up() if mode==Mode.REPLY else .0)
	station.optic.rotation.x=-.175-.104*sin(_clock*.903)
	_aim_camera()
	queue_redraw()

func _point_on_screen(p:Vector3)->Vector2:
	return (_camera.unproject_position(_water.to_global(p))-position)/frame_ratio

func _name_position(i:int)->Vector2:
	var at:=_point_on_screen(_boats[i].position+Vector3.UP*[3.786,3.258,4.411][i])
	return Vector2(clampf(at.x,94.,1185.),clampf(at.y,144.,530.))

func _place_cursor(point:Vector2)->void:
	if mode!=Mode.GUIDE:return
	_wind=Vector2.ZERO
	_auto=true
	for i in 3:
		if safely_home[i]:continue
		var label:=_name_position(i)-point
		if (absf(label.x)<=63. and absf(label.y)<=32.) or _point_on_screen(_boats[i].position+Vector3.UP*.91).distance_to(point)<64.:
			_wish=_boats[i].position
			return
	var pixel:=position+point*frame_ratio
	var ray:=_camera.project_ray_normal(pixel)
	var eye:=_camera.project_ray_origin(pixel)
	if ray.y>-.05:return
	_wish=_water.to_local(eye+ray*((_water.global_position.y+WATER-eye.y)/ray.y))
	_wish.y=WATER

func _pointer(id:int,down:bool,p:Vector2)->void:
	if not down:
		if _drag==id:_drag=-1
		return
	if p.distance_to(EXIT)<35.:
		close()
		return
	if mode==Mode.HOME or (mode==Mode.GUIDE and Rect2(KEY_CENTER-Vector2(132,43),Vector2(264,86)).has_point(p)):
		_signal()
	elif mode==Mode.OPEN:_signal()
	elif mode==Mode.GUIDE:
		_drag=id
		_place_cursor(p)

func _input(e:InputEvent)->void:
	if not _owned:return
	get_viewport().set_input_as_handled()
	if e.device==InputEvent.DEVICE_ID_EMULATION and (e is InputEventMouse or e is InputEventScreenTouch):return
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		_pad=false
		_pointer(98,e.pressed,(e.position-position)/frame_ratio)
	elif e is InputEventMouseMotion and _drag==98:
		_place_cursor((e.position-position)/frame_ratio)
	elif e is InputEventScreenTouch:
		_touch=true
		_pad=false
		_pointer(e.index,e.pressed,(e.position-position)/frame_ratio)
	elif e is InputEventScreenDrag and _drag==e.index:
		_place_cursor((e.position-position)/frame_ratio)
	elif e is InputEventJoypadMotion:
		if e.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y]:
			var raw:float=e.axis_value
			if absf(raw)>.19:_pad=true
			_pan[e.axis]=clampf((absf(raw)-.19)/.81,0.,1.)*signf(raw)
	elif e is InputEventJoypadButton or e is InputEventKey:
		if e is InputEventKey and e.echo:return
		_pad=e is InputEventJoypadButton
		_touch=false
		var key:=int(e.button_index) if _pad else int(e.keycode)
		var keys:=[JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN] if _pad else [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]
		var pos:=keys.find(key)
		if pos>=0:
			if e.pressed:
				_held[key]=[Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN][pos]
			else:_held.erase(key)
			return
		if not e.pressed:return
		if (_pad and key==JOY_BUTTON_B) or (not _pad and key in [KEY_A,KEY_ESCAPE]):
			close()
		elif (_pad and key==JOY_BUTTON_A) or (not _pad and key in [KEY_S,KEY_SPACE,KEY_ENTER,KEY_KP_ENTER]):
			_signal()
		elif (_pad and key==JOY_BUTTON_Y) or (not _pad and key==KEY_H):
			_clean=not _clean

func _notification(what:int)->void:
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_held.clear()
		_pan=Vector2.ZERO
		_drag=-1

func _vessel(at:Vector2,accent:Color,r:=1.)->void:
	var dl:Array=[]
	for pt in [Vector2(-14,5),Vector2(14,5),Vector2(9,11),Vector2(-8,11)]:dl.append(at+pt*r)
	draw_colored_polygon(PackedVector2Array(dl),accent)
	draw_line(at+Vector2(.0,4.)*r,at-Vector2(.0,14.)*r,accent,1.61*r,true)
	draw_colored_polygon(PackedVector2Array([at+Vector2(-2,-13)*r,at+Vector2(-12,2)*r,at+Vector2(-2,2)*r]),accent)
	draw_colored_polygon(PackedVector2Array([at+Vector2(2,-8)*r,at+Vector2(10,2)*r,at+Vector2(2,2)*r]),accent)

func _draw()->void:
	if not _owned or not is_instance_valid(_water) or _clean:return
	if mode==Mode.OPEN:
		pill(Vector2(640,609),Vector2(299,54),INK_BLUE,GOLD,20)
		caption("定 潮 楼    ·    引 航" if zh else "TIDEWATCH",Vector2(640,609),22,GOLD)
		return
	if mode==Mode.REPLY:
		var t:String=(NAME_CN if zh else NAME_EN)[_aiming]
		var q:=Vector2(216.,622.)
		pill(q,Vector2(304,61),INK_BLUE,Color("ffe7b798"),24)
		_vessel(q+Vector2(-109,0),PIGMENT[_aiming],1.13)
		caption(("%s 号    ·    收到灯号" if zh else "%s    ·    Returning")%t,q+Vector2(17,0),19,MILK,208.)
		return
	pill(EXIT,Vector2(58,58),INK_BLUE,Color("fff1bf69"),28)
	for i in [-1.,1.]:
		draw_line(EXIT+Vector2(-7.6,-7.6*i),EXIT+Vector2(7.6,7.6*i),MILK,2.8,true)
	if mode==Mode.HOME:
		var box:=Vector2(283,118)
		pill(box,Vector2(492,151),INK_BLUE,Color("fff3ae96"),34,true,2)
		var stamp_at:=box+Vector2(-174,0)
		draw_circle(stamp_at,55,Color("bd4934"),true,-1.,true)
		orbit(stamp_at,49.,49.,GOLD,2.)
		orbit(stamp_at,44.,44.,GOLD,1.)
		_vessel(stamp_at,GOLD,1.784)
		for i in [-1.,1.]:
			star(stamp_at+Vector2(31.*i,-7.),4.,MILK)
		caption("三 船 平 安 归 港" if zh else "All hands home",box+Vector2(53,-36),26,GOLD)
		var message:=("已解锁「归港」  ·  P 合影  F 换框" if zh else "New frame  ·  P Photo   F Frame") if not known else ("三盏船灯，都回到了岸边。" if zh else "All three crews are safe in port.")
		caption(message,box+Vector2(53,2.),18,MILK,349.)
		caption(("轻触返回栈道" if _touch else ("A    返回栈道" if _pad else "S    返回栈道    ·    H    隐藏界面")) if zh else "Return to the quay",box+Vector2(53,38),16,AQUA,338.)
		return
	var title:=Vector2(199,72)
	pill(title,Vector2(292,63),INK_BLUE,Color("ebdeb57f"),28,true)
	_vessel(title+Vector2(-110,0),GOLD,1.29)
	caption("定潮楼  ·  引航" if zh else "Tidewatch",title-Vector2(17,1),21,MILK,134.)
	caption("%d / 3"%trips,title+Vector2(93,0),22,GOLD,69.)
	for i in 3:
		var hot:=selected==i
		var home:bool=safely_home[i]
		var ink:Color=AQUA if home or hot else PIGMENT[i]
		var plate:=_name_position(i)
		pill(plate,Vector2(114,39),ink if hot else INK_BLUE,ink,17)
		if not home:
			jewel(plate+Vector2(-36,0),6.,INK_BLUE if hot else ink)
		else:
			stroke([plate+Vector2(-43,0),plate+Vector2(-38,5),plate+Vector2(-31,-5)],ink,2.5)
		caption((NAME_CN if zh else NAME_EN)[i],plate+Vector2(8,0),18,INK_BLUE if hot else MILK,72.,false)
		if not home:
			var b:=plate+Vector2(0,20+2.*sin(_clock*4.))
			draw_colored_polygon(PackedVector2Array([b+Vector2(-5.,0.),b+Vector2(5.,0.),b+Vector2(.0,7.)]),ink)

	var aligned:=selected>=0
	var blurb:="方向键或拖动光圈，照向船身" if zh else "Drag the beam or use arrow keys"
	if _pad:blurb="左摇杆或方向键移动光圈" if zh else "Aim with the left stick"
	elif _touch:blurb="点一下船，或在海面上拖动光圈" if zh else "Tap a ship or drag on the water"
	if aligned:blurb=("已对准  %s 号" if zh else "Ready  ·  %s")%(NAME_CN if zh else NAME_EN)[selected]
	elif _miss>0.:blurb="船还在光圈外，再靠近一点" if zh else "Bring a ship inside the beam"
	pill(Vector2(333,646),Vector2(535,65),INK_BLUE,Color("d2faff70"),28,true)
	var logo:=Vector2(111,646)
	orbit(logo,18.,18.,AQUA,1.7)
	for i in 4:
		var p:=Vector2.RIGHT.rotated(i*PI*.5)
		draw_line(logo+p*13.,logo+p*24.,AQUA,2.,true)
	jewel(logo,5.,GOLD)
	caption(blurb,Vector2(366,646),22,AQUA if aligned else MILK,418.)
	pill(KEY_CENTER,Vector2(224,65),GOLD if aligned else INK_BLUE,Color("fff7d094"),32,true)
	var key:="" if _touch else ("A    " if _pad else "S    ")
	caption(key+("发出灯号" if zh else "Signal"),KEY_CENTER,22,INK if aligned else Color("dedfd7"),211.,not aligned)
