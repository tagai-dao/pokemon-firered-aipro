extends "res://scripts/coast/glass_canvas.gd"
## Try the field rig and gear under neutral light before changing any save data.
## No travel, party, collection or story flags are unlocked here.
signal leave(applied:bool)
const Style := preload("res://scripts/coast/travel_style.gd")
const Gear := preload("res://scripts/coast/field_kit.gd")
const Actor := preload("res://scripts/aipro_model_visual.gd")
const PAPER:=Color("fff7df")
const PINE:=Color("174f4d")
const PALE:=Color("51796f")
const VERMILION:=Color("b94b35")
const GLINT:=Color("ffebad")
const PANEL:=Vector2(930,350)
const CENTRE:=Vector2(365,342)
const GO:=Vector2(1026,601)
const BACK:=Vector2(764,601)
const TOOLS:=[Vector2(204,640),Vector2(365,640),Vector2(526,640)]
const PALETTE:=[["c34732","171e2e","eae6da","609abe"],["343846","618e93","f6d090","699993"],["da4e36","343647","5395b4","f5ecdd"],["ef5144","393941","f5efdd","72d1cd"]]
var selected:=0
var worn:=0
var _clock:=0.
var _time_in:=0.
var _wave:=2.
var _failed:=false
var _heading:=-.19
var _desired:=-.19
var _zoom:=.0
var _near:=false
var _hot:=-1
var _press:=-1
var _distance:=.0
var _finger:=-1
var _leaving:=false
var _painted:=""
var _portraits:Array[Texture2D]=[]
var glass:SubViewportContainer
var stage:SubViewport
var lens_camera:Camera3D
var stand:Node3D
var rig:Node3D
var gear:Node

func _ready()->void:
	name="OutfitRoom"
	add_to_group("field_outfit")
	z_index=75
	mouse_filter=Control.MOUSE_FILTER_STOP
	fit()
	get_viewport().size_changed.connect(fit)
	for id:String in Style.KEYS:
		var path:="res://assets/coast/style/%s.webp"%id
		_portraits.append((load(path) as Texture2D) if ResourceLoader.exists(path) else null)
	_build()
	worn=Style.current()
	_choose(worn)
	UiKit.sfx("menu_open")

func _build()->void:
	glass=SubViewportContainer.new()
	glass.mouse_filter=Control.MOUSE_FILTER_IGNORE
	glass.size=Vector2(612,542)
	glass.position=CENTRE-glass.size*.5
	glass.stretch=true
	add_child(glass)
	stage=SubViewport.new()
	stage.own_world_3d=true
	stage.transparent_bg=true
	stage.msaa_3d=Viewport.MSAA_2X if OS.has_feature("web") else Viewport.MSAA_4X
	glass.add_child(stage)
	lens_camera=Camera3D.new()
	lens_camera.near=.025
	lens_camera.far=18.
	lens_camera.fov=23.
	stage.add_child(lens_camera)
	var light:=Environment.new()
	light.background_mode=Environment.BG_COLOR
	light.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	light.ambient_light_color=Color("fff6ef")
	light.ambient_light_energy=.47
	lens_camera.environment=light
	_sun(Vector3(-37,35,-18),.78,Color("ffefd3"))
	_sun(Vector3(-15,-46,6),.28,Color("d2edff"))
	_sun(Vector3(-18,-134,16),.83,Color("9fe9ec"))
	_view()

func _sun(rot:Vector3,light:float,hue:Color)->void:
	var sun:=DirectionalLight3D.new()
	sun.light_color=hue
	sun.light_energy=light
	sun.rotation_degrees=rot
	stage.add_child(sun)

func _choose(index:int)->void:
	if is_instance_valid(stand):
		if selected==posmod(index,4) and not _failed:return
		stand.hide()
		stand.queue_free()
		UiKit.sfx("cursor")
	selected=posmod(index,4)
	_failed=false
	_time_in=0.
	_wave=2.
	stand=Node3D.new()
	stage.add_child(stand)
	stand.rotation.y=_heading
	var sprite:=Sprite3D.new()
	stand.add_child(sprite)
	gear=null
	rig=Actor.attach(sprite,Style.MODEL[selected],1.60,false,true)
	if not rig:
		_failed=true
		return
	rig.set_enabled(true)
	gear=Gear.new()
	gear.equip(sprite,rig)
	gear.remove_from_group("expedition_kit")
	gear.set_process(false)
	rig.pose(Vector3.BACK,&"Idle",.5)

func _view()->void:
	var aim:=Vector3.UP*lerpf(.796,1.241,_zoom)
	lens_camera.position=aim+Vector3(0,lerpf(.262,.033,_zoom),lerpf(4.32,2.13,_zoom))
	lens_camera.look_at(aim)

func _available()->bool:
	return is_instance_valid(rig) and rig._model_ready

func _process(dt:float)->void:
	_clock+=dt
	_time_in+=dt
	_wave+=dt
	_zoom=lerpf(_zoom,1. if _near else 0.,1.-exp(-dt*10.))
	_heading=lerpf(_heading,_desired,1.-exp(-dt*17.))
	stand.rotation.y=_heading
	_view()
	if _available():
		_failed=false
		rig.pose(Vector3.BACK,&"Idle",dt)
		if gear and is_instance_valid(gear._pose):
			gear._pose.phase=_wave
			gear._pose.joy=smoothstep(.0,.25,_wave)*(1.-smoothstep(.95,1.37,_wave))
			gear._pose.grin=.75*gear._pose.joy
	elif _time_in>14.:
		_failed=true
	var key:="%d/%d/%d/%d/%d/%d/%d"%[selected,_hot,int(_near),int(_failed),int(_available()),int(Controls.is_touch()),int(Controls.is_pad())]
	if key!=_painted:
		_painted=key
		queue_redraw()

func _exit(ok:bool)->void:
	if _leaving:return
	if ok:
		if _failed:
			_choose(selected)
			return
		if not _available():return
		if not Style.apply(selected):
			_failed=true
			return
	_leaving=true
	hide()
	remove_from_group("field_outfit")
	UiKit.sfx("menu_close")
	leave.emit(ok)
	queue_free()

func _act(index:int)->void:
	match index:
		0,1,2,3:_choose(index)
		4:_desired+=PI*.5
		5:_near=not _near
		6:
			_desired=-.14+roundf(_heading/TAU)*TAU
			_wave=0.
		7:_exit(false)
		8:_exit(true)
	if index>=4 and index<=6:UiKit.sfx("cursor")

func _hit(at:Vector2)->int:
	for i in 4:
		if Rect2(680,166+96*i,502,91).has_point(at):return i
	for i in 3:
		if Rect2(TOOLS[i]-Vector2(76,27),Vector2(152,54)).has_point(at):return 4+i
	if Rect2(BACK-Vector2(90,35),Vector2(180,70)).has_point(at):return 7
	if Rect2(GO-Vector2(159,35),Vector2(318,70)).has_point(at):return 8
	if Rect2(glass.position,glass.size).has_point(at):return 9
	return -1

func _point(e:InputEvent)->void:
	var p:Vector2=(e.position-position)/frame_ratio
	_hot=_hit(p)
	if e is InputEventMouseMotion or e is InputEventScreenDrag:
		if _press==9 and (e is InputEventMouseMotion or e.index==_finger):
			var dx:float=e.relative.x/frame_ratio
			_desired+=.012*dx
			_distance+=absf(dx)
		return
	if e is InputEventMouseButton and e.button_index!=MOUSE_BUTTON_LEFT:
		if e.pressed:
			match e.button_index:
				MOUSE_BUTTON_RIGHT:_exit(false)
				MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN:
					if _hot==9:_near=e.button_index==MOUSE_BUTTON_WHEEL_UP
					else:_choose(selected-1 if e.button_index==MOUSE_BUTTON_WHEEL_UP else selected+1)
		return
	if e.pressed:
		_press=_hot
		_distance=0.
		_finger=e.index if e is InputEventScreenTouch else -1
	elif e is InputEventMouseButton or e.index==_finger:
		var action:=_press
		_press=-1
		if action==_hot and action>=0 and _distance<6.:_act(action if action!=9 else 6)

func _input(e:InputEvent)->void:
	if _leaving or not is_visible_in_tree():return
	get_viewport().set_input_as_handled()
	if e is InputEventMouseButton or e is InputEventScreenTouch or e is InputEventMouseMotion or e is InputEventScreenDrag:
		_point(e)
		return
	var key:int=e.keycode if e is InputEventKey and e.pressed and not e.echo else -1
	var pad:int=e.button_index if e is InputEventJoypadButton and e.pressed else -1
	if key in [KEY_U,KEY_ESCAPE] or e.is_action_pressed("pk_back") or e.is_action_pressed("wrist"):_exit(false)
	elif key in [KEY_F,KEY_SPACE] or pad==JOY_BUTTON_X:_act(5)
	elif key==KEY_Z or pad==JOY_BUTTON_Y:_act(6)
	elif key==KEY_R or pad==JOY_BUTTON_RIGHT_SHOULDER:_act(4)
	elif pad==JOY_BUTTON_LEFT_SHOULDER:_desired-=PI*.5
	elif e.is_action_pressed("pk_left") or e.is_action_pressed("pk_up"):_choose(selected-1)
	elif e.is_action_pressed("pk_right") or e.is_action_pressed("pk_down"):_choose(selected+1)
	elif key==KEY_ENTER or e.is_action_pressed("pk_ok"):_exit(true)

# Overlapping ridges, a reflected sun and the ferry form a printed backdrop.
func _lake()->void:
	draw_rect(bounds,Color("102e39ea"))
	var sky:=Rect2(44,33,1192,654)
	pill(sky.get_center(),sky.size,Color("e9e8cd"),GLINT,26,true,2)
	draw_circle(Vector2(235,219),114.,Color("e9af6c"),true,-1.,true)
	draw_circle(Vector2(235,219),123.,Color("fff1bb"),false,1.5,true)
	for row in 3:
		var width:=38.+22.*row
		draw_line(Vector2(235-width,287+11*row),Vector2(235+width,287+11*row),Color("fff7d9a4"),3.5,true)
	for b in 3:
		var start:=Vector2(119+46*b,195+13*cos(4.4*b))
		var a:=7.+4.*cos(3.*b)
		stroke([start+Vector2(-a,-a*.62),start+Vector2(-a*.41,-a*.38),start,start+Vector2(a*.41,-a*.59),start+Vector2(a,-a*.82)],PINE,2.1)
	for i in 4:
		var mountains:=PackedVector2Array([Vector2(44,574)])
		for j in 169:
			var x:=44.+j*4.
			var peak:=63.*absf(sin(x*.0116+i*2.25)) + 24.*sin(x*.044+i*3.)+4.2*sin(x*.228)+2.3*sin(x*.63)
			var y:=301.+i*51.+103.*sin((x-86.)*.0053+i*.49)-peak*(1.-.136*i)
			mountains.append(Vector2(x,y))
		mountains.append(Vector2(716,574))
		draw_colored_polygon(mountains,[Color("94b4a761"),Color("75a193a1"),Color("448686ad"),Color("205b62be")][i])
		draw_polyline(mountains,Color("fff6d84f"),1.64,true)
	draw_rect(Rect2(44,483,675,122),Color("236468"))
	draw_rect(Rect2(44,483,674,14),Color("87b8a6"))
	draw_rect(Rect2(44,496,674,21),Color("69a295"))
	draw_rect(Rect2(44,517,674,34),Color("47867d"))
	for j in 139:
		var v:=Vector2(46.+fposmod(j*73.27,586.),484.+fposmod(j*8.49,107.))
		draw_line(v,v+Vector2(4.+fposmod(j*23.53,76.),0),Color("e4f8cc48") if j%3 else Color("8ce8c745"),.76+fmod(j*2.93,1.43),true)
	for j in 4:
		lens(Vector2(361,583+j*2),Vector2(231.-35.*j,19.),Color("082e3441"))
	orbit(Vector2(362,577),232.,18.,Color("ffe9a392"),1.8)
	# Two fine arcs end at the fitted glass.
	for direction in [-1.,1.]:
		var tip:=Vector2(365.+direction*282.,364)
		jewel(tip,5.,GLINT,1.4)
		for d in [1.,-1.]:
			draw_line(tip+Vector2(0,12*d),tip+Vector2(0,53*d),Color("fff4c896"),1.25,true)
	pill(Vector2(366,639),Vector2(644,94),Color("184b50"),Color.TRANSPARENT,22)
	draw_rect(Rect2(44,591,656,57),Color("184b50"))
	var stamp:=Vector2(103,90)
	pill(stamp,Vector2(45,48),VERMILION,PAPER,9,false,2)
	caption("装" if zh else "衣",stamp,27,PAPER,38.,false)
	caption("行旅衣橱" if zh else "Field outfits",Vector2(213,85),31,INK,152.,false)
	draw_line(Vector2(141,111),Vector2(280,111),Color(INK,.61),1.2,true)
	caption("%02d   /   04"%(selected+1),Vector2(588,87),19,INK,94.,false)

func _row(i:int)->void:
	var here:=Vector2(930,211+96*i)
	var active:=i==selected
	var shade:=Color(Style.TONES[i])
	var dark:=PAPER if active else INK
	var sub:=GLINT if active else PALE
	if active:
		pill(here,Vector2(500,89),PINE,Color("ddb575"),18,true,2)
		jewel(here-Vector2(250,0),7.,GLINT,1.18)
	elif _hot==i:
		pill(here,Vector2(500,89),Color("f8ebc9"),shade,18)
	elif i>0 and selected!=i-1:
		draw_line(here-Vector2(226,48),here+Vector2(226,-48),Color(PINE,.19),1.25,true)
	var pin:=here-Vector2(192,0)
	draw_circle(pin,37.,shade,true,-1.,true)
	draw_circle(pin,38.,GLINT if active else Color("ead6a9"),false,1.8,true)
	if _portraits[i]:
		draw_texture_rect(_portraits[i],Rect2(pin-Vector2(39,39),Vector2(78,78)),false)
	else:
		caption("%02d"%(i+1),pin,21,PAPER,56.,false)
	caption(Style.NAMES[i] if zh else Style.ENGLISH[i],here+Vector2(-89,-12),24,dark,115.,false)
	for n in 4:
		draw_circle(here+Vector2(-116+18*n,15),6.42,Color(PALETTE[i][n]),true,-1.,true)
		draw_circle(here+Vector2(-116+18*n,15),6.42,Color(sub,.6),false,1.,true)
	if worn==i:
		var label:=here+Vector2(144,0)
		pill(label,Vector2(129,34),Color(sub,.105),Color(sub,.51),17)
		stroke([label+Vector2(-47,0),label+Vector2(-42,5),label+Vector2(-33,-6)],sub,2.4)
		caption("穿戴中" if zh else "Worn",label+Vector2(11,0),17,sub,74.,false)
	elif Style.original()==i:
		caption("初始旅装" if zh else "Original",here+Vector2(143,0),17,sub,103.,false)
	elif active:
		caption("试穿中" if zh else "Trying on",here+Vector2(143,0),17,sub,114.,false)

func _draw()->void:
	_lake()
	pill(Vector2(935,360),Vector2(602,652),PAPER,Color("f9dead"),25,true,2)
	draw_line(Vector2(672,81),Vector2(810,81),Color(PINE,.45),1.12,true)
	draw_line(Vector2(1050,81),Vector2(1188,81),Color(PINE,.45),1.12,true)
	for side in [-1.,1.]:jewel(Vector2(930+side*120,81),4.5,VERMILION)
	caption("选择旅装" if zh else "Choose an outfit",Vector2(930,81),31,INK,225.,false)
	caption("仅更换外观，姓名与旅程进度保持不变。" if zh else "Your name and story progress stay the same.",Vector2(930,128),18,PALE,520.,false,false)
	for i in 4:_row(i)
	pill(BACK,Vector2(170,58),Color("f3e4bd") if _hot==7 else PAPER,PALE,29)
	caption("返回" if zh else "Back",BACK,22,INK,148.,false)
	pill(GO,Vector2(309,60),Color("db6242") if _hot==8 else VERMILION,Color("c55437"),30,true)
	var note:="穿上旅装" if zh else "Wear outfit"
	if selected==worn:note="回到旅途" if zh else "Return to the field"
	if not _available():note="准备中…" if zh else "Loading…"
	if _failed:note="重新加载" if zh else "Try again"
	caption(note,GO,23,PAPER,258.,false)
	if not Controls.is_touch():
		var helper:="↑ ↓  选择       S  确定       A  返回" if zh else "↑ ↓   Choose       S   Confirm       A   Back"
		if Controls.is_pad():helper="十字键  选择       A  确定       B  返回" if zh else "D-pad   Choose       A   Confirm       B   Back"
		caption(helper,Vector2(930,653),16,PALE,492.,false)
	else:
		caption("左右滑动人物可旋转" if zh else "Drag across the model to rotate",Vector2(930,653),16,PALE,482.,false)
	var tools:=["转身","全身" if _near else "近景","挥手"] if zh else ["Turn","Full" if _near else "Zoom","Wave"]
	for i in 3:
		var pt:Vector2=TOOLS[i]
		pill(pt,Vector2(139,46),Color("386762") if _hot==4+i else Color("14444a"),Color("9ed2bd"),23)
		if not Controls.is_touch():keycap(pt-Vector2(41,0),(["RB","X","Y"] if Controls.is_pad() else ["R","F","Z"])[i],GLINT)
		caption(tools[i],pt+Vector2(0 if Controls.is_touch() else 15,0),19,PAPER,87.,false)
	if not _available():
		pill(CENTRE,Vector2(243,49),PINE,GLINT)
		caption(("旅装未载入" if zh else "Outfit unavailable") if _failed else ("正在准备旅装" if zh else "Preparing outfit"),CENTRE,19,PAPER,216.,false)
