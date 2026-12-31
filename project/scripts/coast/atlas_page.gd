extends "res://scripts/coast/glass_canvas.gd"
## Alternate page of the travel book. All departures still go through the
## original preview routine. There is no fast travel link in a story save.
signal dismissed(index:int,hour:int,actor:int,board_now:bool)
const Tour:=preload("res://scripts/coast/itinerary.gd")
const Stage:=preload("res://scripts/coast/atlas_stage.gd")
const PAPER:=Color("f5ecd4")
const PINE:=Color("103c3e")
const DEW:=Color("a3ded2")
const BRASS:=Color("c4914a")
const RED:=Color("b84930")
const FIELD:=Rect2(29,88,903,571)
const NAMES:=["真新镇","听澜岬","果汁铺","海上赛道","一号道路","常青市","深灰市","华蓝市","枯叶港","紫苑镇","玉虹市","金黄市","浅红市","红莲岛"]
const OFFSETS:=[Vector2(-68,17),Vector2(-13,58),Vector2(71,14),Vector2(38,42),
	Vector2(-74,-1),Vector2(-61,-32),Vector2(24,-38),Vector2(30,-42),
	Vector2(68,22),Vector2(-46,-37),Vector2(-25,-44),Vector2(38,-37),
	Vector2(27,38),Vector2(-66,-28)]
const ACTIONS:={
	20:Rect2(968,418,89,43),21:Rect2(1057,418,89,43),22:Rect2(1146,418,89,43),
	23:Rect2(974,481,55,50),24:Rect2(1177,481,55,50),25:Rect2(967,557,265,64),
	26:Rect2(1095,24,144,50),27:Rect2(969,111,59,48),28:Rect2(1173,111,59,48),
	29:Rect2(588,25,105,44),30:Rect2(703,25,102,44),31:Rect2(815,25,104,44),
	32:Rect2(410,25,56,44),33:Rect2(474,25,56,44),34:Rect2(961,172,277,169)}
var index:=0
var hour:=0
var actor:=0
var rental:=0
var here:=-1
var visits:={}
var board:Stage
var labels:=true
var loading:=false
var markers:Dictionary={}
var _pins:Array[Vector2]=[]
var _holder:SubViewportContainer
var _world:SubViewport
var _back:ColorRect
var _photo:Texture2D
var _age:=.0
var _hover:=-1
var _press:=-1
var _finger:=-2
var _last:=Vector2.ZERO
var _path:=.0
var _pan:=false
var _moving:=false
var _stick:=Vector2.ZERO
var _timer:=.0
var _idle:=false
var _focus:=.0
var _touch:Dictionary={}
var _clip:AudioStreamPlayer
var _buttons:Dictionary=ACTIONS
var _last_view:=Transform3D()
var _last_size:=-1.
var _last_index:=-1
var _last_labels:=false
var _browse:=false
var _wild:=false
var _home:=-1
var _ledger:={}
var _pages:=[0,Tour.FIELD_START]
const BOOKMARK:=36
# Command IDs occupy 20–34. A separate range is shared by both maps.
const PIN:=100


func open_section(chosen:int,location:int,visited:Dictionary,core:int,trail:int)->void:
	_browse=true
	_pages=[core,trail]
	_home=location
	_ledger=visited.duplicate()
	_buttons=ACTIONS.duplicate()
	_buttons[BOOKMARK]=Rect2(941,25,139,44)
	_section(chosen)


func _section(chosen:int)->void:
	_wild=chosen>=Tour.FIELD_START
	var start:=_start()
	var count:=Tour.Trails.LIST.size() if _wild else Tour.FIELD_START
	index=clampi(chosen-start,0,count-1)
	here=_home-start if _home>=start and _home<start+count else -1
	visits={}
	for k in count:
		if _ledger.has(k+start):visits[k]=true
	if not board:return
	_hover=-1
	_focus=1.
	_last_index=-1
	board.points=_coordinates()
	board.wide()
	_read()
	_refresh()
	_wake()


func _start()->int:
	return Tour.FIELD_START if _wild else 0


func _coordinates()->Array:
	return Tour.Trails.coordinates() if _wild else Stage.HUD_POINTS


func _ready()->void:
	name="CoastAtlas"
	add_to_group("coast_atlas")
	z_index=79
	mouse_filter=Control.MOUSE_FILTER_STOP
	process_mode=Node.PROCESS_MODE_ALWAYS
	_back=ColorRect.new()
	_back.color=Color("0d3034")
	_back.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_back.show_behind_parent=true
	add_child(_back)
	_holder=SubViewportContainer.new()
	_holder.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_holder.show_behind_parent=true
	_holder.position=FIELD.position
	add_child(_holder)
	_world=SubViewport.new()
	_world.own_world_3d=true
	if not Settings.mobile_web:_world.msaa_3d=Viewport.MSAA_2X
	_world.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	_holder.add_child(_world)
	get_viewport().size_changed.connect(_resize)
	_resize()
	board=Stage.new()
	_world.add_child(board)
	board.points=_coordinates()
	board.setup(hour)
	_clip=AudioStreamPlayer.new()
	_clip.bus=&"SFX"
	_clip.volume_db=-11.6
	_clip.stream=preload("res://assets/coast/sound/glass.wav")
	add_child(_clip)
	_read()
	_refresh()
	queue_redraw()


func _resize()->void:
	fit()
	_back.position=bounds.position
	_back.size=bounds.size
	var factor:=minf(1.57,maxf(1.,frame_ratio)) if not Settings.mobile_web else .895
	_world.size=Vector2i((FIELD.size*factor).round())
	_holder.size=Vector2(_world.size)
	_holder.scale=FIELD.size/Vector2(_world.size)
	_last_size=-1.
	_wake()


func _wake()->void:
	_timer=.0
	if _idle:
		_idle=false
		_world.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		set_process(true)
	queue_redraw()


func _process(dt:float)->void:
	if loading:return
	_age+=dt
	_timer+=dt
	_focus=maxf(.0,_focus-dt)
	if _stick.length()>.123:
		board.turn(Vector2(-_stick.x*dt*1.826,-_stick.y*dt*1.14))
		_timer=0.
	board.update_board(dt)
	_refresh()
	queue_redraw()
	# When left open it settles like the paper page. On input only this
	# viewport resumes, with no changes to the outdoor camera or frame cap.
	if _timer>25. and not board.moving:
		_world.render_target_update_mode=SubViewport.UPDATE_DISABLED
		_idle=true
		set_process(false)


func _read()->void:
	var path:=Tour.card_path(_start()+index)
	_photo=load(path) if ResourceLoader.exists(path) else preload("res://assets/coast/cloudbook.png")


func _select(next:int)->void:
	var previous:=index
	index=posmod(next,board.points.size())
	if index!=previous:
		_clip.pitch_scale=.92+.072*(index%5)
		_clip.play()
		_read()
		_focus=1.
	if board.zoom<.98:board.to_point(index)
	_wake()


func _done(depart:bool)->void:
	if loading:return
	loading=true
	_clip.stop()
	hide()
	remove_from_group("coast_atlas")
	dismissed.emit(_start()+index,hour,actor,depart)
	queue_free()


func _act(what:int)->void:
	if what<0 or loading:return
	if what>=PIN and what<PIN+board.points.size():
		_select(what-PIN)
		return
	match what:
		20,21,22:
			hour=what-20
			board.hour=hour
		23,24:actor=posmod(actor+(1 if what==24 else -1),4)
		25,26:
			_done(what==25)
			return
		27,28:_select(index+(1 if what==28 else -1))
		29,34:
			if board.zoom<.54:board.wide()
			else:board.detail(index)
		30:board.wide()
		31:labels=not labels
		32:board.dolly(1.247,index)
		33:board.dolly(.803,index)
		BOOKMARK:
			if _browse:
				_pages[int(_wild)]=index+_start()
				_section(_pages[int(not _wild)])
	_wake()


func _mark_size(i:int)->Vector2:
	if _wild:
		if index!=i and i!=here and board.eye.size>5. and String(Tour.Trails.LIST[i][0]).begins_with("rt_"):
			return Vector2.ZERO
		return Vector2(102.,30.)
	return Vector2(77. if NAMES[i].length()<=3 else 91.,30.)


func _offset(i:int)->Vector2:
	if _wild:return Vector2(0.,-42.)
	return OFFSETS[i]


func _refresh()->void:
	var eye:=board.eye
	if (index==_last_index and labels==_last_labels and is_equal_approx(eye.size,_last_size)
			and eye.global_transform.is_equal_approx(_last_view)):return
	_last_size=eye.size
	_last_view=eye.global_transform
	_last_index=index
	_last_labels=labels
	_pins.clear()
	for k in board.points.size():
		var pt:=eye.unproject_position(board.pin(k))
		_pins.append(FIELD.position+FIELD.size*pt/Vector2(_world.size))
	# Pick the labels nearest their reference positions first. A minimum
	# separation keeps the clustered cape trail and dock targets selectable.
	markers.clear()
	if not labels:return
	var region:=FIELD.grow(-6.)
	var order:=[index]
	for i in _pins.size():
		if i!=index:order.append(i)
	var avoid:Array[Rect2]=[]
	for i:int in order:
		var pin:=_pins[i]
		if not region.has_point(pin):continue
		var rect:=Rect2()
		var hint:=_offset(i)
		var extent:=_mark_size(i)
		if extent.x<1.:continue
		var possible:=[hint,Vector2(4,-48),Vector2(4,47),Vector2(-61,-29),Vector2(61,-29),
				Vector2(-64,27),Vector2(64,27),Vector2(-46,-59),Vector2(46,59),
				Vector2(2.,-81.),Vector2(-8.,81.),Vector2(104.,-8.),Vector2(-108.,-23.)]
		for offset:Vector2 in possible:
			var origin:=(pin+offset-extent*.5).round()
			var candidate:=Rect2(origin,extent)
			if not region.encloses(candidate):continue
			var valid:=true
			for obstacle in avoid:
				if candidate.grow(4.).intersects(obstacle):valid=false;break
			if valid:
				for point in _pins:
					if candidate.grow(6.).has_point(point):valid=false;break
			if valid:
				rect=candidate
				break
		if not rect.has_area():
			rect=Rect2((pin-Vector2(14.,36.)).clamp(region.position,region.end-Vector2(28.,28.)),Vector2(28.,28.))
			for obstacle in avoid:
				if rect.intersects(obstacle):rect=Rect2();break
		if not rect.has_area():continue
		avoid.append(rect)
		markers[i]=rect


func _at(spot:Vector2)->int:
	for n:int in _buttons:
		if _buttons[n].has_point(spot):return n
	if not FIELD.has_point(spot):return -1
	for i:int in markers:
		var rect:Rect2=markers[i]
		if rect.grow(2.).has_point(spot):return PIN+i
	var which:=-1
	var dist:=18.
	for i in _pins.size():
		var d:=spot.distance_to(_pins[i])
		if d<dist:
			which=PIN+i
			dist=d
	return which


func _input(e:InputEvent)->void:
	if loading or not visible:return
	get_viewport().set_input_as_handled()
	if e.device==InputEvent.DEVICE_ID_EMULATION and (e is InputEventMouse or e is InputEventScreenTouch):return
	if e is InputEventJoypadMotion:
		if e.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_RIGHT_X]:_stick.x=e.axis_value
		if e.axis in [JOY_AXIS_LEFT_Y,JOY_AXIS_RIGHT_Y]:_stick.y=e.axis_value
		if _stick.length()>.123:_wake()
		return
	if e is InputEventMouse or e is InputEventScreenTouch or e is InputEventScreenDrag:
		_point(e)
		return
	var key:int=e.keycode if e is InputEventKey and e.pressed and not e.echo else KEY_NONE
	var pad:int=e.button_index if e is InputEventJoypadButton and e.pressed else -1
	if key==KEY_NONE and pad<0:return
	_wake()
	if key in [KEY_G,KEY_M,KEY_ESCAPE,KEY_A] or pad in [JOY_BUTTON_B,JOY_BUTTON_RIGHT_STICK]:_act(26)
	elif key in [KEY_S,KEY_ENTER,KEY_SPACE,KEY_KP_ENTER] or pad==JOY_BUTTON_A:_act(25)
	elif key in [KEY_UP,KEY_K] or pad==JOY_BUTTON_DPAD_UP:_act(27)
	elif key in [KEY_DOWN,KEY_J] or pad==JOY_BUTTON_DPAD_DOWN:_act(28)
	elif key==KEY_LEFT or pad==JOY_BUTTON_DPAD_LEFT:_act(20+posmod(hour-1,3))
	elif key==KEY_RIGHT or pad==JOY_BUTTON_DPAD_RIGHT:_act(20+posmod(hour+1,3))
	elif key==KEY_Q or pad==JOY_BUTTON_LEFT_SHOULDER:_act(23)
	elif key==KEY_E or pad==JOY_BUTTON_RIGHT_SHOULDER:_act(24)
	elif key==KEY_F or pad==JOY_BUTTON_X:_act(29)
	elif key==KEY_R or pad==JOY_BUTTON_LEFT_STICK:_act(30)
	elif key==KEY_H or pad==JOY_BUTTON_Y:_act(31)
	elif _browse and (key==KEY_N or pad==JOY_BUTTON_BACK):_act(BOOKMARK)
	elif key==KEY_MINUS:_act(32)
	elif key in [KEY_PLUS,KEY_EQUAL]:_act(33)


func _point(e:InputEvent)->void:
	var spot:Vector2=(e.position-position)/frame_ratio
	var hover:=_at(spot)
	if _idle or _hover!=hover:_wake()
	_hover=hover
	var touch:=e is InputEventScreenTouch or e is InputEventScreenDrag
	var index_id:int=e.index if touch else -1
	if e is InputEventScreenTouch and e.pressed:_touch[e.index]=spot
	if e is InputEventScreenDrag:
		if _touch.size()==2 and _touch.has(e.index):
			var ids:=_touch.keys()
			var other:Vector2=_touch[ids[1] if ids[0]==e.index else ids[0]]
			var old:Vector2=_touch[e.index]
			_touch[e.index]=spot
			var pinch:=maxf(16.,old.distance_to(other))/maxf(16.,spot.distance_to(other))
			board.dolly(clampf(pinch,.83,1.26),index)
			_path=999.
			_finger=-2
			_wake()
			return
		_touch[e.index]=spot
	if e is InputEventMouseMotion or e is InputEventScreenDrag:
		if _finger!=index_id or not _moving:return
		var change:=spot-_last
		_last=spot
		_path+=change.length()
		if _path>4.:
			if _pan:board.drag(change/FIELD.size.y)
			else:board.turn(Vector2(-change.x*.0067,change.y*.0038))
			_wake()
		return
	if e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP]:
			if e.pressed:
				if FIELD.has_point(spot):board.dolly(pow(1.151,e.factor*(1. if e.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1.)),index)
				else:_select(index+(1 if e.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1))
				_wake()
			return
		if e.button_index not in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE]:return
	if not (e is InputEventMouseButton or e is InputEventScreenTouch):return
	_wake()
	if e.pressed:
		if _finger!=-2:return
		_last=spot
		_path=.0
		_moving=FIELD.has_point(spot)
		_pan=not touch and (e.button_index!=MOUSE_BUTTON_LEFT or e.shift_pressed)
		_finger=index_id
		_press=hover
		if _moving and ((e is InputEventMouseButton and e.double_click) or (e is InputEventScreenTouch and e.double_tap)):
			if hover>=PIN:_select(hover-PIN)
			_act(29)
			_path=999.
	else:
		if touch:_touch.erase(index_id)
		if _finger!=index_id:return
		_finger=-2
		_moving=false
		if not _pan and _path<8. and _press==hover:_act(hover)
		_press=-1


func _draw()->void:
	if not board:return
	draw_rect(FIELD.grow(3.),Color("bd965f"),false,1.5,true)
	draw_rect(FIELD.grow(6.),Color("377575"),false,1.,true)
	for x in [FIELD.position.x-4.,FIELD.end.x+4.]:
		for y in [FIELD.position.y-4.,FIELD.end.y+4.]:
			jewel(Vector2(x,y),4.,GOLD)
	_header()
	_margin()
	if labels:_markers()
	_footer()


func _footer()->void:
	var hint:="拖动转动    ·    右键平移    ·    滚轮缩放    ·    点击或 ↑ ↓ 选站"
	if Controls.is_touch():hint="拖动转动      ·      双指缩放      ·      点站名选站      ·      双击看近景"
	if Controls.is_pad():hint="摇杆转动    ·    ↑ ↓ 选站    ·    ← → 时段    ·    X 近观    ·    Y 标记"
	caption(hint,Vector2(477,690),16,DEW,831.,false)
	caption("仅供漫游  ·  进度不写入存档",Vector2(1100,690),15,Color("a3cfbc"),271.,false)


func _header()->void:
	var seal:=Vector2(53,46)
	draw_circle(seal,22.,RED,true,-1.,true)
	stroke([seal+Vector2(-16,6),seal+Vector2(-8,-7),seal+Vector2(-5,-2),seal+Vector2(1,-12),
		seal+Vector2(15,6),seal+Vector2(-16,6)],PAPER,1.7)
	draw_line(seal+Vector2(-11,11),seal+Vector2(11,11),PAPER,1.7,true)
	draw_circle(seal+Vector2(10,-9),3.,GOLD,true,-1.,true)
	_heading()
	for i in [29,30,31,32,33,26]:
		var box:Rect2=ACTIONS[i]
		var spot:=box.get_center()
		var active:bool=i==31 and labels
		pill(spot,box.size,PINE if not active else DEW,GOLD if _hover==i else Color(DEW,.53),10)
		var keys:={29:"F",30:"R",31:"H",32:"",33:"",26:"G"}
		if Controls.is_pad():keys={29:"X",30:"LS",31:"Y",32:"",33:"",26:"B"}
		var tag:String=keys[i] if not Controls.is_touch() else ""
		var word:=_command(i)
		if tag!="":
			var key_pos:=Vector2(box.position.x+24.,spot.y)
			if active:
				pill(key_pos,Vector2(26,25),PINE,Color.TRANSPARENT,7)
				caption(tag,key_pos,14,DEW,23.,false)
			else:keycap(key_pos,tag,DEW,14)
			spot.x+=14.
		caption(word,spot,21 if tag=="" else 18,PINE if active else PAPER,box.size.x- (49. if tag!="" else 14.),false)


func _heading()->void:
	caption("山海舆图",Vector2(153,45),30,PAPER,142.,false)
	caption("已到访   %02d / %02d"%[visits.size(),board.points.size()],Vector2(309,47),17,GOLD,157.,false)
	if _browse:
		var rect:Rect2=_buttons[BOOKMARK]
		var tag:=rect.get_center()
		pill(tag,rect.size,PINE,GOLD if _hover==BOOKMARK else Color(DEW,.53),10)
		if not Controls.is_touch():keycap(tag-Vector2(38,0),"BK" if Controls.is_pad() else "N",DEW,14)
		caption("精选" if _wild else "野外",tag+(Vector2.ZERO if Controls.is_touch() else Vector2(13,0)),18,PAPER,75.,false)


func _command(i:int)->String:
	return {29:"全览" if board.zoom<.54 else "近观",30:"复位",31:"站名",32:"−",33:"+",26:"回手册"}[i]


const IDEAS:=[
	"沿着木屋旁的小路去玻璃温室","穿过竹林，沿岬角找三枚印","挑一杯果汁，跟着节拍压榨",
	"穿过光环，和伙伴接力冲线","林里停一步，和伙伴打招呼","看过花圃，去逛街角的市集",
	"登上石阶，走进博物馆","到蓝檐下看看橱窗里的单车","沿栈道到塔下，为归船点灯",
	"站在塔下，仰看一重重飞檐","回手册按 X，可直达十八家店","灯亮时去街角读橱窗卡片",
	"沿石栏，到林荫路尽头看园门","绕过柱廊，探访海上研究所"]


func _margin()->void:
	pill(Vector2(1101,373),Vector2(303,573),PAPER,BRASS,14,true,2)
	pill(Vector2(1101,373),Vector2(290,560),Color.TRANSPARENT,Color("cfb780"),11)
	var title:="第 %02d 站"% (index+1)
	if here==index:title+="    ·    在此"
	elif visits.has(index):title+="    ·    已游"
	caption(title,Vector2(1101,110),13,Color("976332"),155.,false)
	caption(Tour.stop_at(index+_start())[1],Vector2(1101,142),27,PINE,151.,false)
	for i in [23,24,27,28]:
		var spot:Vector2=ACTIONS[i].get_center()
		var d:=-1. if i in [23,27] else 1.
		var color:=RED if _hover==i else PINE
		pill(spot,Vector2(44.,41.),color if _hover==i else Color("e8dec2"),Color(BRASS,.56),12)
		stroke([spot+Vector2(-3.5*d,-8.),spot+Vector2(4.2*d,0),spot+Vector2(-3.5*d,8.)],
				PAPER if _hover==i else color,2.4)
	var photo:=Rect2(968,177,266,150)
	draw_rect(photo.grow(5.),Color("e2d3b1"))
	draw_rect(photo.grow(5.),RED if _hover==34 else Color("bd9d62"),false,1.5)
	if _photo:draw_texture_rect(_photo,photo,false)
	caption(Tour.stop_at(index+_start())[2],Vector2(1101,359),23,RED,250.,false)
	caption(Tour.Trails.map_tip(index,rental) if _wild else IDEAS[index],Vector2(1101,389),17,PINE,268.,false,false)
	for j in Tour.PERIODS.size():
		var at:Vector2=ACTIONS[20+j].get_center()
		var on:=j==hour
		var ink:=PAPER if on else PINE
		pill(at,Vector2(84.,41.),PINE if on else Color("e7dcbf"),RED if _hover==20+j else Color.TRANSPARENT,10)
		var symbol:=at-Vector2(23,0)
		draw_circle(symbol,7.,GOLD if on else RED,true,-1.,true)
		if j==2:draw_circle(symbol+Vector2(3,-3),6.,PINE if on else Color("e7dcbf"),true,-1.,true)
		elif j==1:
			draw_rect(Rect2(symbol+Vector2(-9,0),Vector2(18,8)),PINE if on else Color("e7dcbf"))
			draw_line(symbol+Vector2(-9,0),symbol+Vector2(9,0),ink,1.2,true)
			draw_line(symbol+Vector2(-6,4),symbol+Vector2(6,4),ink,1.2,true)
		caption(Tour.PERIODS[j][0],at+Vector2(10,0),17,ink,43.,false)
	caption(Tour.NAMES[actor],Vector2(1101,502),23,PINE,123.,false)
	for a in 4:
		jewel(Vector2(1078.5+15.*a,525),4. if a==actor else 2.5,RED if a==actor else Color("b3a584"))
	pill(Vector2(1101,590),Vector2(265,62),RED if _hover!=25 else Color("953c29"),BRASS,13,true,2)
	if not Controls.is_touch():keycap(Vector2(1030,589),"A" if Controls.is_pad() else "S",PAPER,17)
	caption(["出 发","起 飞","骑 行"][rental] if _wild else "出 发",Vector2(1101,589),25,PAPER,160.,false)
	var note:="← →  时段     ·     Q E  旅伴"
	if Controls.is_pad():note="← →  时段     ·     L R  旅伴"
	elif Controls.is_touch():note="轻点照片切换远近"
	caption(note,Vector2(1101,638),14,PINE,251.,false)


func _markers()->void:
	for i:int in markers:
		var pt:=_pins[i]
		var rect:Rect2=markers[i]
		var picked:=i==index
		var target:=rect.get_center()
		draw_line(pt,target,Color("46271ed1"),3.,true)
		draw_line(pt,target,GOLD if picked else MILK,1.4,true)
	for i in _pins.size():
		var pt:=_pins[i]
		if not FIELD.grow(-7.).has_point(pt):continue
		var picked:=i==index
		var tint:=RED if picked else PINE
		if picked:
			var r:=minf(11.5+_focus*8.+sin(_age*4.)*1.7,
					minf(minf(pt.x-FIELD.position.x,FIELD.end.x-pt.x),minf(pt.y-FIELD.position.y,FIELD.end.y-pt.y))-1.)
			orbit(pt,r,r,GOLD,2.)
		draw_circle(pt,7. if picked else 5.5,tint,true,-1.,true)
		draw_circle(pt,4.2 if picked else 3.4,GOLD if picked else PAPER,true,-1.,true)
	for i:int in markers:
		var box:Rect2=markers[i]
		var spot:=box.get_center()
		var active:=i==index or i+PIN==_hover
		var bg:=RED if i==index else (PINE if active else PAPER)
		var ink:=PAPER if active else PINE
		var edge:=GOLD if active else (RED if here==i else Color("856444"))
		pill(spot,box.size,bg,edge,9,true,2 if active else 1)
		if box.size.x<60.:
			caption("%02d"%(i+1),spot,15,ink,26.,false)
		else:
			var n:=Vector2(box.position.x+14.,spot.y)
			if visits.has(i):pill(n,Vector2(20.,18.),MILK if active else RED,Color.TRANSPARENT,6)
			var num_col:=GOLD if active else RED
			if visits.has(i):num_col=RED if active else MILK
			caption("%02d"%(i+1),n,13,num_col,21.,false)
			caption(Tour.Trails.LIST[i][1] if _wild else NAMES[i],spot+Vector2(10.,0.),16,ink,box.size.x-28.,false)
