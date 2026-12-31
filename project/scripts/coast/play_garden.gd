extends "res://scripts/coast/glass_canvas.gd"
## The town and its persistent party are paused. The court owns every visual
## copy, including its face, physics and temporary camera effects.
signal leave(slot:int)
signal printed(path:String)
const Court:=preload("res://scripts/coast/garden_play.gd")
const Flower:=preload("res://scripts/coast/garden_frame.gd")
const Album:=preload("res://scripts/coast/tide_album.gd")
const THEME:="music/petal_chase"
const SOUNDS:={
	"throw":preload("res://assets/coast/sound/silk.wav"),
	"bounce":preload("res://assets/coast/sound/thump.wav"),
	"tap":preload("res://assets/coast/sound/tip.wav"),
	"reward":preload("res://assets/coast/sound/jingling.wav"),
	"chirp":preload("res://assets/coast/sound/warble.wav"),
	"snapshot":preload("res://assets/coast/sound/shutter.wav")}
const SPOTS:=[Vector2(1217,54),Vector2(959,54),Vector2(821,54),Vector2(1115,54),
	Vector2(77,650),Vector2(330,650),Vector2(1004,643),Vector2(1166,643),Vector2(1127,486),
	Vector2(1202,486),Vector2(1165,397),Vector2(1165,306),Vector2(1165,217)]
const EXIT:=0
const POSE:=1
const TIME:=2
const CLEAR:=3
const PREV:=4
const NEXT:=5
const CALL:=6
const THROW:=7
const MINUS:=8
const PLUS:=9
const RESET:=10
const BORDER:=11
const FACE:=12
const LACQUER:=Color("10323bee")
const CORAL:=Color("ffbcc1")
var slot:=0
var court:Court
var clean:=false
var framed:=false
var album:=""
var last_path:=""
var present:=false
var _holder:SubViewportContainer
var _world:SubViewport
var _owned:=false
var _leaving:=false
var _was_paused:=false
var _was_visible:=true
var _map:Node3D
var _drag:=-1
var _finger:=-2
var _over:=-1
var _last:=Vector2.ZERO
var _travel:=0.
var _flash:=.0
var _life:=.0
var _tag:=""
var _burst:=0.
var _chain:=false
var _exp:=false
var _clock:=.0
var _quiet:=false
var _weather:AudioStreamPlayer
var _music:=false
var _view:=Vector2.ZERO
var _thumb:ImageTexture
var _stamp:=false
var _pose:=-1
var _chime:=.0
var _tips:=8.


func _ready()->void:
	name="PetalCourt"
	process_mode=Node.PROCESS_MODE_ALWAYS
	add_to_group("coast_garden")
	mouse_filter=Control.MOUSE_FILTER_STOP
	z_index=90
	_quiet=OS.get_cmdline_user_args().has("--garden-test") and not OS.get_cmdline_user_args().has("--sound-test")
	_was_paused=get_tree().paused
	_owned=true
	get_tree().paused=true
	var scene:=get_tree().current_scene
	if scene is Node3D and scene.is_ancestor_of(self):
		_map=scene
		_was_visible=_map.visible
		_map.hide()
	_holder=SubViewportContainer.new()
	_holder.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_holder.show_behind_parent=true
	add_child(_holder)
	_world=SubViewport.new()
	_world.own_world_3d=true
	if not Settings.mobile_web:_world.msaa_3d=Viewport.MSAA_2X
	_world.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	_holder.add_child(_world)
	get_viewport().size_changed.connect(_resize)
	_resize()
	album=Album.folder(zh)
	court=Court.new()
	_world.add_child(court)
	var minutes:=int(Clock.minutes)
	court.period=2 if minutes<330 or minutes>=1170 else (1 if minutes>977 or minutes<414 else 0)
	court.setup(slot)
	court.heard.connect(_effect)
	court.returned.connect(_returned)
	court.celebrated.connect(_cheer)
	if not _quiet:
		_music=true
		Audio.push_music("coast_garden",THEME,.54)
		_weather=AudioStreamPlayer.new()
		_weather.bus=&"SFX"
		_weather.stream=preload("res://assets/coast/sound/bamboo.ogg")
		_weather.volume_db=-21. if court.period==2 else -13.7
		add_child(_weather)
		_weather.play()
	present=true
	queue_redraw()


func _resize()->void:
	fit()
	var physical:=get_viewport_rect().size.x
	var cap:=978. if Settings.mobile_web else 1960.
	var ratio:=minf(cap,maxf(bounds.size.x,physical))/bounds.size.x
	_world.size=Vector2i((bounds.size*ratio).round())
	_holder.position=bounds.position
	_holder.size=Vector2(_world.size)
	_holder.scale=bounds.size/Vector2(_world.size)


func _restore()->void:
	if not _owned:return
	_owned=false
	if is_instance_valid(_weather):_weather.stop()
	if _music and is_instance_valid(Audio) and Audio.is_inside_tree():
		Audio.pop_music("coast_garden",.546)
	if is_instance_valid(_map):_map.visible=_was_visible
	get_tree().paused=_was_paused


func _exit_tree()->void:
	_restore()


func close()->void:
	if _leaving or _exp:return
	_leaving=true
	hide()
	remove_from_group("coast_garden")
	_restore()
	leave.emit(slot)
	queue_free()


func _effect(what:String,k:float)->void:
	if _quiet:return
	var voice:=AudioStreamPlayer.new()
	voice.bus=&"SFX"
	voice.stream=SOUNDS[what]
	voice.volume_db=-6.34+linear_to_db(clampf(k,.081,1.)) if what!="snapshot" else 8.9
	if what in ["throw","bounce","tap"]:
		voice.pitch_scale=1.022+.051*sin(_clock*8.14)+(.26*(1.-k) if what=="bounce" else .0)
	add_child(voice)
	voice.finished.connect(voice.queue_free)
	voice.play()


func _cheer(quick:bool)->void:
	_burst=1.
	_chain=quick
	if quick:
		_chime=.473
		_effect("reward",.471)


func _returned(total:int)->void:
	if total>=3 and not Game.flags.get("coast_garden",false):
		Game.flags["coast_garden"]=true
		_note("花影相框已解锁  ·  P 进入写真" if zh else "Blossom frame earned  ·  Open Portrait",3.)
		if _chime<=0.:_effect("reward",1.)
		_stamp=true
		_burst=1.
		_chain=false
	elif _chime<=0.:
		_effect("reward",.234)


func _note(s:String,duration:=1.85)->void:
	_tag=s
	_life=duration
	_stamp=false
	_thumb=null
	queue_redraw()


func _process(dt:float)->void:
	if not present or _leaving or _exp:return
	_clock+=dt
	_flash=maxf(0.,_flash-dt)
	_burst=maxf(0.,_burst-dt*1.184)
	_chime=maxf(0.,_chime-dt)
	_life=maxf(0.,_life-dt)
	_tips=maxf(0.,_tips-dt)
	var dirs:=Input.get_vector("pk_left","pk_right","pk_up","pk_down")
	var vel:=Vector2(-dirs.x*1.932,-dirs.y*1.023)
	if _view.length()>.1:vel+=Vector2(-_view.x*1.63,-_view.y*.924)
	if vel.length_squared()>.0001:court.orbit(vel*dt)
	queue_redraw()


func _input(e:InputEvent)->void:
	if not present or _leaving:return
	get_viewport().set_input_as_handled()
	if _exp:return
	if e is InputEventMouseMotion or e is InputEventMouseButton or e is InputEventScreenTouch or e is InputEventScreenDrag:
		_point(e)
		return
	if e is InputEventJoypadMotion:
		if e.axis==JOY_AXIS_RIGHT_X:_view.x=e.axis_value
		if e.axis==JOY_AXIS_RIGHT_Y:_view.y=e.axis_value
		return
	if e.is_action_pressed("pk_ok"):_command(THROW)
	elif e.is_action_pressed("pk_back") or e.is_action_pressed("wrist"):_back()
	elif e.is_action_pressed("pk_prev"):_command(PREV)
	elif e.is_action_pressed("pk_next"):_command(NEXT)
	elif e.is_action_pressed("photo"):_command(POSE)
	elif e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_X:_command(POSE)
			JOY_BUTTON_Y:_command(CALL)
			JOY_BUTTON_RIGHT_STICK:_command(TIME)
			JOY_BUTTON_BACK:_command(CLEAR)
			JOY_BUTTON_START:_command(BORDER)
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ESCAPE:_back()
			KEY_Z:_command(CALL)
			KEY_H:_command(CLEAR)
			KEY_T:_command(TIME)
			KEY_R:_command(RESET)
			KEY_F:_command(BORDER)
			KEY_V:_command(FACE)
			KEY_PLUS,KEY_EQUAL:_command(PLUS)
			KEY_MINUS:_command(MINUS)
			KEY_O:
				if not last_path.is_empty() and not OS.has_feature("web"):
					if OS.shell_open(album)!=OK:_note(album)
			KEY_ENTER,KEY_SPACE:_command(THROW)


func _under(at:Vector2)->int:
	if clean:return -1
	for i in SPOTS.size():
		if i>=BORDER and not court.portrait:continue
		var center:Vector2=SPOTS[i]
		var span:=Vector2(36,34)
		if i in [POSE,TIME,CLEAR,CALL,THROW]:
			span=Vector2(70,38)
			if i==CLEAR:span.x=54.
			if i==THROW:span=Vector2(82,53)
		if i in [BORDER,FACE,RESET]:span.x=74.
		if Rect2(center-span,span*2.).has_point(at):return i
	return -1


func _point(e:InputEvent)->void:
	var spot:Vector2=(e.position-position)/frame_ratio
	_over=_under(spot)
	if e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_RIGHT and e.pressed:
			_back()
			return
		if e.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP] and e.pressed:
			court.dolly(pow(1.081,e.factor*(1. if e.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1.)))
		if e.button_index!=MOUSE_BUTTON_LEFT:return
	var touch:=e is InputEventScreenTouch or e is InputEventScreenDrag
	var finger:int=e.index if touch else -1
	if e is InputEventMouseMotion or e is InputEventScreenDrag:
		if _finger!=finger:return
		var diff:=spot-_last
		_travel+=diff.length()
		_last=spot
		if _drag<0 and _travel>5.:
			court.orbit(Vector2(-diff.x*.00712,diff.y*.00441))
		return
	if e.pressed:
		if _finger!=-2:return
		_drag=_over
		_finger=finger
		_last=spot
		_travel=0.
	elif finger==_finger:
		var hit:=_drag
		_finger=-2
		_drag=-1
		if _travel>6. or hit!=_over:return
		if clean:_command(CLEAR)
		elif hit>=0:_command(hit)
		elif court.ready_for_play:
			if court.portrait:_command(CALL)
			else:
				var point:=court.aim_at((spot-bounds.position)/bounds.size)
				court.launch(point)


func _back()->void:
	if clean:_command(CLEAR)
	elif court.portrait:_command(POSE)
	else:close()


func _command(which:int)->void:
	match which:
		EXIT:_back()
		PREV,NEXT:
			court.change_slot(1 if which==NEXT else -1)
			slot=court.slot
			_pose=-1
			_life=0.
		CLEAR:clean=not clean
		TIME:
			court.change_period(court.period+1)
			if _weather:_weather.volume_db=-21. if court.period==2 else -13.7
		POSE:
			if not court.ready_for_play:return
			court.pose_mode(not court.portrait)
			_pose=-1
			framed=false
			_life=0.
			_tips=5.
		CALL:
			if court.ready_for_play and _pose>=0:
				_pose=-1
				court.rig.expression.change(-1)
			court.greet()
		THROW:
			if court.portrait:shutter()
			else:court.launch(court.auto_aim())
		MINUS:court.dolly(1.106)
		PLUS:court.dolly(.904)
		RESET:court.home()
		BORDER:
			if not court.portrait:return
			if Game.flags.get("coast_garden",false):framed=not framed
			else:_note("接到 3 次回传，解锁花影" if zh else "Retrieve three tosses to unlock Blossom")
		FACE:
			if not court.portrait or not court.ready_for_play:return
			if court.rig.expression._subject.is_empty():
				court.greet()
				_note("这位伙伴会用动作回应" if zh else "This partner responds with a gesture")
			else:
				_pose={-1:0,0:3,3:2,2:-1}.get(_pose,-1)
				court.rig.expression.change(_pose)
	queue_redraw()


func shutter()->void:
	if _exp or _leaving or not court.ready_for_play or not court.portrait:return
	_exp=true
	_flash=.0
	queue_redraw()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not is_inside_tree():return
	var capture:=get_viewport().get_texture().get_image()
	album=Album.ensure(album)
	last_path=Album.export_png(capture,album,"Garden")
	_exp=false
	if last_path.is_empty():
		_note("无法保存，请检查相册目录" if zh else "Cannot write to this album")
		return
	_flash=.26
	_effect("snapshot",1.)
	var msg:="已保存到听澜相册  ·  O 打开" if zh else "Saved to Tide Album  ·  O to open"
	if OS.has_feature("web"):msg="已导出照片" if zh else "Photo exported"
	_note(msg,2.26)
	capture.resize(137,maxi(2,roundi(137.*capture.get_height()/capture.get_width())),Image.INTERPOLATE_LANCZOS)
	_thumb=ImageTexture.create_from_image(capture)
	printed.emit(last_path)


func _draw()->void:
	if not present:return
	if framed and court.portrait:Flower.border(self)
	if _exp:return
	if not clean:
		_corner()
		_person()
		_actions()
		_catch()
		if _burst>0.:_sparks()
		if not court.ready_for_play:
			caption(("暂时无法展示这位伙伴" if zh else "This model is unavailable") if court.missing else ("准备中" if zh else "Getting ready"),Vector2(640,361),24)
		if _life>0.:
			var mid:=Vector2(640,119)
			var width:=474. if _thumb else 368.
			pill(mid,Vector2(width,72. if _thumb else 47.),LACQUER,GOLD if _stamp else Color(JADE,.68),18,true)
			if _thumb:
				draw_texture_rect(_thumb,Rect2(mid-Vector2(218,28),Vector2(102,56)),false)
			elif _stamp:
				Flower.flower(self,mid-Vector2(152,0),17.,.26,CORAL)
			caption(_tag,mid+Vector2(51. if _thumb else (19. if _stamp else .0),0),19,MILK,width-(144. if _thumb else 66.))
	if _flash>.001:draw_rect(bounds,Color(1.,.985,.946,_flash*2.46))


func _button(id:int,span:Vector2,label:String,key:String,tint:=JADE,active:=false)->void:
	var at:Vector2=SPOTS[id]
	var hit:=_over==id
	var wire:=GOLD if hit else Color(tint,.835 if active else .446)
	var base:=tint if active else LACQUER
	pill(at,span,base,wire,int(span.y*.5),true,2 if hit else 1)
	var cap:=not Controls.is_touch() and not key.is_empty()
	var gap:=17. if cap else .0
	if cap:
		var pos:=at-Vector2(span.x*.5-25.,0.)
		if active:
			pill(pos,Vector2(31,28),INK,Color.TRANSPARENT,8)
			caption(key,pos,15,tint,26.,false)
		else:keycap(pos,key,tint,15)
	caption(label,at+Vector2(gap,0.),19,INK if active else MILK,span.x-2.*gap-24.,false)


func _corner()->void:
	var pad:=Controls.is_pad()
	var bar:=Vector2(180,55)
	pill(bar,Vector2(278,59),LACQUER,Color(GOLD,.81),28,true)
	var flower:=bar-Vector2(105,0)
	Flower.flower(self,flower,20.,_clock*.13,CORAL)
	caption(("伙伴写真" if court.portrait else "花影庭") if zh else ("Portrait" if court.portrait else "Petal Court"),bar-Vector2(34,0),22,MILK,107.)
	draw_line(bar+Vector2(26,-12),bar+Vector2(26,12),Color(GOLD,.52),1.24,true)
	if court.portrait:
		caption("%d mm"%roundi(15./tan(deg_to_rad(.5*court.camera.fov))/court.zoom),bar+Vector2(78,0),17,GOLD,86.)
	else:
		caption(("回传 %02d" if zh else "%02d back")%court.score,bar+Vector2(77,0),18,GOLD,96.)
		if not Game.flags.get("coast_garden",false):
			for j in 3:
				var pos:=Vector2(86+39*j,107)
				draw_circle(pos,15.5,LACQUER,true,-1.,true)
				Flower.flower(self,pos,11.8,.243+j,_jade_tint(j))
			caption("花影相框" if zh else "Blossom frame",Vector2(244,107),16,MILK,115.)
		elif court.best>0:
			caption(("最高连传  ×%d" if zh else "Best rally  ×%d")%court.best,Vector2(131,106),17,MILK,169.)
	var times:=["朝露","暮霞","灯夜"] if zh else ["Day","Dusk","Night"]
	_button(TIME,Vector2(121,48),times[court.period],"RS" if pad else "T",GOLD)
	_button(POSE,Vector2(129,48),("玩球" if zh else "Toss") if court.portrait else ("写真" if zh else "Photo"),"X" if pad else "P",CORAL,court.portrait)
	_button(CLEAR,Vector2(108,48),"净屏" if zh else "Hide","" if pad else "H")
	var exit_at:Vector2=SPOTS[EXIT]
	draw_circle(exit_at,25,LACQUER,true,-1.,true)
	orbit(exit_at,25,25,GOLD if _over==EXIT else Color(JADE,.41),1.32)
	for s in [-1.,1.]:
		draw_line(exit_at+Vector2(8,8*s),exit_at-Vector2(8,8*s),MILK,2.1,true)


func _jade_tint(n:int)->Color:
	return CORAL if court.score>n else Color("719091")


func _person()->void:
	if slot>=Game.party.size():return
	var pos:=Vector2(203,650)
	var mon=Game.party[slot]
	pill(pos,Vector2(315,72),LACQUER,Color(JADE,.554),36,true)
	caption(LocalLanguage.text(mon.display_name),pos+Vector2(0,-9),23,MILK,172.)
	var total:=Game.party.size()
	for i in total:
		var c:=pos+Vector2((i-(total-1)*.5)*17.,17)
		if i==slot:jewel(c,5.,GOLD,1.36)
		else:draw_circle(c,3.,Color(MILK,.45),true,-1.,true)
	for j in [PREV,NEXT]:
		var at:Vector2=SPOTS[j]
		var key:=("L" if j==PREV else "R") if Controls.is_pad() else ("Q" if j==PREV else "E")
		if Controls.is_touch():key="‹" if j==PREV else "›"
		var hue:=GOLD if _over==j else Color("e2f6e7")
		draw_circle(at,20.,hue,true,-1.,true)
		caption(key,at,18,INK,31.,false)


func _actions()->void:
	var pad:=Controls.is_pad()
	_button(CALL,Vector2(129,57),"招手" if zh else "Call","Y" if pad else "Z",CORAL)
	var title:="快门" if zh else "Save"
	var accent:=MILK
	if not court.portrait:
		title="抛绣球" if zh else "Toss"
		accent=GOLD
		match court.state:
			Court.State.FLIGHT,Court.State.CHASE:
				title="追球中" if zh else "Chasing"
				accent=Color("91aaa3")
			Court.State.PASS,Court.State.ROLL:
				if court.window()>=.624 and court.window()<=1.213:
					title="接力" if zh else "Volley"
					accent=JADE
	_button(THROW,Vector2(152,76),title,"A" if pad else "S",accent,true)
	if court.portrait:
		_button(MINUS,Vector2(58,51),"−","")
		_button(PLUS,Vector2(58,51),"+","")
		_button(RESET,Vector2(137,47),"复位" if zh else "Reset","" if pad else "R")
		_button(BORDER,Vector2(137,47),"花影" if zh else "Frame","" if pad else "F",CORAL,framed)
		var poses:=["自然","注视","笑脸","闭眼"] if zh else ["Auto","Gaze","Smile","Rest"]
		_button(FACE,Vector2(137,47),poses[{-1:0,0:1,3:2,2:3}[_pose]],"" if pad else "V",GOLD)
	if _tips>0. and court.state in [Court.State.READY,Court.State.GREET]:
		var hint:="拖动环顾    ·    点木台选落点" if zh else "Drag to orbit    ·    Tap the planks to aim"
		if court.portrait:hint="拖动环顾   ·   滚轮推拉   ·   招手看镜头" if zh else "Drag to orbit    ·    Zoom    ·    Call to face you"
		if pad:hint="左摇杆转动   ·   肩键切换伙伴" if zh else "Orbit with stick    ·    L / R to swap"
		var c:=Vector2(646,663)
		pill(c,Vector2(391,41),Color("0a273ad6"),Color("ffedb555"),20)
		caption(hint,c,17,MILK,350.,false)


func _catch()->void:
	if court.portrait:return
	var u:=court.window()
	if u<0. or u>1.213:return
	var c:=Vector2(641,655)
	pill(c,Vector2(326,62),LACQUER,JADE if u>=.624 else Color(GOLD,.514),23,true)
	caption(("现在接力" if zh else "Volley now") if u>=.624 else ("准备接球" if zh else "Get ready"),c-Vector2(0.,11.),18,JADE if u>=.624 else GOLD,252.)
	var a:=c+Vector2(-129.,12.)
	draw_line(a,a+Vector2(258,0),Color("739493"),4.5,true)
	draw_line(a+Vector2(132.7,0),a+Vector2(258,0),JADE,5.6,true)
	var pt:=a+Vector2(258.*u/1.213,0)
	draw_circle(pt,8.,INK,true,-1.,true)
	draw_circle(pt,6.1,MILK,true,-1.,true)


func _sparks()->void:
	var phase:=1.-_burst
	var anchor:Vector2=court.camera.unproject_position(court.actor.position+Vector3.UP*court._altitude)
	var mid:=bounds.position+anchor/Vector2(_world.size)*bounds.size
	for k in 13:
		var point:=mid+Vector2.from_angle(k*2.4)*Vector2(212.,159.)*(.49+.886*phase)
		var r:=sin(PI*phase)*(.716+.31*sin(.91*k))
		if r>.01:
			if k%3==0:heart(point,13.*r,CORAL)
			else:star(point,11.*r,GOLD if k%2==0 else MILK)
	if _chain:caption(("连传 ×%d" if zh else "Rally ×%d")%court.streak,Vector2(640,147.-phase*28.),27,GOLD)
