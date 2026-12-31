extends "res://scripts/coast/glass_canvas.gd"
## A private world over the field. The overworld and its cutscenes stay frozen
## from the choice screen until we restore the watch.
signal leave

enum Mode { CHOOSE, START, RUN, PAUSE, FINISH }
const R := preload("res://scripts/coast/regatta.gd")
const Scenery := preload("res://scripts/coast/regatta_scenery.gd")
const Rider := preload("res://scripts/coast/regatta_rider.gd")
const RECORDS := "user://coast_times.cfg"
const DARK := Color("092c3ee6")
const HONEY := Color("ffca55")
const SALMON := Color("fc744e")
const Guide := preload("res://scripts/coast/guide_voice.gd")
const CYAN := Color("51f7de")
const PAPER := Color("fff6df")
const CHOICE := Vector2(640.,555.)
const GO := Vector2(640.,648.)
const BOOST := Vector2(1163.,593.)
const EXIT := Vector2(1219.,57.)
const BACK := Vector2(640.,535.)
const RESET := Vector2(640.,456.)
const RESUME := Vector2(640.,377.)
const RETRY := Vector2(640.,472.)
const PICK := Vector2(640.,549.)
const HOME := Vector2(640.,626.)

var mode := Mode.CHOOSE
var track := R.new()
var coast: Scenery
var driver: Rider
var ready_to_drive := false
var result := 0.
var top_time := 0.
var record := false
var _course: SubViewportContainer
var _world: SubViewport
var _anim := 0.
var _count := .0
var _over := .0
var _pressed := false
var _tapping := {}
var _joy := false
var _touch := false
var _counter := 0
var _show_card := .0
var _card := ""
var _notice := ""
var _life := 0.
var _accent := GOLD
var _hot := 0
var _was_paused := false
var _owned := false
var _backdrop: Node3D
var _restore_visible := true
var _old_splits := PackedFloat32Array()
var _delta := .0
var _glints: Array[Array] = []
var _flash := 0.
var _quiet := false
var _score:AudioStreamPlayer
var _score_on:=false
const GLASS:=preload("res://assets/coast/sound/glass.wav")
const JET:=preload("res://assets/coast/sound/kite.wav")
const SPLASH:=preload("res://assets/coast/sound/skim.wav")
const SAIL:=preload("res://assets/coast/sound/loft.wav")
var _sounds_played:=0
var _leaving := false
static var _personal := {}
static var _loaded := false


func _ready() -> void:
	name = "TidalRelay"
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("coast_race")
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 90
	_quiet = OS.get_cmdline_user_args().has("--race-test")
	_touch = Controls.is_touch()
	_was_paused = get_tree().paused
	_owned = true
	get_tree().paused = true
	var scene := get_tree().current_scene
	if scene is Node3D and scene.is_ancestor_of(self):
		_backdrop = scene
		_restore_visible = _backdrop.visible
		_backdrop.hide()
	_course = SubViewportContainer.new()
	_course.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_course.show_behind_parent = true
	add_child(_course)
	_world = SubViewport.new()
	_world.own_world_3d = true
	if not Settings.mobile_web:
		_world.msaa_3d = Viewport.MSAA_2X
	_world.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_course.add_child(_world)
	get_viewport().size_changed.connect(_size_view)
	_size_view()
	if not _quiet:
		get_window().focus_exited.connect(_away)
	if not _quiet:_read_records()
	_get_best()
	coast = Scenery.new()
	_world.add_child(coast)
	coast.build(track)
	driver = Rider.new()
	_world.add_child(driver)
	driver.build(coast,track)
	_score_on=not _quiet or OS.get_cmdline_user_args().has("--sound-test")
	if _score_on:
		_score=AudioStreamPlayer.new()
		_score.stream=preload("res://assets/coast/sound/dragonfly.ogg")
		_score.bus=&"Music"
		_score.volume_db=-52.
		add_child(_score)
		_score.play()
		Guide.say(self,"race",Vector2(242.,203.),.652,114.)
	ready_to_drive = true
	queue_redraw()


func _restore() -> void:
	if _owned:
		_owned = false
		if is_instance_valid(_score):_score.stop()
		if is_instance_valid(_backdrop):
			_backdrop.visible = _restore_visible
		get_tree().paused = _was_paused


func _exit_tree() -> void:
	_restore()


func close() -> void:
	if _leaving: return
	_leaving = true
	hide()
	remove_from_group("coast_race")
	_restore()
	leave.emit()
	queue_free()


func _size_view() -> void:
	fit()
	var ratio := minf(1.,(981. if Settings.mobile_web else 1488.)/bounds.size.x)
	_world.size = Vector2i((bounds.size*ratio).round())
	_course.position = bounds.position
	_course.size = Vector2(_world.size)
	_course.scale = bounds.size/Vector2(_world.size)


static func times()->Array[float]:
	if not OS.get_cmdline_user_args().has("--race-test"):_read_records()
	var result:Array[float]=[]
	for i in 3:result.append(_personal.get(i,{}).get("time",0.))
	return result


static func _read_records() -> void:
	if _loaded or not SaveGame.enabled:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(RECORDS) != OK: return
	for id in 3:
		var section := "v1_"+str(id)
		var best = cfg.get_value(section,"time",0.)
		var history = cfg.get_value(section,"ghost",PackedFloat32Array())
		if not (best is float and best > 10. and best < 360.): continue
		if history is PackedFloat32Array and history.size() == int(R.END/4.):
			_personal[id] = {"time": best, "ghost": history}


func _get_best() -> void:
	var row:Dictionary = _personal.get(track.team,{})
	top_time = row.get("time",0.)
	_old_splits = row.get("ghost",PackedFloat32Array())


func _remember() -> void:
	result = track.time
	record = top_time <= 0. or result < top_time
	if not record: return
	_personal[track.team] = {"time":result,"ghost":track.stamps.duplicate()}
	if _quiet or not SaveGame.enabled: return
	var cfg := ConfigFile.new()
	for id in _personal:
		var section := "v1_"+str(id)
		cfg.set_value(section,"time",_personal[id].time)
		cfg.set_value(section,"ghost",_personal[id].ghost)
	if cfg.save(RECORDS) != OK:
		push_warning("Could not save relay times")


func _change(id: int) -> void:
	track = R.new(posmod(id,3))
	driver.switch_team(track.team)
	_get_best()
	_sfx("cursor")


func _sfx(cue: String) -> void:
	if not _quiet:
		UiKit.sfx(cue)


func _fx(sound:AudioStream,gain:float=-8.,pitch:float=1.)->void:
	if not _score_on:return
	# The field is paused beneath the race. Own the effect here so closing
	# the race always stops it, without altering any of the user's volumes.
	var hit:=AudioStreamPlayer.new()
	hit.bus=&"SFX"
	hit.stream=sound
	hit.volume_db=gain
	hit.pitch_scale=pitch
	add_child(hit)
	hit.finished.connect(hit.queue_free)
	hit.play()
	_sounds_played+=1


func go() -> void:
	track = R.new(track.team)
	_get_best()
	result = .0
	_over = .0
	record = false
	_pressed = false
	_tapping.clear()
	_glints.clear()
	mode = Mode.START
	_count = 2.85
	_counter = 0
	_hot = 0
	_show_card = .0
	_life = .0
	_delta = .0
	_flash = .0
	_sfx("menu_open")


func _away() -> void:
	if mode in [Mode.START,Mode.RUN]:
		_pause()


func _pause() -> void:
	if mode == Mode.PAUSE:
		mode = Mode.START if _count > .0 else Mode.RUN
	elif mode in [Mode.START,Mode.RUN]:
		mode = Mode.PAUSE
	_hot = 0
	_tapping.clear()
	_pressed = false
	_sfx("cursor")
	queue_redraw()


func _command(which: int) -> void:
	if which == 2:
		close()
	elif mode == Mode.PAUSE:
		if which == 0: _pause()
		else: go()
	elif which == 0:
		go()
	else:
		mode = Mode.CHOOSE
		_change(track.team)
		_hot = 0
		_glints.clear()
		_over = 0.

func _touch_event(at: Vector2,finger: int,action: String) -> void:
	if action == "up":
		_tapping.erase(finger)
		return
	if action == "drag":
		if _tapping.has(finger):
			var original: Vector2 = _tapping[finger]
			_tapping[finger].y = clampf((at.x-original.x)*.023,-1.,1.)
			if _touch and at.x < 301. and at.y > 502.:
				_tapping[finger].y = signf(at.x-180.)
		return
	if at.distance_to(EXIT) < 46.:
		if mode in [Mode.CHOOSE,Mode.FINISH]:
			close()
		else: _pause()
	elif mode == Mode.CHOOSE:
		if absf(at.x-CHOICE.x) < 226. and absf(at.y-CHOICE.y) < 47.:
			_change(track.team + (1 if at.x >= CHOICE.x else -1))
		elif absf(at.x-GO.x) < 164. and absf(at.y-GO.y) < 47.:
			go()
	elif mode in [Mode.FINISH,Mode.PAUSE]:
		var menu := [RETRY,PICK,HOME] if mode == Mode.FINISH else [RESUME,RESET,BACK]
		for i in 3:
			if absf(at.x-menu[i].x) < 190. and absf(at.y-menu[i].y) < 34.:
				_command(i)
				break
	elif BOOST.distance_to(at) < 102.:
		_pressed = true
	else:
		var turn := signf(at.x-180.) if _touch and at.x<301. and at.y>502. else .0
		_tapping[finger] = Vector2(at.x,turn)


func _input(e: InputEvent) -> void:
	if not ready_to_drive or _leaving or not visible: return
	get_viewport().set_input_as_handled()
	if e is InputEventScreenTouch or e is InputEventScreenDrag:
		if e.device == InputEvent.DEVICE_ID_EMULATION: return
		_touch = true
		var action := "drag" if e is InputEventScreenDrag else ("down" if e.pressed else "up")
		_touch_event((e.position-position)/frame_ratio,e.index,action)
		return
	if e is InputEventMouseButton or e is InputEventMouseMotion:
		if e.device == InputEvent.DEVICE_ID_EMULATION: return
		if e is InputEventMouseButton and e.button_index != MOUSE_BUTTON_LEFT: return
		var action := "drag" if e is InputEventMouseMotion else ("down" if e.pressed else "up")
		_touch_event((e.position-position)/frame_ratio,-1,action)
		return
	if not (e is InputEventKey or e is InputEventJoypadButton or e is InputEventJoypadMotion or e is InputEventAction): return
	if e.is_echo() or not e.is_pressed(): return
	_joy = (e is InputEventJoypadButton or e is InputEventJoypadMotion)
	_touch = false
	var key: int = e.keycode if e is InputEventKey else 0
	var ok := e.is_action_pressed("pk_ok") or e.is_action_pressed("pk_pause") or key == KEY_SPACE
	if e.is_action_pressed("pk_back") or e.is_action_pressed("wrist") or key == KEY_ESCAPE:
		if mode in [Mode.CHOOSE,Mode.FINISH]:
			close()
		else: _pause()
	elif mode == Mode.CHOOSE:
		if e.is_action_pressed("pk_left") or e.is_action_pressed("pk_prev"):
			_change(track.team-1)
		elif e.is_action_pressed("pk_right") or e.is_action_pressed("pk_next"):
			_change(track.team+1)
		elif ok:
			go()
	elif mode in [Mode.PAUSE,Mode.FINISH]:
		if ok:
			_command(_hot)
		elif key == KEY_R:
			go()
		elif e.is_action_pressed("pk_down") or e.is_action_pressed("pk_up"):
			_hot = posmod(_hot + (1 if e.is_action_pressed("pk_down") else -1),3)
			_sfx("cursor")
			queue_redraw()
	elif e.is_action_pressed("pk_pause") or key == KEY_P:
		_pause()
	elif ok or e.is_action_pressed("run") or e.is_action_pressed("pk_next"):
		_pressed = true


func _drive() -> float:
	var steer := Input.get_axis("move_left","move_right")
	for hold in _tapping.values():
		if absf(hold.y) > absf(steer):
			steer = hold.y
	return steer


func _sector() -> void:
	_card = String((R.NAME_ZH if zh else R.NAME_EN)[track.stage])
	_show_card = 1.356
	_flash = .243
	if track.stage==1:_fx(SPLASH,-4.)
	elif track.stage==2:
		_fx(SAIL,-4.,.81)
		if _score_on:Guide.say(self,"air",Vector2(640.,525.),.323,27.)
	else:_fx(JET,-5.7,1.063)


func _tell(note: String, col: Color, duration:=.76) -> void:
	_notice = note
	_accent = col
	_life = duration


func _event(event: Dictionary) -> void:
	match event.key:
		"grow":
			var mon: String = R.TRAILS[track.team][track.form]
			_tell(("进化为 " if zh else "Evolved into ")+LocalLanguage.text(mon),GOLD,1.229)
			_flash = .309
			if not _quiet: Audio.cry(mon,null,1.,-10.)
		"sector":
			_sector()
		"finish":
			_remember()
			_over = 0.
			_hot = 0
			mode = Mode.FINISH
			if _score_on and record:Guide.say(self,"record",Vector2(168.,360.),.51,15.)
			_sfx("menu_open")
		"gem","ring","break":
			var color := CYAN if event.key == "gem" else GOLD
			var at := bounds.position+driver.camera.unproject_position(driver._root.global_position+Vector3.UP*.73)*_course.scale
			for j in 12:
				_glints.append([at,Vector2.from_angle(j*2.4+_anim)*(164.+((j*71)%169)),.0,color])
			if event.key=="break":
				_fx(SAIL,-7.,1.37)
			else:
				_fx(GLASS,-7.9 if event.key=="ring" else -11.2,.954+minf(8.,track.streak)*.038)
			if _life > .76: return
			if event.key == "ring":
				_tell("穿环加速" if zh else "Ring boost",GOLD)
			elif event.key == "break":
				_tell("突破" if zh else "Clear",CYAN)
			elif event.perfect:
				_tell("精准" if zh else "Perfect",CYAN,.42)
		"hit":
			_fx(SPLASH if track.stage==1 else SAIL,-6.,.618)
			_tell("撞击减速" if zh else "Slowed down",SALMON)
		"surge":
			_tell("疾驰" if zh else "Surge",GOLD)
			_fx(JET,-3.5,1.12)


func _process(dt: float) -> void:
	if not ready_to_drive or _leaving:return
	if _score_on:
		var volume:=.677 if mode==Mode.RUN else (.177 if mode==Mode.PAUSE else .394)
		_score.volume_linear=lerpf(_score.volume_linear,volume,1.-exp(-dt*5.2))
	if mode==Mode.PAUSE:return
	_anim += dt
	_flash = maxf(.0,_flash-dt)
	_life = maxf(.0,_life-dt)
	_show_card = maxf(.0,_show_card-dt)
	match mode:
		Mode.START:
			_count = maxf(.0,_count-dt)
			if _count <= .0:
				mode = Mode.RUN
				if _score_on:_score.play()
				_sector()
			elif ceili(_count) != _counter:
				_counter = ceili(_count)
				_sfx("cursor")
		Mode.RUN:
			track.step(dt,_drive(),_pressed)
			_pressed = false
			for event in track.events:
				_event(event)
			var index := track.stamps.size()-1
			if index >= 0 and index < _old_splits.size():
				_delta = track.stamps[index]-_old_splits[index]
		Mode.FINISH:
			_over += dt
	for i in range(_glints.size()-1,-1,-1):
		_glints[i][2] += dt
		if _glints[i][2] >= .59:
			_glints.remove_at(i)
	var intro := 1. if mode == Mode.CHOOSE else smoothstep(.05,2.64,_count)
	var victory := smoothstep(.0,1.885,_over) if mode == Mode.FINISH else .0
	driver.pose(track,_anim,dt,intro,victory)
	coast.update_view(track,_anim,dt)
	queue_redraw()

func _draw() -> void:
	if not ready_to_drive:return
	if mode==Mode.CHOOSE:
		_choose_screen()
		_cross()
		return
	if mode==Mode.FINISH:
		_results()
		return
	_vignette()
	_checkpoints()
	_timer()
	_runner()
	_speed()
	_boost()
	if mode==Mode.START:
		var u := fposmod(_count,1.)
		var txt:= str(maxi(ceili(_count),1))
		lens(Vector2(640,250),Vector2(62.,62.),Color(DARK,.59))
		orbit(Vector2(640,250),66.+u*21.,66.+u*21.,Color(GOLD,.898*u),3.)
		caption(txt,Vector2(640,246),78,GOLD,100.)
	elif track.time < 4.83 and not _touch:
		pill(Vector2(640,664),Vector2(420,42),Color(DARK,.85),Color(MILK,.27))
		caption(("←  →    转向      ·      空格    加速      ·      Esc    暂停" if zh else "←  →   Steer      ·      Space   Boost      ·      Esc   Pause") if not _joy else ("左摇杆   转向       X   加速      Start   暂停" if zh else "Stick   Steer       X   Boost       Start   Pause"),Vector2(640,664),17,MILK,383.)
	if _touch:
		for side in [-1.,1.]:
			_arrow(Vector2(180.+side*54.,584.),side,44.)
	_cross()
	if _show_card>0.:
		var y:=134.-18.*maxf(.0,_show_card-1.09)
		var at:=Vector2(640.,y)
		pill(at,Vector2(236.,51.),Color("092e3ac2"),Color(GOLD,.86))
		caption("0%d   /    %s" % [track.stage+1,_card],at,26,GOLD,213.)
	if _life>0.:
		caption(_notice,Vector2(640,411.-sin(_life*2.)*18.),24,_accent,360.)
	if track.hurt>0.:
		draw_rect(bounds,Color(SALMON,.124*track.hurt))
	if mode==Mode.PAUSE:_pause_panel()

func _cross() -> void:
	draw_circle(EXIT,26.,DARK,true,-1.,true)
	orbit(EXIT,25.,25.,Color(MILK,.74),1.5)
	if mode in [Mode.CHOOSE,Mode.FINISH]:
		for sign_side in [-1.,1.]:
			draw_line(EXIT+Vector2(-7,7*sign_side),EXIT+Vector2(7,-7*sign_side),PAPER,3.,true)
	else:
		for side in [-1.,1.]:
			draw_line(EXIT+Vector2(side*5.,8.),EXIT+Vector2(side*5.,-8.),PAPER,4.,true)

func _arrow(at: Vector2,side: float,rad:=29.) -> void:
	draw_circle(at,rad,DARK,true,-1.,true)
	orbit(at,rad-.72,rad-.72,Color(MILK,.68),1.35)
	stroke([at+Vector2(-.109*rad*side,-.34*rad),at+Vector2(.193*rad*side,.0),at+Vector2(-.109*rad*side,.34*rad)],MILK,3.65)

func _stripe(y: float, x: float, width: float, tint: Color) -> void:
	for j in range(5):
		var h := width/6.
		var a:=Vector2(x+j*h,y)
		draw_colored_polygon(PackedVector2Array([a,a+Vector2(5,-8),a+Vector2(h,-8),a+Vector2(h-5,0)]),Color(tint,.22+.178*j))

func _button(label: String,pt: Vector2,selected: bool, extent:=Vector2(326,59)) -> void:
	pill(pt,extent,HONEY if selected else Color("123f51f5"),PAPER if selected else Color(JADE,.33),26,true,2)
	caption(label,pt,23,INK if selected else MILK,extent.x-68.,false)
	if selected:
		for side in [-1.,1.]:
			jewel(pt+Vector2(side*(extent.x*.5-29.),0),5.3,INK,1.198)

func _choose_screen() -> void:
	for i in 19:
		var col:=Color("072b3f")
		col.a=.031-i*.0016
		draw_rect(Rect2(bounds.position,Vector2(bounds.size.x,236.-i*11.)),col)
		draw_rect(Rect2(Vector2(bounds.position.x,bounds.end.y-314.+i*14.),Vector2(bounds.size.x,314.-i*14.)),col)
	var at:=Vector2(640.,58.)
	pill(at,Vector2(293,36),DARK,Color(JADE,.78),19)
	caption("沿 岸 限 时 赛    /    1,320 m" if zh else "COASTAL TRIAL   /   1,320 m",at,16,JADE,244.)
	caption("潮 汐 接 力" if zh else "TIDE RELAY",Vector2(640.,125.),57,MILK,620.)
	for sign_side in [-1.,1.]:
		_stripe(134.,425. if sign_side<0. else 794.,76.,HONEY)
	var route_name: String="花堤     ›     镜海     ›     云津" if zh else "Blossom Road     ›     Mirror Bay     ›     Cloud Pass"
	caption(route_name,Vector2(640.,179.),20,MILK,520.)
	pill(CHOICE,Vector2(302,63),DARK,R.COLOR[track.team],31,true,2)
	caption(LocalLanguage.text(R.TRAILS[track.team][0]),CHOICE+Vector2(0,-6),25,MILK,243.)
	for j in 3:
		var pos:=CHOICE+Vector2((j-1)*17.,19.)
		draw_circle(pos,4.5 if j==track.team else 3.,R.COLOR[j] if j==track.team else Color(MILK,.36),true,-1.,true)
	for s in [-1.,1.]:
		_arrow(CHOICE+Vector2(s*191.,0.),s)
	var ok:=("出发" if zh else "Start") if _touch else (("A   出发" if zh else "A   Start") if _joy else ("Enter   出发" if zh else "Enter   Start"))
	_button(ok,GO,true,Vector2(272,61))
	if top_time>0.:
		caption(("个人最佳   " if zh else "BEST   ")+ R.stamp(top_time),Vector2(640.,492.),19,GOLD,279.)
	var hint := Vector2(211.,606.)
	pill(hint,Vector2(325,136),Color("092b3ecc"),Color(MILK,.4),26)
	for j in 3:
		var u:=hint+Vector2(-126.,(j-1)*36.)
		if j==0:
			jewel(u,7.5,JADE,1.46)
		elif j==1:orbit(u,9.33,9.33,GOLD,2.72)
		else:
			stroke([u+Vector2(-7,7),u+Vector2(0,-7),u+Vector2(7,7),u+Vector2(-7,7)],SALMON,2.8)
		var notes:=["拾取晶石，触发两次进化","穿过金环，获得加速","避开红白路障和浮标"] if zh else ["Gems unlock two evolutions","Gold rings give a speed boost","Dodge striped barriers and buoys"]
		caption(notes[j],hint+Vector2(17.,(j-1)*36.),17,MILK,245.,false)
	var prompt := ["←  →    选择伙伴","空格    释放加速","Esc     暂停"] if zh else ["←  →   Pick a partner","Space   Boost","Esc   Pause"]
	if _touch:prompt=["点击箭头选择伙伴","左右滑动转向","点击右下角加速"] if zh else ["Tap arrows to select","Drag to steer","Tap the surge disc"]
	elif _joy:prompt=["方向键    选择伙伴","X    释放加速","Start    暂停"] if zh else ["D-pad    Choose","X    Boost","Start    Pause"]
	var pt:=Vector2(1081,606)
	pill(pt,Vector2(284.,136.),Color("092b3ecc"),Color(MILK,.4),27)
	for j in 3:caption(prompt[j],pt+Vector2(0,(j-1)*36.),17,MILK if j!=1 else GOLD,245.,false)

func _vignette() -> void:
	if track.turbo>.0:
		var amount:=smoothstep(.0,.25,track.turbo)
		for i in 57:
			var a:=i*2.39996+.028*sin(i*3.831)
			var delta:=Vector2.from_angle(a)
			var corner:=minf(681./maxf(.01,absf(delta.x)),390./maxf(.01,absf(delta.y)))
			var f:=fposmod(i*.212+_anim*(1.621+.14*sin(i)),1.)
			var p:=Vector2(640,348)+delta*corner*(.59+.86*f)
			draw_line(p,p+delta*corner*.205,Color(JADE if i%4==0 else MILK,(.05+.53*f)*amount),1.1+f*2.1,true)
	for glint in _glints:
		var elapsed:=float(glint[2])
		var point: Vector2 = glint[0]+glint[1]*elapsed+Vector2(0.,elapsed*elapsed*131.)
		star(point,(1.-elapsed/.59)*8.,Color(glint[3],1.-elapsed/.59))
	if _flash>.012:draw_rect(bounds,Color(CYAN,_flash*.51))

func _checkpoints() -> void:
	var at:=Vector2(636.,49.)
	pill(at,Vector2(453.,50.),Color("08283abb"),Color(MILK,.37),24)
	for j in 3:
		var x:=at.x+(j-1)*143.
		var left:=float([0.,R.SURF,R.SKY][j])
		var right:=float([R.SURF,R.SKY,R.END][j])
		var f:=clampf(inverse_lerp(left,right,track.distance),0.,1.)
		var a:=Vector2(x-64.5,at.y+10.)
		draw_line(a,a+Vector2.RIGHT*129.,Color(MILK,.28),4.,true)
		if f>.0001:
			draw_line(a,a+Vector2.RIGHT*129.*f,R.COLOR[j],4.,true)
		if j==track.stage:
			jewel(a+Vector2.RIGHT*129.*f,5.,MILK,1.281)
		caption(String((R.NAME_ZH if zh else R.NAME_EN)[j]),Vector2(x,at.y-7.),15,MILK if j==track.stage else Color(MILK,.771),124.,false)

func _timer() -> void:
	var p:=Vector2(1049.,62.)
	pill(p,Vector2(235.,78.),DARK,Color(MILK,.48),27)
	caption(R.stamp(track.time),p+Vector2(0,-12),27,MILK,210.,false)
	caption("%04d  /  1320 m" % floori(track.distance),p+Vector2(0,17),16,GOLD,198.,false)
	if _old_splits.size()>0 and track.distance>=5.:
		var q:=p+Vector2(0,64)
		pill(q,Vector2(142,31),DARK)
		caption("%+.2f s" % _delta,q,16,CYAN if _delta<=0. else SALMON,117.,false)

func _runner() -> void:
	var p:=Vector2(159.,68.)
	var accent: Color=R.COLOR[track.team]
	pill(p,Vector2(271.,88.),DARK,Color(accent,.9),27,true,2)
	var label:=LocalLanguage.text(R.TRAILS[track.team][track.form])
	caption(label,p+Vector2(-19.,-17.),22,MILK,155.,false)
	for i in 3:
		jewel(p+Vector2(-111.+i*9.,-15.),4.,accent if i<=track.form else Color(MILK,.22),2.3)
	caption("Lv. %d" % (track.form+1),p+Vector2(87.,-19.),16,accent,69.,false)
	jewel(p+Vector2(-109,17),6.5,CYAN,1.47)
	var number:=track.shards
	var ratio:=1.
	var readout:="MAX"
	if track.form<2:
		ratio=float(number)/R.THRESHOLD[track.form]
		readout="%s/%s" % [number,R.THRESHOLD[track.form]]
	caption(readout,p+Vector2(84.,17.),16,accent,69.,false)
	var line:=p+Vector2(-93.,17.)
	draw_line(line,line+Vector2.RIGHT*135.,Color(MILK,.26),7.,true)
	if ratio>0.:
		draw_line(line,line+Vector2.RIGHT*135.*ratio,accent,7.,true)
	if track.streak>=3:
		var a:=Vector2(113,139)
		pill(a,Vector2(156,36),DARK)
		caption(("%02d   连击" if zh else "%02d   CHAIN")%track.streak,a,17,GOLD,137.,false)

func _speed() -> void:
	var pt:=Vector2(138.,586.)
	if _touch:pt=Vector2(125.,439.)
	draw_circle(pt,96.,Color(DARK,.91),true,-1.,true)
	var dial:=clampf(track.speed*3.6/180.,0.,1.)
	orbit(pt,89.,89.,Color(MILK,.631),1.31)
	orbit(pt,79.,79.,Color(MILK,.29),6.5,.812*PI,PI*1.376)
	if dial>.0:orbit(pt,79.,79.,HONEY if track.turbo>.0 else CYAN,6.5,PI*.812,PI*1.376*dial)
	for i in 37:
		var d:=Vector2.from_angle(PI*.812+PI*1.376*float(i)/36.)
		draw_line(pt+d*68.,pt+d*(56. if i%6==0 else 64.),GOLD if i>26 else MILK,2.8 if i%6==0 else 1.,true)
	var tip:=pt+Vector2.from_angle(PI*(.812+1.376*dial))*79.
	draw_circle(tip,5.3,MILK,true,-1.,true)
	caption("%03d"%roundi(track.speed*3.6),pt+Vector2(0,3),44,MILK,110.,false)
	caption("km/h",pt+Vector2(0,39),16,JADE,74.,false)
	_stripe(pt.y+67.,pt.x-29.,75.,HONEY if track.turbo>.0 else JADE)

func _boost() -> void:
	var ok:=track.charge>=R.PRICE
	var col:=GOLD if ok else Color("9bbbbb")
	draw_circle(BOOST,79.,DARK,true,-1.,true)
	orbit(BOOST,75.,75.,Color(MILK,.28),4.6)
	if track.charge>.001:
		orbit(BOOST,75.,75.,col,6.1,-PI*.5,TAU*track.charge/100.)
	for k in 3:
		var side:=Vector2.from_angle(-PI*.5+TAU*k/3.)
		draw_line(BOOST+side*67.,BOOST+side*81.,INK,3.6,true)
	for j in 2:
		var at:=BOOST+Vector2(0,-19.+j*14.)
		stroke([at+Vector2(-21.,5.),at+Vector2(0.,-9.),at+Vector2(21.,5.)],col,7.)
	var key:="X" if _joy else ("空格" if zh else "Space")
	caption(("加速" if zh else "SURGE") if _touch else key,BOOST+Vector2(0,31),19,MILK,91.,false)
	if track.turbo>.0:
		caption("%.1fs"%track.turbo,BOOST-Vector2(0,106),23,GOLD,110.)

func _pause_panel() -> void:
	draw_rect(bounds,Color("04182886"))
	pill(Vector2(640,364),Vector2(493,508),DARK,Color(JADE,.65),42,true,2)
	caption("暂 停" if zh else "PAUSED",Vector2(640,177),41,PAPER)
	caption(R.stamp(track.time),Vector2(640,234),30,JADE)
	var sec: String = (R.NAME_ZH if zh else R.NAME_EN)[track.stage]
	caption("%s     ·     %d / %d m" % [sec,floori(track.distance),int(R.END)],Vector2(640,282),22,GOLD)
	var labels := ["继续比赛","重新出发","返回腕表"] if zh else ["Resume","Restart","Back to watch"]
	for i in 3:
		_button(labels[i],[RESUME,RESET,BACK][i],_hot==i,Vector2(368,61))


func _results() -> void:
	if _over < 1.5:
		var u := smoothstep(.0,.37,_over)
		var here := Vector2(640.,143.-30.*u)
		pill(here,Vector2(376.,84.),DARK,HONEY,41)
		caption("抵 达 终 点" if zh else "FINISH",here,43,PAPER,319.)
		return
	draw_rect(bounds,Color("08213953"))
	pill(Vector2(640,357),Vector2(592,662),Color("082735ea"),Color(MILK,.73),42,true,2)
	var rank := 0
	while rank < 3 and result > R.MEDALS[rank]:
		rank += 1
	var tint: Color = [HONEY,Color("cce7ff"),Color("ffb380"),JADE][rank]
	var award: String = (["金牌","银牌","铜牌","完赛"] if zh else ["GOLD","SILVER","BRONZE","CLEAR"])[rank]
	var banner := ("潮 汐 接 力    /    " if zh else "TIDE RELAY    /    ")+award
	caption(banner,Vector2(640,74),25,tint,365.)
	for s in [-1.,1.]:
		star(Vector2(640.+s*155.,73.),12.3,tint)
	caption(R.stamp(result),Vector2(640,140),58,PAPER,415.)
	var previous := ("个人最佳    " if zh else "Best    ")+R.stamp(top_time)
	if record:
		previous = "个人新纪录" if zh else "New personal best"
		if top_time > 0.: previous += "    −%.2f s" % (top_time-result)
	pill(Vector2(640,204),Vector2(313,43),Color("245461"),Color(JADE,.55),21)
	caption(previous,Vector2(640,204),20,JADE,278.)
	var times := [track.splits[0],track.splits[1]-track.splits[0],result-track.splits[1]]
	var stats := ["晶石","金环","最高连击"] if zh else ["Crystals","Rings","Best chain"]
	var totals := [str(track.shards),str(track.gates)+"/9",str(track.best_streak)]
	for j in 3:
		var x := 640.+(j-1)*160.
		var label: String = (R.NAME_ZH if zh else R.NAME_EN)[j]
		caption(label,Vector2(x,258.),18,R.COLOR[j],151.,false)
		caption("%.2f s"%times[j],Vector2(x,291.),26,MILK,138.,false)
		caption(stats[j],Vector2(x,351.),17,tint,133.,false)
		caption(totals[j],Vector2(x,384.),26,MILK,138.,false)
	draw_line(Vector2(411,322),Vector2(869,322),Color(MILK,.26),1.,true)
	var labels := ["再跑一次","更换伙伴","返回腕表"] if zh else ["Try again","Change partner","Back to watch"]
	for i in 3:
		_button(labels[i],[RETRY,PICK,HOME][i],_hot==i,Vector2(366,59))
	_cross()
