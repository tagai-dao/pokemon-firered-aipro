extends "res://scripts/coast/glass_canvas.gd"
## A real-world close-up of the hand press. Three squeezes always make a
## drink. Timing only affects its rating, so no visitor can get stuck.
signal finished
enum Phase {CHOOSE, STROKE, POUR, SERVE}
const CN:=["橙花蜜","青柚露","桃花冰"]
const EN:=["Citrus","Pomelo","Peach"]
const COLORS:=[Color("ffb339"),Color("b3de5b"),Color("fe8a72")]
const MINT:=Color("fff6d9")
const Guide:=preload("res://scripts/coast/guide_voice.gd")
const PANEL:=Vector2(997.,332.)
const ACTION:=Vector2(995.,542.)
const EXIT:=Vector2(1200.,85.)
const INSPECT:=Vector2(995.,617.)
const CENTRE:=Vector3(.059,1.181,.38)
var cart:Node3D
var phase:=Phase.CHOOSE
var flavour:=0
var count:=0
var score:=0
var _sign:=1.
var _needle:=.0
var _target:=.0
var _window:=.131
var _timer:=.0
var _t:=.0
var _hint:=.0
var _sun:=false
var _shining:=false
var _owned:=false
var _closing:=false
var _camera:Camera3D
var _base:Camera3D
var _hud:CanvasLayer
var _hidden:Array[Node3D]=[]
var _has_seen:=false
var _turn:=.0
var _tilt:=.0
var _old_menu:=false
var inspecting:=false
var _closeup:=.0
var _look:=Vector2(.246,.363)
var _toward:=Vector2(.246,.363)
var _pointer_id:=-1
var _point:=Vector2.ZERO
var _click:=false
var _poured:=false
var _landed:=false

func _ready()->void:
	name="CitrusPress"
	_hud=Game.get_hud()
	_old_menu=Game.menu_open
	Game.menu_open=true
	_hud.set_overworld_hud_visible(false)
	_base=get_viewport().get_camera_3d()
	z_index=95
	add_to_group("coast_press")
	mouse_filter=Control.MOUSE_FILTER_STOP
	fit()
	get_viewport().size_changed.connect(fit)
	_camera=Camera3D.new()
	_camera.fov=43.
	_camera.near=.03
	_camera.far=418.
	_camera.environment=_base.environment
	cart.add_child(_camera)
	_owned=true
	cart.art.show()
	for label in cart.labels:label.show()
	for actor in [Game.get_player()]+get_tree().get_nodes_in_group("companion"):
		if is_instance_valid(actor) and actor.visible and actor.global_position.distance_to(cart.global_position)<5.:
			_hidden.append(actor)
			actor.hide()
	cart.change(flavour)
	cart.set_press(.0,.0,.0,.0,false)
	_start_angle()
	_camera.make_current()
	UiKit.sfx("menu_open")


func _start_angle()->void:
	_camera.position=Vector3(.161,1.67,2.17)
	_camera.look_at(cart.to_global(Vector3(.221,1.313,.039)),Vector3.UP)


func _restore()->void:
	if not _owned:return
	_owned=false
	if is_instance_valid(cart):cart.set_press(.0,.0,.0,.0,false)
	if is_instance_valid(_base) and _base.is_inside_tree():_base.make_current()
	if is_instance_valid(_camera):_camera.queue_free()
	for actor in _hidden:
		if is_instance_valid(actor):actor.show()
	_hidden.clear()
	if is_instance_valid(_hud) and _hud.is_inside_tree():_hud.set_overworld_hud_visible(true)
	Game.menu_open=_old_menu


func _exit_tree()->void:
	if _owned:
		_restore()
		finished.emit()


func close()->void:
	if _closing:return
	_closing=true
	UiKit.sfx("cancel")
	_restore()
	hide()
	finished.emit()
	queue_free()


func _pick(d:int)->void:
	if phase!=Phase.CHOOSE:return
	flavour=posmod(flavour+d,3)
	cart.change(flavour)
	UiKit.sfx("cursor")


func _next()->void:
	_target=[.643,.327,.738][(count+flavour)%3]
	_window=.162-float(count)*.024
	_sign=1. if _target>.5 else -1.
	_needle=.0 if _sign>0. else 1.
	_timer=.0
	phase=Phase.STROKE


func _play(source:AudioStream,level:float,pitch:float)->void:
	var sound:=AudioStreamPlayer.new()
	sound.bus=&"SFX"
	sound.stream=source
	sound.volume_db=level
	sound.pitch_scale=pitch
	add_child(sound)
	sound.finished.connect(sound.queue_free)
	sound.play()


func _act()->void:
	if _t<.238 or _closing:return
	match phase:
		Phase.CHOOSE:
			_has_seen=Game.flags.get("coast_juice_"+str(flavour),false)
			_next()
			UiKit.sfx("confirm")
			Guide.say(self,"squeeze",Vector2(401,606),.07,102.)
		Phase.STROKE:
			if _timer<.116:return
			_sun=absf(_needle-_target)<=_window
			if _sun:score+=1
			phase=Phase.POUR
			_timer=.0
			_hint=.662
			_shining=false
			_poured=false
			_play(preload("res://assets/coast/sound/lever.wav"),-6.,.928+.074*count)
		Phase.SERVE:
			if _timer>.59:close()


func _serve()->void:
	phase=Phase.SERVE
	_timer=.0
	Game.flags["coast_juice_"+str(flavour)]=true
	if score==3:Game.flags["coast_juice_star_"+str(flavour)]=true
	_play(preload("res://assets/coast/sound/ice.wav"),-4.36,.978+.034*flavour)
	Guide.say(self,"serve",Vector2(384,593),.285,9.,true)


func _process(dt:float)->void:
	if _closing:return
	_t+=dt
	_timer+=dt
	_hint=maxf(_hint-dt,.0)
	var amount:=.0
	var flow:=.0
	var fill:=count/3.
	var offer:=.0
	if phase==Phase.STROKE:
		# The target grows gradually as the player waits.
		var travel:=_timer*(.857+count*.121)
		_needle=1.-absf(fposmod(travel,2.)-1.)
		if _sign<0.:_needle=1.-_needle
		_window=minf(.285,_window+maxf(_timer-3.,.0)*dt*.023)
	elif phase==Phase.POUR:
		amount=smoothstep(.0,.253,_timer)*(1.-smoothstep(.321,.636,_timer))
		flow=smoothstep(.083,.194,_timer)*(1.-smoothstep(.448,.61,_timer))
		fill+=smoothstep(.117,.62,_timer)/3.
		if _timer>.091 and not _poured:
			_poured=true
			_play(preload("res://assets/coast/sound/squeeze.wav"),-5.,.993+count*.074)
		if _timer>.181 and not _shining:
			_shining=true
			_play(preload("res://assets/coast/sound/glass.wav"),-12. if _sun else -19.,(.863+count*.12) if _sun else .7)
		if _timer>=.738:
			count+=1
			if count<3:_next()
			else:_serve()
	elif phase==Phase.SERVE:
		offer=smoothstep(.0,.643,_timer)
		if _timer>.57 and not _landed:
			_landed=true
			_play(preload("res://assets/coast/sound/tray.wav"),-1.,1.)
		if inspecting:
			_turn_drink(Input.get_vector("pk_left","pk_right","pk_up","pk_down")*dt*1.167)
	cart.set_press(amount,flow,fill,offer,phase==Phase.SERVE)
	var move:=smoothstep(.0,.678,_t)
	var u:=.0 if phase==Phase.CHOOSE else 1.
	_turn=lerpf(_turn,u,1.-exp(-dt*6.21))
	_tilt=lerpf(_tilt,offer,1.-exp(-dt*6.3))
	var focus:=Vector3(.217,1.318,.093).lerp(Vector3(.103,1.32,.128),_turn)
	focus=focus.lerp(Vector3(.185,1.174,.381),_tilt)
	var eye:=Vector3(.09+.051*cos(_t*.724),1.636,2.281-.343*move).lerp(Vector3(-.155,1.584,1.534),_turn)
	eye=eye.lerp(Vector3(.184,1.491,1.242),_tilt)
	_camera.fov=43.-7.3*move-3.71*_turn-5.31*_tilt
	_closeup=move_toward(_closeup,1. if inspecting else .0,dt*2.263)
	if _closeup>.0:
		var zoom:=smoothstep(.0,1.,_closeup)
		_look=_look.lerp(_toward,1.-exp(-dt*13.7))
		var around:=Vector3(sin(_look.x)*cos(_look.y),sin(_look.y),cos(_look.x)*cos(_look.y))
		eye=eye.lerp(CENTRE+around*.831,zoom)
		focus=focus.lerp(CENTRE,zoom)
		_camera.fov=lerpf(_camera.fov,25.364,zoom)
	_camera.position=eye
	_camera.look_at(cart.to_global(focus),Vector3.UP)
	queue_redraw()

func _turn_drink(movement:Vector2)->void:
	_toward+=movement
	_toward.x=clampf(_toward.x,-.814,.826)
	_toward.y=clampf(_toward.y,.059,1.076)


func _admire(yes:bool)->void:
	if phase!=Phase.SERVE or _timer<.59:return
	inspecting=yes
	if yes:
		_toward=Vector2(.246,.363)
		_look=_toward
	else:_pointer_id=-1
	for item in get_tree().get_nodes_in_group("guide_caption"):
		if is_ancestor_of(item):item.visible=not inspecting
	queue_redraw()


func _input(e:InputEvent)->void:
	if _closing:return
	get_viewport().set_input_as_handled()
	if e is InputEventKey and (not e.pressed or e.echo):return
	if phase==Phase.SERVE:
		if (e is InputEventKey and e.keycode==KEY_H) or (e is InputEventJoypadButton and e.pressed and e.button_index==JOY_BUTTON_Y):
			_admire(not inspecting)
			return
		if inspecting and (e.is_action_pressed("pk_back") or (e is InputEventKey and e.keycode==KEY_ESCAPE)):
			_admire(false)
			return
		if inspecting and (e is InputEventMouseMotion or e is InputEventScreenDrag):
			var source:int=e.index if e is InputEventScreenDrag else 92
			if source==_pointer_id:
				var to:Vector2=get_global_transform_with_canvas().affine_inverse()*e.position
				var shift:=_point-to
				if not _click or shift.length()>6.:
					_turn_drink(shift*.0034)
					_point=to
					_click=false
			return
	if e is InputEventMouseButton or e is InputEventScreenTouch:
		if e is InputEventMouseButton and e.button_index!=MOUSE_BUTTON_LEFT:return
		if phase==Phase.SERVE and _timer>=.59:
			var source:int=e.index if e is InputEventScreenTouch else 92
			var pt:Vector2=get_global_transform_with_canvas().affine_inverse()*e.position
			if not e.pressed and source==_pointer_id:
				_pointer_id=-1
				if _click:_admire(false)
				return
			if e.pressed and (inspecting or pt.x<774. or Rect2(INSPECT-Vector2(168,32),Vector2(336,64)).has_point(pt)):
				_point=pt
				_pointer_id=source
				_click=inspecting
				if not inspecting:_admire(true)
				return
		if not e.pressed or (e is InputEventMouseButton and e.button_index!=MOUSE_BUTTON_LEFT):return
		var p:Vector2=get_global_transform_with_canvas().affine_inverse()*e.position
		if p.distance_to(EXIT)<38.:close()
		elif phase==Phase.CHOOSE and p.y>234 and p.y<381 and p.x>802:
			if p.x<934:_pick(-1)
			elif p.x>1059:_pick(1)
			else:_act()
		elif phase==Phase.STROKE or Rect2(ACTION-Vector2(200,72),Vector2(400,132)).has_point(p):
			_act()
		return
	if e.is_action_pressed("pk_back") or (e is InputEventKey and e.keycode==KEY_ESCAPE):close()
	elif e.is_action_pressed("pk_left"):_pick(-1)
	elif e.is_action_pressed("pk_right"):_pick(1)
	elif e.is_action_pressed("pk_ok") or (e is InputEventKey and e.keycode in [KEY_S,KEY_ENTER,KEY_SPACE]) or (e is InputEventJoypadButton and e.pressed and e.button_index==JOY_BUTTON_A):
		_act()


func _draw()->void:
	if inspecting:return
	var tint:Color=COLORS[flavour]
	var panel:=PANEL+Vector2(34.*(1.-smoothstep(.0,.211,_t)),0.)
	draw_set_transform(panel,0.,Vector2.ONE)
	pill(Vector2.ZERO,Vector2(385,343),Color("0c3943ee"),Color("67b3a8"),32,true,2)
	var line:=Color("77c5b688")
	var key:=("A" if Controls.is_pad() else "S")
	caption("风  橘  小  站" if zh else "YUZU CART",Vector2(0,-122),24,MINT,220.)
	for s in [-1.,1.]:
		draw_line(Vector2(91*s,-122),Vector2(148*s,-122),line,1.35,true)
		jewel(Vector2(91*s,-122),3.8,tint)
	var name_:String=(CN if zh else EN)[flavour]
	var label:String
	var info:String
	match phase:
		Phase.CHOOSE:
			caption(name_,Vector2(0,-21),42,tint,226.)
			for s in [-1.,1.]:
				var center:=Vector2(137*s,-24)
				draw_circle(center,22.,Color("165263"))
				stroke([center-Vector2(s*4,9),center+Vector2(s*5,0),center-Vector2(s*4,-9)],MINT,3.)
			for i in 3:
				var p:=Vector2((i-1)*34,37)
				draw_circle(p,7.,COLORS[i],true,-1.,true)
				if i==flavour:orbit(p,11.,11.,MILK,1.6)
				if Game.flags.get("coast_juice_star_"+str(i),false):star(p,5.,MILK)
			label="开始压榨" if zh else "Start"
			info="←  选一种口味  →" if zh else "←  Pick a flavour  →"
		Phase.STROKE,Phase.POUR:
			caption(name_+"    "+str(mini(count+1,3))+" / 3",Vector2(0,-62),24,tint,262.)
			var left:=-145.
			pill(Vector2(0,1),Vector2(302,36),Color("031f2e"),line,18)
			var start:=maxf(.0,_target-_window)
			var end:=minf(1.,_target+_window)
			var mid:=left+145.*(start+end)
			pill(Vector2(mid,1),Vector2(290.*(end-start),24.),tint,Color("ffe1aa"),12)
			jewel(Vector2(_needle*290.+left,1),11.,MILK,2.3)
			for i in 3:
				star(Vector2((i-1)*44,62),13.,tint if i<score else Color("548182"))
			info="指针滑过亮区时按下" if zh else "Press inside the bright area"
			if _hint>.0:info=("正好！" if zh else "Perfect!") if _sun else ("差一点！" if zh else "Almost!")
			label=("压榨中…" if zh else "Pressing…") if phase==Phase.POUR else ("压 下" if zh else "Press")
		Phase.SERVE:
			caption(name_,Vector2(0,-53),36,tint,225.)
			for i in 3:
				var d:=smoothstep(i*.132,.28+i*.132,_timer)
				star(Vector2((i-1)*53,13),17.*d+1.,tint if i<score else Color("538384"))
			caption(("果味相框已收藏" if _has_seen else "已解锁同款合影相框") if zh else ("Frame collected" if _has_seen else "Matching frame unlocked"),Vector2(0,76),21,MILK,322.)
			info="合影里按 F 换相框" if zh else "Use F in Photo mode"
			if Controls.is_touch() or Controls.is_pad():info="合影时切换相框试试" if zh else "Find it in Photo mode"
			label="收 下" if zh else "Take it"
	caption(info,Vector2(0,124),19,JADE,337.)
	draw_set_transform(Vector2.ZERO,0.,Vector2.ONE)
	if phase==Phase.SERVE:
		var hotkey:="Y" if Controls.is_pad() else "H"
		var tip:=(hotkey+"  细看   ·   方向键或拖动转视角") if zh else hotkey+"  View  ·  Arrows or drag"
		if Controls.is_touch():tip="点按细看，拖动转视角，再点返回" if zh else "Tap to view, drag to orbit"
		pill(INSPECT,Vector2(321,44),Color("0c3943e3"),line,20)
		caption(tip,INSPECT,17,MINT,294.)
	var busy:=phase==Phase.POUR
	pill(ACTION,Vector2(283,61),tint.darkened(.32) if busy else tint,Color("ffebbd"),31,true)
	if not busy and not Controls.is_touch():
		keycap(ACTION-Vector2(91,0),key,MINT)
	caption(label,ACTION+Vector2(8.,0),24,INK,189.,false)
	draw_circle(EXIT,26.,Color("092d3dcc"))
	orbit(EXIT,26.,26.,MILK,1.45)
	for s in [-1.,1.]:draw_line(EXIT-Vector2(8,8*s),EXIT+Vector2(8,8*s),MINT,2.4,true)
