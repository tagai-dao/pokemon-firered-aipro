extends "res://scripts/coast/glass_canvas.gd"
## The flyleaf occupies the same corner as the field notes, never the path.
const Seal:=preload("res://scripts/coast/seal.gd")
const CINNABAR:=Color("ac3123")
const PAPER:=Color("fff6db")
const MUTED:=Color("59726b")
const STEP_CN:=["穿过月洞门，在林间的印台盖章。","沿土路上坡，寻找大树边的听风印。","走过花林，在水榭旁盖下观潮印。"]
const STEP_EN:=["Find the first seal just beyond the round gate.","Climb the trail to the tall tree on the ridge.","Follow the flowers to the pavilion by the bay."]
var _t:=0.
var _slot:=-1
var _done:=0
var _next:=0


func present(hud:Node,slot:int)->void:
	if not is_instance_valid(hud):
		queue_free()
		return
	for old in hud.get_tree().get_nodes_in_group("imprint_card"):
		old.hide()
		old.queue_free()
	_slot=slot
	_done=Seal.progress()
	for i in Seal.MARKS.size():
		if not Game.flags.get(Seal.MARKS[i],false):
			_next=i
			break
	hud.add_child(self)


func _ready()->void:
	name="ImprintSlip"
	z_index=49
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_to_group("imprint_card")
	get_viewport().size_changed.connect(fit)
	fit()
	modulate.a=.0


func _process(dt:float)->void:
	_t+=dt
	var hud:=Game.get_hud()
	if _t>4.41 or Game.menu_open or Battle.in_battle or Game.cutscene or (hud and hud.is_dialog_open()):
		hide()
		queue_free()
		return
	if _t>.69 and _t<3.83:return
	var fade:=smoothstep(.0,.194,_t)*(1.-smoothstep(3.83,4.37,_t))
	modulate.a=fade
	queue_redraw()


func _draw()->void:
	var u:=smoothstep(0.,.235,_t)
	var origin:=bounds.position+Vector2(43.-82.*(1.-u),49.)
	if Controls.is_touch():origin.y+=71.
	draw_set_transform(origin,0.,Vector2.ONE)
	var bg:=Color("103340b8")
	var a:=Vector2(22,39)
	var p:=Vector2(237,39)
	pill(p+Vector2(0,4),Vector2(388,86),bg,Color.TRANSPARENT,8)
	pill(p,Vector2(388,86),PAPER,Color("bd8a54"),8,true,2)
	draw_line(Vector2(84,3),Vector2(421,3),Color("d8b370"),1.)
	draw_line(Vector2(84,75),Vector2(421,75),Color("d8b370"),1.)
	for f in [0,1]:
		var pos:=Vector2(421,3+72*f)
		jewel(pos,4.,Color("935e31"))
	var pressed:=_slot>=0
	var scale_stamp:=1.+.236*(1.-smoothstep(.0,.19,_t))-.066*sin(PI*clampf((_t-.19)/.164,0.,1.))
	var up:=Vector2(0,-17.*(1.-u))
	var center:=a+Vector2(11,0)+up
	var ink:=CINNABAR if pressed else Color("0f5154")
	var light:=Color("ffeab9")
	pill(center,Vector2.ONE*86*scale_stamp,ink,light,17,true,2)
	pill(center,Vector2.ONE*74*scale_stamp,ink,light,11,false,1)
	var mark:String="听澜" if not pressed else Seal.CN[_slot]
	caption(mark[0],center-Vector2(0,16),int(27*scale_stamp),light,38.,false)
	caption(mark[1],center+Vector2(0,15),int(27*scale_stamp),light,38.,false)
	for x in [-1.,1.]:
		jewel(center+Vector2(x*26.,0),3.,light,2.09)
	var line1:String=("听澜岬  ·  三印游记" if zh else "Windward Cape") if not pressed else (Seal.CN[_slot]+"印  ·  落印" if zh else Seal.EN[_slot]+"  ·  Collected")
	var line2:String=STEP_CN[_next] if zh else STEP_EN[_next]
	if _done==3:
		line1="听澜岬  ·  三印齐集" if zh else "Windward  ·  Complete"
		line2="「听澜」相框已解锁，在腕表里打开合影。" if zh else "Find the Tides frame in your watch camera."
	caption(line1,Vector2(193,23),21,INK,211.,false)
	caption(line2,Vector2(254,54),16,MUTED,322.,false,false)
	for i in 3:
		var spot:=Vector2(323+33*i,24)
		var received:bool=Game.flags.get(Seal.MARKS[i],false)==true
		pill(spot,Vector2.ONE*24,CINNABAR if received else Color("ebd7b6"),Color("b18359"),6)
		caption(str(i+1),spot,15,PAPER if received else INK,22.,false)
		if i==_slot:
			var f:=smoothstep(.15,.65,_t)
			orbit(spot,14.+12.*f,14.+12.*f,Color(CINNABAR,1.-f),1.4)
	draw_set_transform(Vector2.ZERO,0.,Vector2.ONE)
