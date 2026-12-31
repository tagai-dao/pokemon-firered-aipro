extends "res://scripts/coast/glass_canvas.gd"
## Workbench camera. The stamp is part of the tabletop's actual mesh.
const Stamp:=preload("res://scripts/coast/curio_station.gd")
const RED:=Color("d6583c")
const PANEL:=Color("0e353cf2")
const BUTTON:=Vector2(994,504)
const QUIT:=Vector2(1198,73)
const WHEEL:=Vector2(415,474)
const LIMIT:=.147
const OBJECTS:=[
	["",""],["三帆木船","Three sails"],["蔷薇拿铁","Rose latte"],["丁香胆瓶","Lilac vase"],
	["孔雀绿绸裙","Silk dress"],["手摇磨豆机","Hand mill"],["星光游戏机","Star cabinet"],
	["藤编面包篮","Reed basket"],["羽笔与手札","Quill and journal"],["层压木球拍","Wooden racquets"],
	["竹提青瓷壶","Celadon kettle"],["折叠皮腔相机","Bellows camera"],["黄铜留声机","Gramophone"],
	["三层蜂蜜蛋糕","Honey cake"],["琥珀浑仪","Amber armillary"],["发条糖果机","Candy machine"],
	["兰花小品","Orchid study"],["浮空烤饼","Floating slice"],["小小织机","Miniature loom"]]
const NOTES:=[
	["",""],["看帆上的横杆，布面在两道杆之间鼓了起来。","Each sail curves between its battens."],
	["花瓣用奶泡画成，杯子上也藏了一朵蔷薇。","The porcelain rose echoes the milk foam."],
	["最顶上的花瓣，比下面的还小一圈。","The smallest petals grow near the tips."],
	["裙摆下的珠子一共有十六颗。","Sixteen pearls line the hem."],
	["豆子从铜漏斗落下，磨好的粉收在小抽屉里。","The lower drawer catches the grounds."],
	["红色摇杆旁有两个按钮，刚好够两个人玩。","Two buttons sit beside the little red stick."],
	["藤条横竖交错，提手用两根藤并着弯成半圆。","Twinned reeds form the basket handle."],
	["翻到一半的日记里夹着一根红书签。","A red ribbon saves the last page."],
	["细线穿过拍框，在中央织出一张网。","Fine strings meet inside a wooden hoop."],
	["壶身通体青釉，金线在壶肩绕了一周。","A gold line follows the celadon shoulder."],
	["镜头后面的皮腔可以像手风琴一样折起来。","The dark bellows fold like an accordion."],
	["从侧面看，铜管在唱盘后面拐了一个弯。","The brass horn curves behind the record."],
	["蜂蜜顺着奶油流下来，顶上是三颗红果。","Three red berries sit above the honey."],
	["三道铜环围着琥珀，正面嵌了一颗四角星。","Three brass rings cradle an amber star."],
	["转动黄铜旋钮，糖果就从下边的小口滚出来。","The little brass knob opens the chute."],
	["白兰和红兰共用一只小口青瓶。","Pink and white orchids share one vase."],
	["托起这一角的细铜架，就藏在饼边下面。","A slim brass frame lifts the slice."],
	["最上面一排横线还没织完，梭子歇在旁边。","The shuttle rests above the unfinished row."]]
signal finished
var inn:Node3D
var title:String
var unit:int
var angle:=.0
var found:=false
var act_time:=.0
var _owned:=false
var _old_menu:=false
var _base:Camera3D
var _camera:Camera3D
var _hud:CanvasLayer
var _hidden:Array[Node3D]=[]
var _zoom:=.0
var _drag:=-1
var _tilt:=.0
var _hold:=0
var _hint:=.0
var _cool:=.0
var _total:=0
var _known:=false
var _ease:=.0
var _age:=.0
var _noise:AudioStreamPlayer

func _ready()->void:
	name="CurioView"
	add_to_group("coast_workbench")
	_hud=Game.get_hud()
	_old_menu=Game.menu_open
	Game.menu_open=true
	_hud.set_overworld_hud_visible(false)
	_base=get_viewport().get_camera_3d()
	z_index=98
	mouse_filter=Control.MOUSE_FILTER_STOP
	fit()
	get_viewport().size_changed.connect(fit)
	_camera=Camera3D.new()
	_camera.near=.021
	_camera.far=72.
	_camera.environment=_base.environment
	_camera.keep_aspect=Camera3D.KEEP_HEIGHT
	if RenderingServer.get_current_rendering_method()!="gl_compatibility":
		var lens:=CameraAttributesPractical.new()
		lens.dof_blur_far_enabled=true
		lens.dof_blur_far_distance=2.966
		lens.dof_blur_far_transition=1.665
		lens.dof_blur_amount=.12
		_camera.attributes=lens
	inn.add_child(_camera)
	_owned=true
	for actor in [Game.get_player()]+get_tree().get_nodes_in_group("companion"):
		if is_instance_valid(actor) and actor.visible:
			_hidden.append(actor)
			actor.hide()
	inn.inspecting=true
	angle=wrapf(float(unit)*2.39996+.62,-PI,PI)
	if absf(angle)<1.136:
		angle+=1.957 if angle>=0 else -1.957
	_total=Stamp.progress()
	_known=Game.flags.get(Stamp.key(unit),false)
	_noise=AudioStreamPlayer.new()
	_noise.stream=preload("res://assets/coast/sound/stamp.wav")
	_noise.bus="SFX"
	_noise.volume_db=-5.
	add_child(_noise)
	_apply()
	_camera.make_current()
	UiKit.sfx("menu_open")

func _apply()->void:
	var pivot:Vector3=inn.wheel.position
	inn.wheel.rotation.y=angle
	var landing:=.331
	if unit in [2,17]:landing=.281
	elif unit in [4,5,6,11,12,13,14,15,16,18]:landing=.461
	var delta:=_ease*.059
	var size_at_near:=2.*_camera.near*tan(deg_to_rad(21.65-_zoom*2.52))
	_camera.set_frustum(size_at_near,Vector2(size_at_near*.301,0.),_camera.near,_camera.far)
	_camera.position=pivot+Vector3(.0,1.167+_tilt+delta,2.179)
	_camera.look_at(inn.to_global(pivot+Vector3(.0,landing-.066,0)),Vector3.UP)

func _restore()->void:
	if not _owned:return
	_owned=false
	if is_instance_valid(_base) and _base.is_inside_tree():_base.make_current()
	if is_instance_valid(_camera):_camera.queue_free()
	if is_instance_valid(inn):
		inn.inspecting=false
		inn._spin=1.767 if found else .0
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
	if not _owned:return
	UiKit.sfx("cancel")
	_restore()
	hide()
	finished.emit()
	queue_free()

func _align()->void:
	if _age<.26 or not _owned:return
	if found:
		close()
		return
	if absf(angle)>LIMIT:
		_hint=1.81
		UiKit.sfx("cancel")
		return
	found=true
	_hint=0.
	_hold=0
	_drag=-1
	angle=0.
	_noise.play()
	if not _known:
		Game.flags[Stamp.key(unit)]=true
		_total=Stamp.progress()
	_apply()

func _turn(step:float)->void:
	angle=wrapf(angle+step,-PI,PI)
	if absf(angle)<LIMIT and _cool<=0.:
		UiKit.sfx("cursor")
		_cool=.86
	_apply()

func _process(dt:float)->void:
	if not is_instance_valid(inn) or not is_instance_valid(inn.wheel):
		close()
		return
	_age+=dt
	_hint=maxf(0.,_hint-dt)
	_cool=maxf(0.,_cool-dt)
	if found:
		act_time+=dt
		_ease=sin(clampf(act_time*4.,0.,PI))
	var move:=Input.get_vector("pk_left","pk_right","pk_up","pk_down")
	if _hold!=0:move.x=float(_hold)
	_tilt=clampf(_tilt-move.y*dt*.972,-.493,1.1)
	# Slower near the stamp, so it is possible to line up with a controller
	# or the keyboard, even on a machine rendering at 15 fps.
	var speed:=lerpf(.767,2.31,smoothstep(.099,.69,absf(angle)))
	_turn(move.x*minf(dt,.077)*speed)
	queue_redraw()

func _input(e:InputEvent)->void:
	if not _owned:return
	if e is InputEventKey or e is InputEventJoypadButton or e is InputEventMouseButton or e is InputEventScreenTouch or e is InputEventScreenDrag:
		get_viewport().set_input_as_handled()
	if e is InputEventMouseMotion or e is InputEventScreenDrag:
		if _drag<0:return
		if e is InputEventScreenDrag and e.index!=_drag:return
		_tilt=clampf(_tilt+e.relative.y*.005/frame_ratio,-.493,1.1)
		_turn(e.relative.x*.0093/frame_ratio)
		get_viewport().set_input_as_handled()
		return
	if e is InputEventMouseButton or e is InputEventScreenTouch:
		if e is InputEventMouseButton:
			if e.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP]:
				if e.pressed:_zoom=clampf(_zoom+(.31 if e.button_index==MOUSE_BUTTON_WHEEL_UP else -.31),-.71,1.)
				return
			if e.button_index!=MOUSE_BUTTON_LEFT:return
		var p:Vector2=get_global_transform_with_canvas().affine_inverse()*e.position
		if not e.pressed:
			_drag=-1
			_hold=0
		elif p.distance_to(QUIT)<44.:
			close()
		elif Rect2(BUTTON-Vector2(172,41),Vector2(344,82)).has_point(p):
			_align()
		elif absf(p.y-WHEEL.y)<51 and absf(p.x-WHEEL.x)<366 and absf(p.x-WHEEL.x)>244:
			_hold=1 if p.x>WHEEL.x else -1
		else:
			_drag=e.index if e is InputEventScreenTouch else 0
		return
	if (e is InputEventKey and e.pressed and not e.echo) or (e is InputEventJoypadButton and e.pressed):
		if e.is_action_pressed("pk_back") or (e is InputEventKey and e.keycode==KEY_ESCAPE):
			close()
		elif e.is_action_pressed("pk_ok") or (e is InputEventKey and e.keycode in [KEY_ENTER,KEY_S,KEY_SPACE]):
			_align()

func _draw()->void:
	if not _owned:return
	var right:=Vector2(994,350)
	var aligned:=absf(angle)<=LIMIT
	var hue:=JADE if aligned else GOLD
	var hint:=_hint>0. and not aligned
	var zh_i:=0 if zh else 1
	pill(right,Vector2(403,460),PANEL,Color("e8cf9588"),28,true,2)
	pill(QUIT,Vector2(65,55),PANEL,Color("ffefb698"),24)
	caption("×",QUIT,34,MILK,45.)
	caption(("玉虹市   /   第 %02d 间" if zh else "CELADON     /     %02d")%unit,right+Vector2(0,-184),17,GOLD,338.)
	caption(OBJECTS[unit][zh_i],right+Vector2(0,-135),34,MILK,337.)
	caption(title,right+Vector2(0,-94),19,Color("a5d8cd"),332.)
	var a:=right+Vector2(0,-60)
	draw_line(a-Vector2(145,0),a+Vector2(145,0),Color("b8915bb6"),1.3,true)
	jewel(a,6.2,GOLD,1.43)
	if not found:
		var action:="将转盘边缘的红印转到正前方" if zh else "Face the red stamp toward you"
		if hint:
			action=("再往左转一点" if angle>0 else "再往右转一点") if zh else ("Rotate left" if angle>0 else "Rotate right")
		if aligned:action="印记已对齐" if zh else "Stamp aligned"
		caption(action,right+Vector2(0,-25),20,RED.lightened(.44) if hint else hue,354.)
		var ruler:=right+Vector2(0,15)
		draw_line(ruler-Vector2(145,0),ruler+Vector2(145,0),Color("85b5a7"),1.6,true)
		for i in range(-9,10):
			var x:=ruler+Vector2(i*16.,.0)
			var y:=Vector2(0,8. if i%3==0 else 4.)
			draw_line(x-y,x+y,Color("b7d8c4"),1.4,true)
		orbit(ruler,14.,14.,JADE,1.8)
		jewel(ruler+Vector2(144.*angle/PI,0),8.,RED if not aligned else JADE,1.42)
		caption(("已收录，仍可再次拓印" if zh else "Already in your collection") if _known else ("每家店各有一枚" if zh else "One impression per shop"),right+Vector2(0,57),17,MILK,332.)
	else:
		var note:String=NOTES[unit][zh_i]
		var split:=note.find("，")+1
		if not zh:split=note.find(" ",int(note.length()*.423))
		if split<=0:split=int(note.length()*.52)
		caption(note.left(split),right+Vector2(0,-27),18,MILK,334.)
		caption(note.substr(split).strip_edges(),right+Vector2(0,1),18,MILK,334.)
		var prize:="拓印完成" if zh else "Impression taken"
		if _total==1 and not _known:prize="已解锁「玉虹百工」合影相框" if zh else "Workshop photo frame unlocked"
		elif _total==18:prize="十八枚印记收齐 · 金箔落款" if zh else "Complete set · Gold leaf"
		caption(prize,right+Vector2(0,53),19,JADE,348.)
	var first:=right+Vector2(-138,97)
	for i in range(18):
		var lit:bool=Game.flags.get(Stamp.key(i+1),false)
		var loc:=first+Vector2(i*16.23,0)
		if i==unit-1:orbit(loc,8.,8.,MILK,1.17)
		jewel(loc,4.1,GOLD if lit else Color("4b6d6a"),1.31)
	pill(BUTTON,Vector2(307,62),GOLD if aligned or found else Color("295451"),GOLD,21,false,2)
	var btn:=("收下   %d / 18" if zh else "Keep    %d / 18")%_total if found else ("拓 印" if zh else "Take impression")
	var key:="A" if Controls.is_pad() else "S"
	caption(("" if Controls.is_touch() else key+"    ")+btn,BUTTON,23,INK if found or aligned else GOLD,292.,not found and not aligned)

	for s in [-1,1]:
		var tip:=WHEEL+Vector2(304*s,0)
		pill(tip,Vector2(64,64),Color("153335e6"),Color("fff2be82"),32,true)
		stroke([tip-Vector2(11*s,10),tip,tip-Vector2(11*s,-10)],GOLD,3.)
	if Controls.is_touch():
		pill(Vector2(640,677),Vector2(403,42),Color("071e24b8"),Color.TRANSPARENT,22)
		caption("左右转动  ·  上下看细节" if zh else "Drag to rotate    ·    Tilt",Vector2(640,677),20,MILK,386.)
	else:
		var bottom:="拖动或方向键旋转    滚轮变焦    Esc 返回" if zh else "Drag or arrows to rotate     Scroll to zoom     Esc to return"
		if Controls.is_pad():bottom="摇杆旋转    A 拓印    B 返回" if zh else "Stick to rotate    A Stamp    B Return"
		pill(Vector2(640,677),Vector2(532,36),Color("071e24b8"),Color.TRANSPARENT,17)
		caption(bottom,Vector2(640,677),16,MILK,505.)
