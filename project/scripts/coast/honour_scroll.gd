extends "res://scripts/coast/glass_canvas.gd"
## Foreground lettering at a constant reference scale. This layer never
## receives input. The existing story sequence owns the confirmation.
const BRASS := Color("e7bd79")
const CLOUD := Color("b8dfd6")
const SHADE := Color("0c2630ce")
var group := false
var number := 0
var count := 0
var mon
var title := ""
var champion_name := ""
var date := ""
var elapsed := 0.
var skip_hint := ""

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_viewport().size_changed.connect(fit)
	fit()
	title = LocalLanguage.text("HALL OF FAME")
	champion_name = Game.hero_name()
	var time := Time.get_date_dict_from_system()
	date = "%04d   ·   %02d   ·   %02d" % [time.year,time.month,time.day]

func reveal(member, idx: int, total: int, together: bool) -> void:
	count = total
	mon = member
	number = idx
	elapsed = 0.
	group = together
	skip_hint = ("轻触继续" if zh else "Tap to continue") if Settings.mobile_web else ("确认继续" if zh else "Continue")
	queue_redraw()

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed < .87 or group:
		queue_redraw()

func _insignia(at: Vector2, r: float) -> void:
	draw_circle(at,r,Color("113438af"))
	orbit(at,r,r,BRASS,1.4)
	orbit(at,r*.783,r*.783,BRASS,.83)
	for k in 8:
		var a := k*TAU/8.
		var dir := Vector2(cos(a),sin(a))
		var tangent := Vector2(-dir.y,dir.x)
		var tip := at+dir*r*.695
		var skew := tangent*r*.102
		var mid := at+dir*r*.384
		draw_colored_polygon(PackedVector2Array([tip,mid+skew,at+dir*r*.146,mid-skew]),GOLD)
	draw_circle(at,r*.089,JADE)

func _rule(x: float, y: float, w: float) -> void:
	for dir: float in [-1.,1.]:
		var p := Vector2(x,y)
		draw_line(p+Vector2(dir*14.,0.),p+Vector2(dir*w,.0),Color("fad69495"),1.3,true)
		jewel(p+Vector2(dir*w,0.),2.86,GOLD)
	jewel(Vector2(x,y),5.,GOLD,1.34)

func _draw() -> void:
	if count < 1:
		return
	var u := smoothstep(0.,.448,elapsed)
	var crest := Vector2(75.,64.)
	_insignia(crest,28.)
	caption(title,Vector2(172. if zh else 219.,64.),30 if zh else 26,GOLD,130 if zh else 221)
	if group:
		caption(LocalLanguage.text("POKéMON LEAGUE CHAMPION"),Vector2(640,87-12*u),38,MILK,790)
		_rule(640,114,142)
		caption(champion_name,Vector2(640,595.+(1.-u)*12),43,GOLD,664)
		caption(date,Vector2(640,646),20,CLOUD,450,false,false)
		var cue := Vector2(1149,653)
		if not Settings.mobile_web:
			keycap(cue-Vector2(75,0),"S",GOLD,15)
		caption(skip_hint,cue,19,MILK,110)
		jewel(cue+Vector2(69.,0.),5.4,Color(GOLD,.75+.22*cos(elapsed*3.)),1.21)
		return
	if mon == null:
		return
	var x := 952.+(1.-u)*18.
	var actual := LocalLanguage.text(str(mon.species))
	var nickname := str(mon.nickname)
	var custom := not nickname.is_empty() and nickname != actual and nickname != str(mon.species)
	var display := nickname if custom else actual
	var series := "%02d    /    %02d" % [number+1,count]
	caption(series,Vector2(1169,63),22,CLOUD,178,false,false)
	var pre := "冠军队伍" if zh else "CHAMPION TEAM"
	caption(pre,Vector2(x,184),22,BRASS,325)
	_rule(x,219,153)
	caption(display,Vector2(x,285),57,MILK,462)
	var second := actual+"     " if custom else ""
	second += ("Lv. %d" % mon.level)
	if mon.shiny:
		star(Vector2(x-121.,362.),13.,GOLD)
		star(Vector2(x+121.,362.),13.,GOLD)
	caption(second,Vector2(x,362),30,GOLD,340)
	caption("训练家" if zh else "TRAINER",Vector2(x,436),17,CLOUD,285,false,false)
	caption(champion_name,Vector2(x,478),29,MILK,418)
	for i in count:
		var spot := Vector2(x+(i-(count-1)*.5)*37.,577)
		if i == number: _insignia(spot,13.)
		else: jewel(spot,5.68,BRASS if i<number else Color("8cacaf"),1.18)
