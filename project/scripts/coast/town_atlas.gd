extends "res://scripts/coast/atlas_page.gd"
## Alternate view on the existing TownMapPanel. The parent owns the
## visited list, permission check, confirmation and actual transition.
const GEO:=preload("res://scripts/coast/atlas_points.gd").PINS
const Words:=preload("res://scripts/coast/atlas_names.gd")
const PICTURES:={"pallet_town":"home","viridian_city":"garden","pewter_city":"museum",
	"cerulean_city":"cycle","lavender_town":"lotus","vermilion_city":"port","celadon_city":"arcade",
	"saffron_city":"lane","fuchsia_city":"safari","cinnabar_island":"island","rt_1":"trail"}
const LAYOUT:={"pallet_town":Vector2(-64,22),"pewter_city":Vector2(38,-40),
	"indigo_plateau":Vector2(-10,-43),"vermilion_city":Vector2(68,22),
	"celadon_city":Vector2(-41,-45),"saffron_city":Vector2(44,43),
	"lavender_town":Vector2(-55,-32),"viridian_city":Vector2(-68,-16),
	"fuchsia_city":Vector2(-31,46)}
var panel:Control
var entries:Array
var _zones:=0
var _catalog:Array[int]=[]
var _code:=""


func setup(source:Control)->void:
	panel=source
	entries=source.places
	index=source.index
	hour=2 if Clock.period() in ["night","late_night"] else (1 if Clock.period() in ["sunset","dusk","dawn"] else 0)
	here=panel.find(panel.here.replace("route_","rt_"))
	for i in entries.size():
		if source.is_town(entries[i]):
			_zones+=1
			if source.visited.has(entries[i].id):
				visits[i]=true
				_catalog.append(i)
	_buttons=ACTIONS.duplicate()
	_buttons[35]=Rect2(942,25,139,44)


func _coordinates()->Array:
	var pts:=[]
	for p in entries:pts.append(GEO.get(p.id,Vector3.ZERO))
	return pts


func _read()->void:
	_code=entries[index].id
	var path:="res://assets/coast/postcards/"+String(PICTURES.get(_code,"atlas/"+_code))+".webp"
	_photo=load(path) if ResourceLoader.exists(path) else null


func _route(i:int)->bool:
	return String(entries[i].id).begins_with("rt_")


func _place(i:int)->String:
	return Words.name_of(entries[i]) if zh else String(entries[i].name).capitalize()


func _note()->String:
	if zh:return Words.note_of(_code)
	var blurb:String=entries[index].get("blurb","")
	return blurb.capitalize() if blurb else "Landmark"


func _act(what:int)->void:
	match what:
		23,24:
			if _catalog.is_empty():return
			var q:=_catalog.find(index)
			if q<0:q=-1 if what==24 else 0
			_select(_catalog[posmod(q+(1 if what==24 else -1),_catalog.size())])
		25:
			if panel.can_travel(entries[index]):_done(true)
			else:super._act(29)
		35:
			if here>=0:
				_select(here)
				board.detail(here)
		_:super._act(what)


func _input(e:InputEvent)->void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_W:
		get_viewport().set_input_as_handled()
		_act(35)
		return
	if e is InputEventJoypadButton and e.pressed and e.button_index==JOY_BUTTON_START:
		get_viewport().set_input_as_handled()
		_act(35)
		return
	super._input(e)


func _offset(i:int)->Vector2:
	return LAYOUT.get(entries[i].id,Vector2(0.,-41.))


func _mark_size(i:int)->Vector2:
	if not panel.is_town(entries[i]) and i!=index and i!=here and board.eye.size>4.39:return Vector2.ZERO
	if _route(i) and i!=index and i!=here:return Vector2.ZERO
	var width:=_place(i).length()*(17. if zh else 8.1)+22.
	return Vector2(clampf(width,66.,136.),30.)


func _command(i:int)->String:
	if zh:return {29:"全览" if board.zoom<.54 else "近观",30:"复位",31:"地名",32:"−",33:"+",26:"平面图"}[i]
	return {29:"Wide" if board.zoom<.54 else "View",30:"Reset",31:"Pins",32:"−",33:"+",26:"Flat map"}[i]


func _heading()->void:
	caption("山海舆图" if zh else "Relief map",Vector2(153,45),29,PAPER,142.,false)
	var label:=("已到访   %02d / %d" if zh else "Visited  %02d / %d")%[visits.size(),_zones]
	caption(label,Vector2(309,47),17,GOLD,157.,false)
	var btn:Rect2=_buttons[35]
	pill(btn.get_center(),btn.size,PINE,GOLD if _hover==35 else Color(DEW,.53),10)
	var key:="" if Controls.is_touch() else ("Start  " if Controls.is_pad() else "W  ")
	caption(key+("我的位置" if zh else "Locate"),btn.get_center(),17,DEW if here>=0 else Color("5b9187"),112.,false)


func _footer()->void:
	var hint:="拖动转动   ·   右键平移   ·   滚轮缩放   ·   点击或 ↑ ↓ 选择地点" if zh else "Drag to rotate    ·    Right-drag to pan    ·    Wheel to zoom    ·    Select with ↑ ↓ or click"
	if Controls.is_touch():hint="拖动转动    ·    双指缩放    ·    点选地点    ·    双击看近景" if zh else "Drag to rotate    ·    Pinch to zoom    ·    Tap a place    ·    Double-tap for detail"
	if Controls.is_pad():hint="摇杆转动   ·   ↑ ↓ 选地   ·   ← → 试光   ·   X 近观   ·   Y 标记" if zh else "Stick to rotate   ·   ↑ ↓ Places   ·   ← → Light   ·   X Detail   ·   Y Labels"
	caption(hint,Vector2(477,690),16,DEW,831.,false)
	caption("切换光线只影响沙盘" if zh else "Light affects the map only",Vector2(1100,690),15,Color("a3cfbc"),271.,false)


func _margin()->void:
	pill(Vector2(1101,373),Vector2(303,573),PAPER,BRASS,14,true,2)
	pill(Vector2(1101,373),Vector2(290,560),Color.TRANSPARENT,Color("cfb780"),11)
	var kind:="城镇" if zh else "Town"
	if _route(index):kind="道路" if zh else "Route"
	elif not panel.is_town(entries[index]):kind="地标" if zh else "Landmark"
	caption("%s  ·  %02d / %02d"%[kind,index+1,entries.size()],Vector2(1101,110),14,Color("976332"),161.,false)
	caption(_place(index),Vector2(1101,142),24,PINE,149.,false)
	for i in [23,24,27,28]:
		var spot:Vector2=ACTIONS[i].get_center()
		var d:=-1. if i in [23,27] else 1.
		var hot:bool=_hover==i
		pill(spot,Vector2(44.,41.),RED if hot else Color("e8dec2"),Color(BRASS,.56),12)
		stroke([spot+Vector2(-3.5*d,-8.),spot+Vector2(4.2*d,0),spot+Vector2(-3.5*d,8.)],PAPER if hot else PINE,2.4)
	var photo:=Rect2(968,177,266,150)
	draw_rect(photo.grow(5.),Color("e2d3b1"))
	draw_rect(photo.grow(5.),RED if _hover==34 else Color("bd9d62"),false,1.5)
	if _photo:draw_texture_rect(_photo,photo,false)
	else:
		draw_rect(photo,PINE)
		caption(_place(index),photo.get_center(),19,PAPER,251.,false)
	caption(_note(),Vector2(1101,357),18,PINE,263.,false)
	var allowed:bool=panel.can_travel(entries[index])
	var status:="需先到访" if zh else "Not visited yet"
	if here==index:status="你在这里" if zh else "You are here"
	elif allowed:status="已到访  ·  可以旅行" if zh else "Visited  ·  Travel available"
	elif not panel.is_town(entries[index]):status="沿途风景" if zh else "Sightseeing"
	elif visits.has(index):status="已到访  ·  暂未开放" if zh else "Visited  ·  Closed"
	caption(status,Vector2(1101,389),16,RED,265.,false)
	for j in 3:
		var at:Vector2=ACTIONS[20+j].get_center()
		pill(at,Vector2(84.,41.),PINE if j==hour else Color("e7dcbf"),RED if _hover==20+j else Color.TRANSPARENT,10)
		caption(Tour.PERIODS[j][0] if zh else ["Noon","Sunset","Night"][j],at,17,PAPER if j==hour else PINE,76.,false)
	var legend:="到访城镇" if zh else "Visited towns"
	caption(legend,Vector2(1101,501),19,PINE,135.,false)
	var shortcuts:="Q   /   E"
	if Controls.is_pad():shortcuts="LB   /   RB"
	if Controls.is_touch():shortcuts="‹     ›"
	caption(shortcuts,Vector2(1101,525),13,RED,139.,false)
	pill(Vector2(1101,590),Vector2(265,62),RED if allowed else PINE,GOLD if _hover==25 else BRASS,13,true,2)
	if not Controls.is_touch():keycap(Vector2(1014,589),"A" if Controls.is_pad() else "S",PAPER,17)
	var action:="前往此地" if zh else "Quick travel"
	if not allowed:action=_command(29)
	caption(action,Vector2(1110,589),23,PAPER,162.,false)
	var note:="出发前会再次确认" if zh else "Confirm before leaving"
	if not allowed:note="可切换远近查看" if zh else "Switch between views"
	caption(note,Vector2(1101,638),14,PINE,251.,false)


func _markers()->void:
	for i:int in markers:
		var tip:=_pins[i]
		var dest:Vector2=markers[i].get_center()
		draw_line(tip,dest,Color("442935d1"),3.2,true)
		draw_line(tip,dest,GOLD if i==index else PAPER,1.5,true)
	for i in _pins.size():
		var pt:=_pins[i]
		if not FIELD.grow(-7.).has_point(pt):continue
		var active:=i==index or PIN+i==_hover
		var tint:=RED if active else PINE
		if i==here or active:
			var rad:=minf(12.+sin(_age*4.)*2.,minf(minf(pt.x-FIELD.position.x,FIELD.end.x-pt.x),minf(pt.y-FIELD.position.y,FIELD.end.y-pt.y))-1.)
			orbit(pt,rad,rad,GOLD if active else JADE,2.)
		if _route(i) and not markers.has(i):
			draw_circle(pt,9.5,PAPER,true,-1.,true)
			draw_circle(pt,8.2,tint,true,-1.,true)
			caption(String(entries[i].id).trim_prefix("rt_"),pt,11,MILK,17.,false)
		elif not panel.is_town(entries[i]) and not active:
			jewel(pt,8.,tint)
			jewel(pt,5.,GOLD)
		else:
			draw_circle(pt,6.8 if active else 5.8,tint,true,-1.,true)
			draw_circle(pt,4.2 if active else 3.4,GOLD if active else PAPER,true,-1.,true)
	for i:int in markers:
		var rect:Rect2=markers[i]
		var pt:=rect.get_center()
		var active:=i==index or PIN+i==_hover
		var dark:=active or i==here
		var bg:=RED if active else PINE if i==here else PAPER
		pill(pt,rect.size,bg,GOLD if active else Color("926433"),9,true,2 if i==here or active else 1)
		if rect.size.x<=36.:
			caption("%02d"%(i+1),pt,14,PAPER if dark else PINE,24.,false)
		else:
			var stamped:=visits.has(i)
			var lift:=5. if stamped else 0.
			if stamped:jewel(Vector2(rect.position.x+10.,pt.y),3.6,GOLD if dark else RED,1.27)
			caption(_place(i),pt+Vector2(lift,0),16,PAPER if dark else PINE,rect.size.x-11.-lift*1.6,false)
