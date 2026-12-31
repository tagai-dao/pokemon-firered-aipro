extends "res://scripts/coast/glass_canvas.gd"
## Inventory of the actual stamps, frames and personal bests. No grants,
## travel overrides or story writes. Shortcuts return to the wrist launcher.
signal leave(chapter:int,page:String)
const Cape:=preload("res://scripts/coast/seal.gd")
const Press:=preload("res://scripts/coast/juice_press.gd")
const Store:=preload("res://scripts/coast/curio_station.gd")
const Workshops:=preload("res://scripts/coast/salon.gd")
const Relay:=preload("res://scripts/coast/regatta.gd")
const Results:=preload("res://scripts/coast/regatta_console.gd")
const PINE:=Color("114640")
const PAPER:=Color("fff8e7")
const VER:=Color("ad3d27")
const TEA:=Color("507265")
const FAINT:=Color("d7d8c2")
const CHAPTERS:=[["海岬三印","Headland"],["果汁铺","Fruit press"],["玉虹百工","Workshops"],["港湾与庭院","Port & garden"],["潮汐接力","Time trial"]]
const PHOTOS:=["cape","juice","arcade","port","race"]
const PAGES:=[3,3,18,2,3]
const GO:=Vector2(1046,626)
const BACK:=Vector2(1153,74)
const LEFT:=Vector2(701,626)
const RIGHT:=Vector2(775,626)
var chapter:=0
var slot:=0
var row:=0
var total:=0
var stamps:=[]
var best:Array[float]=[]
var _photo:Texture2D
var _court:Texture2D
var _products:={}
var _clock:=0.
var _elapsed:=0.
var _press:=-1
var _finger:=-2
var _closed:=false
var _hover:=-1
var _boot:=true

func _ready()->void:
	name="FieldJournal"
	z_index=75
	mouse_filter=Control.MOUSE_FILTER_STOP
	fit()
	get_viewport().size_changed.connect(fit)
	add_to_group("field_journal")
	best=Results.times()
	for place in PAGES.size():
		var check:=PackedByteArray()
		for i in int(PAGES[place]):
			check.append(int(_earned(place,i)))
			if place<4:total+=int(check[i])
		stamps.append(check)
	_turn(chapter)
	UiKit.sfx("menu_open")
	_boot=false

func _earned(section:int,n:int)->bool:
	match section:
		0:return bool(Game.flags.get(Cape.MARKS[n],false))
		1:return bool(Game.flags.get("coast_juice_"+str(n),false))
		2:return bool(Game.flags.get(Store.key(n+1),false))
		3:return bool(Game.flags.get("coast_pilot" if n==0 else "coast_garden",false))
		_:return best[n]>0.

func _garden_ok()->bool:
	return slot>=0 and slot<Game.party.size() and not Game.party[slot].egg and Game.party[slot].hp>0

func _turn(index:int)->void:
	chapter=posmod(index,PAGES.size())
	row=maxi(0,stamps[chapter].find(0))
	_elapsed=0.
	var path:="res://assets/coast/postcards/"+str(PHOTOS[chapter])+".webp"
	_photo=load(path) if ResourceLoader.exists(path) else null
	if chapter==3 and not _court:
		var bloom:="res://assets/coast/postcards/bloom.webp"
		if ResourceLoader.exists(bloom):_court=load(bloom)
	if chapter==2 and _products.is_empty():
		for i in 18:
			var art:="res://assets/coast/repertoire/item_%02d.webp"%(i+1)
			if ResourceLoader.exists(art):_products[i]=load(art)
	if not _boot:UiKit.sfx("cursor")
	queue_redraw()

func _action()->String:
	if chapter==4:return "race"
	if chapter==3 and row==1:return "garden" if _garden_ok() else ""
	return "photo"

func _finish(page:="")->void:
	if _closed:return
	_closed=true
	remove_from_group("field_journal")
	hide()
	leave.emit(chapter,page)
	queue_free()

func _tab(i:int)->Vector2:return Vector2(193+i*223,146)
func _line(i:int)->Vector2:
	if chapter==2:return Vector2(739+(i%3)*174,241+(i/3)*61)
	return Vector2(915,(306+i*130) if chapter==3 else (267+i*108))

func _find(at:Vector2)->int:
	if Rect2(BACK-Vector2(61,28),Vector2(122,56)).has_point(at):return 10
	if Rect2(GO-Vector2(135,32),Vector2(270,64)).has_point(at):return 11
	if at.distance_to(LEFT)<37.:return 12
	if at.distance_to(RIGHT)<37.:return 13
	for i in PAGES.size():
		if Rect2(_tab(i)-Vector2(108,26),Vector2(216,52)).has_point(at):return i
	for i in int(PAGES[chapter]):
		var w:=Vector2(86,29) if chapter==2 else Vector2(264,48)
		if Rect2(_line(i)-w,2.*w).has_point(at):return i+20
	return -1

func _select(n:int)->void:
	var next:=posmod(n,PAGES[chapter])
	if row!=next:
		row=next
		UiKit.sfx("cursor")
		queue_redraw()

func _point(e:InputEvent)->void:
	var at:Vector2=(e.position-position)/frame_ratio
	var hit:=_find(at)
	_hover=hit
	if e is InputEventMouseMotion or e is InputEventScreenDrag:return
	if e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_RIGHT and e.pressed:_finish()
		if e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP]:
			_select(row+(1 if e.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1))
		if e.button_index!=MOUSE_BUTTON_LEFT:return
	var finger:int=e.index if e is InputEventScreenTouch else -1
	if e.pressed:
		if _finger==-2:
			_press=hit
			_finger=finger
		return
	if _finger!=finger:return
	_finger=-2
	if hit!=_press or hit<0:return
	if hit>=20:_select(hit-20)
	elif hit==10:_finish()
	elif hit==11:_finish(_action())
	elif hit>=12:_turn(chapter+(-1 if hit==12 else 1))
	elif hit<PAGES.size():_turn(hit)

func _input(e:InputEvent)->void:
	if _closed or not is_visible_in_tree():return
	get_viewport().set_input_as_handled()
	if e is InputEventMouseButton or e is InputEventScreenTouch or e is InputEventMouseMotion or e is InputEventScreenDrag:
		_point(e)
	elif e.is_action_pressed("wrist") or e.is_action_pressed("pk_back") or (e is InputEventKey and e.pressed and not e.echo and e.keycode in [KEY_M,KEY_ESCAPE]):
		_finish()
	elif e.is_action_pressed("pk_left") or e.is_action_pressed("pk_prev"):
		_turn(chapter-1)
	elif e.is_action_pressed("pk_right") or e.is_action_pressed("pk_next"):
		_turn(chapter+1)
	elif e.is_action_pressed("pk_up") or e.is_action_pressed("pk_down"):
		_select(row+(1 if e.is_action_pressed("pk_down") else -1))
	elif e.is_action_pressed("pk_ok") or e.is_action_pressed("pk_pause"):
		_finish(_action())

func _process(delta:float)->void:
	_elapsed+=delta
	_clock+=delta
	if _elapsed<.43 or _clock>.075:
		_clock=0.
		queue_redraw()

func _name(i:int)->String:
	match chapter:
		0:return Cape.CN[i]+"印" if zh else Cape.EN[i]
		1:return Press.CN[i] if zh else Press.EN[i]
		2:return Workshops.NAMES[i+1][0 if zh else 1]
		3:return (["枯叶港 · 定潮楼","腕表 · 花影庭"] if zh else ["Vermilion beacon","Bloom garden"])[i]
		_:return LocalLanguage.text(Relay.TRAILS[i][0])

func _note(i:int)->String:
	match chapter:
		0:return (["月洞门旁","山脊上的草坡","下坡后的八角亭"] if zh else ["Beside the moon gate","On the grassy ridge","In the pavilion by the bay"])[i]
		1:
			if Game.flags.get("coast_juice_star_"+str(i),false):return "三拍全中" if zh else "Perfect press"
			if stamps[1][i]:return "相框已解锁" if zh else "Photo frame unlocked"
			return "等待品尝" if zh else "Not tried yet"
		3:return (["接引三艘船入港","接住三次回传"] if zh else ["Guide three ships to port","Catch three returns"])[i]
		4:
			if best[i]<=0.:return "暂无纪录" if zh else "No time yet"
			return "%.2f 秒"%best[i] if zh else "%.2f s"%best[i]
	return ""

func _tip()->Array:
	match chapter:
		0:return (["从真新镇向东，穿过月洞门。","沿山路前行，靠近印台调查。"] if zh else ["Head east from Pallet Town through the moon gate.","Follow the ridge and inspect the seal stands."])
		1:return (["沿听澜岬的山路，找到海边的果汁车。","选一种口味，指针进入亮区时按下压杆。"] if zh else ["Find the juice cart on the cape by the sea.","Press three times as the needle enters the light."])
		2:return (["进店后，调查左侧展台。转动模型，","让转盘边缘的红印朝向自己，再盖印。"] if zh else ["Inspect the display on the left inside the shop.","Turn the red mark towards you, then stamp."])
		3:
			if row==0:return (["沿枯叶港栈道走到塔前，调查望远镜。","观察船只，用灯光引导它们进港。"] if zh else ["Walk down the pier to the beacon telescope.","Track the boats and signal them into the port."])
			return (["从腕表邀请一位伙伴去庭院玩球。","接住三次回传，就能解锁花影相框。"] if zh else ["Invite a partner to play ball in the garden.","Catch three returns to unlock a floral frame."])
		_:return (["穿过花堤、镜海和云津，带着伙伴冲线。","这里显示这台设备上各队的最佳成绩。"] if zh else ["Cross land, sea and sky to reach the finish.","These are the best times on this device."])

func _stamp(at:Vector2,active:bool,small:=false)->void:
	var r:=10. if small else 18.
	draw_circle(at,r,VER if active else Color("fbf8eb"),true,-1.,true)
	draw_arc(at,r+.8,0.,TAU,32,VER if active else Color("a7b4a1"),1.4,true)
	if active:
		stroke([at+Vector2(-.5,.0)*r,at+Vector2(-.14,.37)*r,at+Vector2(.51,-.38)*r],PAPER,2.5 if small else 3.5)
	else:draw_circle(at,2.3,Color("b8c4ae"))

func _draw()->void:
	# A stitched journal spread on green cloth.
	draw_rect(bounds,Color("0a3437"))
	for j in 7:
		var at:=Vector2(46.,700.)
		orbit(at,130.+j*24.,103.+j*19.,Color("63978664"),1.7,.95*PI,1.17*PI,94)
		orbit(FRAME-at,155.+j*26.,102.+j*21.,Color("63978664"),1.7,-.12*PI,1.14*PI,94)
	var centre:=Vector2(640,360)
	pill(centre+Vector2.DOWN*4.,Vector2(1160,637),Color("b6a679"),Color("cbbf9a"),19,true)
	pill(centre,Vector2(1162,639),PAPER,Color("dfcf9f"),18)
	for x in [68,1212]:
		draw_line(Vector2(x,87),Vector2(x,643),Color("e9dbb9"),1.3,true)
		for y in range(203,586,47):draw_circle(Vector2(x,y),1.46,TEA)
	pill(Vector2(108,83),Vector2(39,40),VER,VER,8)
	caption("游" if zh else "J",Vector2(108,82),24,PAPER,37,false)
	caption("行旅札记" if zh else "Field journal",Vector2(239,82),32,PINE,188,false)
	draw_line(Vector2(372,83),Vector2(820,83),FAINT,1.4,true)
	jewel(Vector2(363,83),4.2,VER)
	jewel(Vector2(828,83),4.2,VER)
	caption(("旅途纪念　" if zh else "Memories   ")+"%d / 26"%total,Vector2(952,82),21,VER,214,false)
	pill(BACK+Vector2(-5,8),Vector2(116,45),Color("e0eadc") if _hover==10 else PAPER,TEA,23)
	caption(("返回" if zh else "Back") if Controls.is_touch() else (("B" if Controls.is_pad() else "A")+"   "+("返回" if zh else "Back")),BACK+Vector2(-5,8),18,PINE,104,false)
	for i in PAGES.size():
		var tab:=_tab(i)
		var current:=chapter==i
		pill(tab,Vector2(212,49),PINE if current else Color("deecde" if _hover==i else "f0ecda"),Color.TRANSPARENT,11)
		caption(CHAPTERS[i][0 if zh else 1],tab-Vector2(21,0),20,MILK if current else PINE,145,false)
		var counter:="%d/%d"%[stamps[i].count(1),PAGES[i]]
		caption(counter,tab+Vector2(73,0),16,GOLD if current else TEA,50.,false)
	# Page preview keeps completed discoveries separate from local race times.
	draw_line(Vector2(632,198),Vector2(632,636),FAINT,1.3,true)
	var t:=smoothstep(0.,.265,_elapsed)
	var pos:=Vector2(354,350+7*(1.-t))
	pill(pos,Vector2(531,303),Color("f1ead1"),Color("ded5b6"),7,true)
	var area:=Rect2(pos-Vector2(257,144),Vector2(514,288))
	var card:=_court if chapter==3 and row==1 and _court else _photo
	if card:draw_texture_rect(card,area,false,Color(1,1,1,.52+t*.48))
	if chapter==2 and _products.has(row):
		draw_rect(area,Color("0f3c3aba"))
		draw_circle(pos,125.,Color("ffeec8"),true,-1.,true)
		draw_arc(pos,119.,0.,TAU,104,Color("be9a56"),1.9,true)
		draw_texture_rect(_products[row],Rect2(pos-Vector2(107,107),Vector2(214,214)),false)
	var sub:="  ·  "+_name(row) if chapter==2 else ""
	var chapter_name:String=(["听澜岬","山海果汁铺","玉虹市","港湾与庭院","潮汐接力"] if zh else ["Windward Cape","Fruit press","Celadon","Port & garden","Tide relay"])[chapter]
	caption(chapter_name+sub,Vector2(356,548),26,PINE,522,false)
	var tip:=_tip()
	for n in 2:caption(tip[n],Vector2(356,593+33*n),19,TEA,523,false,false)
	for i in int(PAGES[chapter]):
		var at:=_line(i)
		var selected:=row==i
		var done:=bool(stamps[chapter][i])
		var short:=chapter==2
		var tone:=PINE if selected else (Color("f3e8cc") if _hover==20+i else Color("f9f6eb"))
		pill(at,Vector2(166,54) if short else Vector2(518,96),tone,PINE if selected else FAINT,9 if short else 14)
		if short:
			caption(_name(i),at-Vector2(13,0),17,MILK if selected else PINE,125,false)
			_stamp(at+Vector2(64,0),done,true)
		else:
			var point:=at-Vector2(211,0)
			draw_arc(point,27.,0.,TAU,42,GOLD if selected else Color("b4bc9c"),1.5,true)
			caption("%02d"%(i+1),point,18,GOLD if selected else TEA,49,false)
			caption(_name(i),at-Vector2(12,16),25,MILK if selected else PINE,308,false)
			caption(_note(i),at+Vector2(-12,18),18,Color("cce5d6") if selected else TEA,320,false,false)
			if chapter==1 and Game.flags.get("coast_juice_star_"+str(i),false):star(at+Vector2(154,0),14,GOLD if selected else VER)
			_stamp(at+Vector2(214,0),done)
	for i in 2:
		var at:=LEFT if i==0 else RIGHT
		pill(at,Vector2(58,53),Color("deecd9") if _hover==12+i else PAPER,TEA,25)
		var arrow:=-1. if i==0 else 1.
		stroke([at+Vector2(-5.*arrow,-10),at+Vector2(5.*arrow,0),at+Vector2(-5.*arrow,10)],PINE,3.)
	var action:=_action()
	var choices:={"photo":["打开合影","Open camera"],"garden":["进入花影庭","Play ball"],"race":["开始接力","Open time trial"],"":["返回选择伙伴","Choose a partner"]}
	var button:String=choices[action][0 if zh else 1]
	pill(GO,Vector2(268,57),Color("be5837") if _hover==11 else VER,Color("903821"),29,true)
	if not Controls.is_touch():keycap(GO-Vector2(94,0),"A" if Controls.is_pad() else "S",GOLD)
	caption(button,GO+Vector2(13 if not Controls.is_touch() else 0,0),22,PAPER,195,false)
