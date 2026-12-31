extends "res://scripts/coast/glass_canvas.gd"
## Circular field journal. Each slot retains its own local, animated rig. Changing
## selection moves the projection, never the party or the monsters themselves.
signal closed(page: String)
const Guide := preload("res://scripts/coast/guide_voice.gd")
const Portrait := preload("res://scripts/coast/projection.gd")
const Sprites := preload("res://scripts/pokemon_sprites.gd")
const MENU := ["pokedex","bag","save","pokemon","map","trainer"]
const ZH := ["图鉴","背包","保存","队伍","地图","训练师"]
const EN := ["Index","Bag","Save","Party","Map","Profile"]
const COLORS := ["f35c52","f6ad33","9575de","5bc485","36afe9","f07895"]
const TYPES := {"normal":"一般","grass":"草","fire":"火","water":"水","electric":"电","ice":"冰","fighting":"格斗","poison":"毒","ground":"地面","flying":"飞行","psychic":"超能力","bug":"虫","rock":"岩石","ghost":"幽灵","dragon":"龙","dark":"恶","steel":"钢","fairy":"妖精"}
const PALETTE := {"normal":"77766e","grass":"33985d","fire":"d6593c","water":"258bbd","electric":"c08418","ice":"287b99","fighting":"b54c38","poison":"8b55aa","ground":"926635","flying":"537fbd","psychic":"b84875","bug":"829531","rock":"8d7639","ghost":"6c62af","dragon":"5354bb","dark":"62636a","steel":"718493","fairy":"bd5587"}
var selected := 0
var _cursor := -1
var _hover := -1
var _scrim: ColorRect
var _wrist: Control
var _journal_badge:Control
var _portraits := []
var _positions: Array[Vector2] = []
var _diameters: Array[float] = []
var _spin: Array[float] = []
var _time := 0.
var _angle := 0.
var _dest := 0.
var _reveal := 0.
var _closing := false
var _page := ""
var _pressed := -1
var _finger := -1
var _drag := 0.
var _last_dir := 0.
var _swipes := 0
var _swipe_time := 0.
var _play := 3.
var _note := ""
var _noted := 0.
var _confirm := false
var _slot_hint := ""


func _ready() -> void:
	name = "TideDial"
	var labels:=PackedStringArray()
	var digits:=true
	for i in Game.party.size():
		var key:=Controls.key_label("party_%d"%(i+1))
		labels.append(key)
		digits=digits and key==str(i+1)
	_slot_hint="1–%d"%labels.size() if digits and labels.size()>1 else " ".join(labels)
	z_index = 75
	mouse_filter = Control.MOUSE_FILTER_STOP
	fit()
	get_viewport().size_changed.connect(_resize)
	add_to_group("raised_watch")
	_scrim = ColorRect.new()
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scrim.show_behind_parent = true
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/coast_projection.gdshader")
	_scrim.material = mat
	add_child(_scrim)
	_resize()
	_angle = float(selected)
	_dest = _angle
	for mon in Game.party:
		var preview := Portrait.new()
		preview.size = Vector2(260,260)
		preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(preview)
		var card: Dictionary = mon.portrait_card()
		if not mon.egg:
			preview.show_model(mon.art_species,mon.shiny,String(card.get("edition","")),String(card.get("id","")))
		_portraits.append(preview)
		_positions.append(Vector2.ZERO)
		_diameters.append(0.)
		_spin.append(0.)
	_wrist = preload("res://scripts/coast/wrist_view.gd").new()
	add_child(_wrist)
	# The raised sleeve overlaps the lower left corner. Paint the book
	# above the rendered arm so the visible button matches its hit area.
	if _can_change():
		_journal_badge=preload("res://scripts/coast/glass_canvas.gd").new()
		_journal_badge.mouse_filter=Control.MOUSE_FILTER_IGNORE
		_journal_badge.draw.connect(_draw_journal)
		add_child(_journal_badge)
	_wrist.position = Vector2(-44,756)
	_animate(0.)
	var first:=Game.party.size()>1
	Guide.say(self,"dial" if first else ("dawn" if Clock.minutes<600 else "hello"),Vector2(640.,592.),.483,224.)


func _resize() -> void:
	fit()
	_scrim.position = bounds.position
	_scrim.size = bounds.size


func _process(dt: float) -> void:
	_time += dt
	if _noted<=0. and _confirm:
		_confirm = false
	if _closing:
		_reveal = move_toward(_reveal,0.,dt*5.5)
		if _reveal <= .001:
			set_process(false)
			closed.emit(_page)
			return
	else:
		_reveal = move_toward(_reveal,1.,dt*3.38)
	if _portraits.size() != Game.party.size():
		_close("")
		return
	_animate(dt)
	queue_redraw()


func _animate(dt: float) -> void:
	var ease := smoothstep(0.,1.,_reveal)
	_scrim.material.set_shader_parameter("reveal",ease)
	angle_follow(dt)
	_play += dt
	_noted = maxf(_noted-dt,0.)
	_wrist.position = Vector2(-214,559+(1.-ease)*226+sin(_time*1.8)*2.3)
	_wrist.forearm.rotation.x = .055*sin(_time*1.3)+.94*(1.-ease)
	_wrist.modulate.a = ease
	self_modulate.a = smoothstep(.14,.96,_reveal)
	var count := _portraits.size()
	for i in count:
		var phase := _phase(i)
		var forward := (cos(phase)+1.)*.5
		var hero := pow(forward,7.0)
		var size_px := lerpf(112.+13.*forward,264.,hero) * (.72 + .28*ease)
		var point := Vector2(640.+sin(phase)*(367.+82.*(forward-.5)),167.+forward*285.)
		point.y += (1.-ease)*(588.-point.y)
		_positions[i] = point
		_diameters[i] = size_px
		var view: Control = _portraits[i]
		var bounce := sin(clampf(_play*1.55,0.,1.)*PI) if i==selected else 0.
		var lift := 2.7*sin(_time*1.72+i*1.7)+46.*bounce
		view.modulate.a = smoothstep(.12,.75,_reveal)
		view.scale = Vector2.ONE * (size_px/260.)
		view.position = point - Vector2(size_px*.5,size_px*.895+lift)
		view.z_index = int(roundf(forward * 9.))
		view._turn = _spin[i]-.24*sin(phase)+.1*sin(_time*1.22+i)+.5*bounce
		view.pose_clip = &"Attack" if bounce>.15 else &"Idle"


func _phase(i: int) -> float:
	return TAU*(float(i)-_angle)/maxi(1,_portraits.size())


func angle_follow(dt: float) -> void:
	_angle = lerpf(_angle,_dest,1.-exp(-10.8*dt))


func _choose(index: int) -> void:
	var count := _portraits.size()
	_confirm = false
	_noted = 0.
	_cursor = -1
	if count < 2:
		return
	var step := index - selected
	if absi(step)*2 > count:
		step -= signi(step)*count
	_dest += step
	selected = posmod(index,count)
	_play = 3.
	_swipes = 0
	UiKit.sfx("cursor")


func _interact() -> void:
	if _play < .75 or _portraits.is_empty():
		return
	var mon = Game.party[selected]
	if mon.egg or mon.hp <= 0:
		Guide.say(self,"rest",Vector2(640.,592.),.17,27.,true)
		_message("让它休息一会儿吧" if zh else "Let them rest a little")
		return
	_play = 0.
	Audio.cry(mon.species,null,1.,-8.)
	Guide.say(self,"play",Vector2(640.,592.),.631,45.,true)
	_swipes = 0
	var buddy = Game.companions.get(selected)
	if is_instance_valid(buddy) and not buddy.hopping and not buddy.evolving and not buddy.leaving:
		buddy.react_pet()


func _message(label: String) -> void:
	_note = label
	_noted = 2.1


func _blocked(i: int) -> String:
	match i:
		0:
			if not Game.flags.get("has_pokedex",false):
				return "先从研究所领取图鉴" if zh else "Collect the explorer's index first"
		2:
			if not SaveGame.enabled:
				return "体验模式不会写入存档" if zh else "Saving is off in this preview"
		3:
			if Game.party.is_empty():
				return "还没有同行的伙伴" if zh else "No one in the party yet"
		4:
			if Game.item_count("town_map") < 1:
				return "先获得城镇地图" if zh else "A town map is required"
	return ""


func _choose_page(i: int) -> void:
	var reason := _blocked(i)
	if not reason.is_empty():
		_message(reason)
	elif i==2:
		if _confirm:
			_close("save")
		else:
			_confirm = true
			_cursor = 2
			_message("再次确认以保存进度" if zh else "Confirm again to save your progress")
	else:
		_close(MENU[i])


func _close(page: String) -> void:
	if _closing:
		return
	_closing = true
	_page = page


func _tile(i: int) -> Vector2:
	var col := i / 3
	return Vector2((109.+absf(i%3-1)*24.) if col==0 else (1171.-absf(i%3-1)*24.),147.+145.*(i%3))


func _can_change()->bool:
	return not Game.flags.has("aipro_preview_trainer") and not get_tree().has_group("travel_book")


func _under(at: Vector2) -> int:
	if _can_change() and Rect2(61,565,185,48).has_point(at):return 18
	if _can_change() and Rect2(1030,509,183,48).has_point(at):return 17
	if Rect2(61,511,185,54).has_point(at):return 16
	if zh and Rect2(1030,559,183,57).has_point(at):return 15
	if Rect2(234,19,183,55).has_point(at):return 14
	if Rect2(858,19,181,55).has_point(at):
		return 13
	if at.distance_to(Vector2(1211,49)) < 34.:
		return 12
	for i in MENU.size():
		if Rect2(_tile(i)-Vector2(57,54),Vector2(114,119)).has_point(at):
			return i
	if at.distance_to(Vector2(334,516)) < 34.:
		return 10
	if at.distance_to(Vector2(946,516)) < 34.:
		return 11
	if Rect2(375,481,530,70).has_point(at):
		return 3
	for i in _positions.size():
		var d := _diameters[i]
		if at.distance_to(_positions[i]-Vector2(0.,.38*d)) < d*.49:
			return 20+i
	return -1


func _point(e: InputEvent) -> void:
	var at: Vector2 = (e.position - position)/frame_ratio
	var hovered := _under(at)
	if e is InputEventMouseMotion:
		_hover = hovered
		if _journal_badge:_journal_badge.queue_redraw()
	if e is InputEventScreenDrag or e is InputEventMouseMotion:
		if _pressed == 20+selected:
			if e is InputEventScreenDrag and e.index != _finger:
				return
			var dx: float = e.relative.x/frame_ratio
			_drag += absf(dx)
			_spin[selected] += dx*.014
			if absf(dx)>3.:
				if _time-_swipe_time > .38:
					_swipes = 0
				if signf(dx)!=_last_dir:
					_swipes += 1
					_last_dir = signf(dx)
					_swipe_time = _time
					if _swipes>=3 and _drag>58.:
						_interact()
		return
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
			_close("")
		elif e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			_choose(selected+(-1 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1))
		if e.button_index != MOUSE_BUTTON_LEFT:
			return
	if e.pressed:
		_pressed = hovered
		_finger = e.index if e is InputEventScreenTouch else -1
		_drag = 0.
		return
	if e is InputEventScreenTouch and _finger != e.index:
		return
	var hit := _pressed
	_pressed = -1
	if hit != hovered or _drag > 7. or hit < 0:
		return
	if hit != 2:
		_confirm = false
	if hit >= 20:
		if hit-20 == selected:
			_interact()
		else:
			_choose(hit-20)
	elif hit == 18:
		_close("journal")
	elif hit == 17:
		_close("wardrobe")
	elif hit == 16:
		_garden()
	elif hit == 15:
		_toggle_voice()
	elif hit == 14:
		_close("photo")
	elif hit == 13:
		_close("race")
	elif hit == 12:
		_close("")
	elif hit == 10 or hit == 11:
		_choose(selected+(1 if hit==11 else -1))
	elif hit < MENU.size():
		_choose_page(hit)


func _garden()->void:
	if selected>=Game.party.size():
		_message("先邀请一位伙伴同行" if zh else "Bring a partner first")
	elif Game.party[selected].egg or Game.party[selected].hp<=0:
		_message("它还在休息，请换一位伙伴" if zh else "Let them rest and choose another")
	else:
		_close("garden")


func _toggle_voice()->void:
	Guide.toggle(self)
	_message("中文向导已开启" if Guide.enabled() else "向导已静音 · 字幕保留")
	UiKit.sfx("cursor")
	queue_redraw()


func _input(e: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	get_viewport().set_input_as_handled()
	if _closing:
		return
	if e is InputEventMouseButton or e is InputEventScreenTouch or e is InputEventMouseMotion or e is InputEventScreenDrag:
		_point(e)
		return
	var target:=Controls.party_shortcut(e)
	if target>=0:
		_confirm=false
		if target<_portraits.size():
			_choose(target)
		else:
			_message("第 %d 位还没有伙伴"%(target+1) if zh else "Slot %d is empty"%(target+1))
		return
	if _can_change() and ((e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_M) or (e is InputEventJoypadButton and e.pressed and e.button_index==JOY_BUTTON_LEFT_STICK)):
		_close("journal")
	elif _can_change() and ((e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_U) or (e is InputEventJoypadButton and e.pressed and e.button_index==JOY_BUTTON_BACK)):
		_close("wardrobe")
	elif zh and e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_V:
		_toggle_voice()
	elif (e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_C) or (e is InputEventJoypadButton and e.pressed and e.button_index==JOY_BUTTON_RIGHT_STICK):
		_garden()
	elif e.is_action_pressed("photo") or (e is InputEventJoypadButton and e.pressed and e.button_index==JOY_BUTTON_X):
		_close("photo")
	elif (e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_R) or (e is InputEventJoypadButton and e.pressed and e.button_index==JOY_BUTTON_Y):
		_close("race")
	elif e.is_action_pressed("wrist") or e.is_action_pressed("pk_back") or (e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE):
		if _confirm:
			_confirm = false
			_noted = 0.
		else:
			_close("")
	elif e.is_action_pressed("pk_left") or e.is_action_pressed("pk_right"):
		_confirm = false
		var delta := 1 if e.is_action_pressed("pk_right") else -1
		if _cursor<0:
			_choose(selected+delta)
		elif (_cursor<3 and delta>0) or (_cursor>=3 and delta<0):
			_cursor = -1
		else:
			_cursor = posmod(_cursor+3,6)
	elif e.is_action_pressed("pk_up") or e.is_action_pressed("pk_down"):
		_confirm = false
		var step := 1 if e.is_action_pressed("pk_down") else -1
		_cursor = posmod(_cursor+step,6) if _cursor >= 0 else (0 if step>0 else 3)
		UiKit.sfx("cursor")
	elif e.is_action_pressed("pk_next") or e.is_action_pressed("pk_prev"):
		_confirm = false
		_choose(selected+(1 if e.is_action_pressed("pk_next") else -1))
	elif e.is_action_pressed("greet"):
		_interact()
	elif e.is_action_pressed("pk_ok") or e.is_action_pressed("pk_pause"):
		_choose_page(_cursor if _cursor>=0 else 3)
func _draw() -> void:
	if not is_node_ready() or _portraits.size()!=Game.party.size():
		return
	_project()
	_header()
	for i in MENU.size():
		_action(i)
	for i in _portraits.size():
		_slot(i)
	if not _portraits.is_empty():
		_data()
	_footer()


func _project() -> void:
	var source := _wrist.position+Vector2(578,95)
	var apex := Vector2(640,302)
	draw_polygon(PackedVector2Array([source+Vector2(-31,0),Vector2(216,316),Vector2(1064,316),source+Vector2(30,0)]),
		PackedColorArray([Color("51ffe750"),Color("6bfcea08"),Color("7ce7f20d"),Color("65fff662")]))
	for k in 19:
		var u := k/18.
		var end := apex+Vector2((u-.5)*811.,159.-340.*pow(absf(u-.5),2.))
		draw_line(source+Vector2((u-.5)*38.,0.),end,Color(JADE,.06+.025*sin(u*13.+_time)),1.,true)
	lens(apex,Vector2(419,176),Color("59eadc17"))
	orbit(apex,420.,177.,Color(JADE,.22),1.2)
	orbit(apex,398.,168.,Color(JADE,.33),1.)
	orbit(apex,409.,172.,Color(JADE,.55),1.5)
	orbit(apex,360.,144.,Color(JADE,.22),1.)
	orbit(apex,244.,108.,Color(JADE,.29),1.)
	orbit(apex,223.,97.,Color(JADE,.32),1.3)
	orbit(apex,93.,40.,Color(JADE,.25),1.)
	for k in 4:
		var a := _time*.19+PI*.5*k
		orbit(apex,409.,172.,Color("aefcffb3"),2.,a,1.06,30)
		orbit(apex,235.,101.,Color("aefcff80"),1.6,-a,.57,17)
		star(apex+Vector2(cos(a)*409.,sin(a)*172.),5.,JADE)
	for k in 120:
		var v := Vector2.from_angle(TAU*k/120.)
		var p := apex+v*Vector2(398.,168.)
		draw_line(p,p+v*(10. if k%10==0 else 4.),Color(JADE,.68 if k%5==0 else .28),1.18,true)
	for k in 32:
		var u := fposmod(_time*.16+k*.237,1.)
		var v := Vector2.from_angle(k*4.892)
		var p := source.lerp(apex + v*Vector2(404.,185.),u)
		star(p,(2.8+1.5*cos(k*7.9))*sin(u*PI),Color(JADE,.6))


func _draw_journal()->void:
	var layer:=_journal_badge
	var centre:=Vector2(152,590)
	layer.pill(centre,Vector2(168,42),Color("103647fb"),GOLD if _hover==18 else Color("ffe3b8cf"),21,true)
	if not Controls.is_touch():layer.keycap(centre-Vector2(57,0),"LS" if Controls.is_pad() else "M",GOLD)
	var spine:=centre-Vector2(24 if not Controls.is_touch() else 42,0)
	for sign_x in [-1.,1.]:
		layer.stroke([spine+Vector2(0,8),spine+Vector2(10*sign_x,5),spine+Vector2(10*sign_x,-9),spine+Vector2(0,-6),spine+Vector2(0,8)],GOLD,1.8)
	layer.caption("行旅札记" if zh else "Journal",spine+Vector2(52,0),18,MILK,84.)


func _header() -> void:
	var at := Vector2(640,39)
	for side in [-1.,1.]:
		draw_line(at+Vector2(side*92.,0),at+Vector2(side*172.,0),Color(JADE,.68),1.3,true)
		jewel(at+Vector2(side*92.,0),4.,GOLD)
	caption("同行伙伴" if zh else "Companions",at+Vector2(-27,0),24,MILK,134.)
	pill(at+Vector2(59,0),Vector2(60,29),Color("062e45a3"),Color("a8f7e899"))
	caption("%d / %d" % [selected+1 if not _portraits.is_empty() else 0,Game.party.size()],at+Vector2(59,0),16,JADE,54.,false)
	var hud := Game.get_hud()
	var place := LocalLanguage.text(String(hud._loc_zone)) if hud else ""
	if place.is_empty():
		place = Game.hero_name()
	var pin := Vector2(48,44)
	draw_arc(pin,8.,PI*.77,TAU+PI*.23,36,JADE,2.4,true)
	stroke([pin+Vector2(-6,5),pin+Vector2(0,14),pin+Vector2(6,5)],JADE,2.4)
	draw_circle(pin,2.5,MILK)
	caption(place,Vector2(122,47),20,MILK,163.)
	if _can_change():
		var hanger:=Vector2(1122,536)
		pill(hanger,Vector2(163,42),Color("113948f2"),GOLD if _hover==17 else Color("f9d997cf"),21,true)
		if not Controls.is_touch():keycap(hanger-Vector2(58,0),"≡" if Controls.is_pad() else "U",GOLD)
		var mid:=hanger+Vector2(-24 if not Controls.is_touch() else -42,0)
		draw_arc(mid+Vector2(0,-7),3.7,-PI,.5*PI,14,GOLD,2.1,true)
		stroke([mid+Vector2(0,-3),mid+Vector2(0,0),mid+Vector2(12,7),mid+Vector2(-12,7),mid],GOLD,2.)
		caption("旅装" if zh else "Outfit",mid+Vector2(50,0),19,MILK,72.)
	if zh:
		var c:=Vector2(1122,590 if _can_change() else 574)
		var on:=Guide.enabled()
		var ink:=JADE if on else MILK
		pill(c,Vector2(163,44),Color("093241e5"),GOLD if _hover==15 else Color(ink,.61),22,true)
		if not Controls.is_touch():
			keycap(c-Vector2(58,0),"V",ink)
		for j in 4:
			var bar:=c+Vector2(-30.+4.4*j,0)
			var h:=2. if not on else 3.+5.*(.5+.5*cos(6.7*_time+j*2.29))
			draw_line(bar-Vector2.UP*h,bar+Vector2.UP*h,ink,2.87,true)
		caption("中文向导" if on else "仅字幕",c+Vector2(30,0),18,ink,82.)
	var garden:=Vector2(152,538)
	var petal:=Color("ffbdba")
	pill(garden,Vector2(168,44),Color("143441ed"),GOLD if _hover==16 else Color(petal,.81),22,true)
	if not Controls.is_touch():
		keycap(garden-Vector2(57.,0),"RS" if Controls.is_pad() else "C",petal)
	preload("res://scripts/coast/garden_frame.gd").flower(self,garden-Vector2(24,0),12.7,_time*.16,petal)
	caption("花影庭" if zh else "Garden",garden+Vector2(25,0),19,MILK,83.)
	var lens:=Vector2(326,47)
	pill(lens,Vector2(171,44),Color("074354de"),GOLD if _hover==14 else Color(JADE,.64),22,true)
	pill(lens-Vector2(57,0),Vector2(31,28),JADE)
	caption("X" if Controls.is_pad() else Controls.key_label("photo"),lens-Vector2(57,0),16,INK,29.,false)
	var marks:int=preload("res://scripts/coast/seal.gd").progress()
	caption("合影" if zh else "Photo",lens+Vector2(-7,0),19,MILK,63.)
	caption("%s/3"%marks,lens+Vector2(52,0),16,GOLD,44.)
	var race := Vector2(948,47)
	pill(race,Vector2(170,44),Color("074354de"),GOLD if _hover==13 else Color(JADE,.64),22,true)
	pill(race-Vector2(57,0),Vector2(31,28),GOLD)
	caption("Y" if not Input.get_connected_joypads().is_empty() else "R",race-Vector2(57,0),16,INK,29.,false)
	caption("潮汐接力" if zh else "Tide Relay",race+Vector2(17,0),19,MILK,111.)
	caption(Clock.format(Clock.minutes),Vector2(1110,48),22,MILK,119.)
	draw_circle(Vector2(1211,49),21.,Color("123946b5"))
	draw_arc(Vector2(1211,49),20.,0.,TAU,42,GOLD if _hover==12 else Color("eafff5a2"),1.5,true)
	for k in [1.,-1.]:
		draw_line(Vector2(1205,49-k*6.),Vector2(1217,49+k*6.),MILK,2.4,true)


func _slot(i: int) -> void:
	var mon = Game.party[i]
	var p := _positions[i]
	var r := _diameters[i]*.39
	var chosen := i==selected
	var hue := GOLD if chosen else JADE
	lens(p+Vector2(0,5),Vector2(r+5.,r*.231),Color("072c3f8a"))
	lens(p,Vector2(r,r*.22),Color(hue,.34))
	orbit(p,r,r*.22,Color(hue,.24),6.,0.,TAU,48)
	orbit(p,r,r*.22,hue,1.65,0.,TAU,48)
	orbit(p,r*.87,r*.173,Color(MILK,.74),1.,0.,TAU,48)
	var hp := clampf(float(mon.hp)/maxf(mon.max_hp,1.),0.,1.)
	orbit(p+Vector2.DOWN*4,r,r*.22,Color("113a43"),4.,.21,PI-.42,34)
	if hp > .01:
		orbit(p+Vector2.DOWN*4,r,r*.22,Color("5ce7a7") if hp>.31 else Color("ff875b"),3.,PI-.21,-(PI-.42)*hp,34)
	if not _portraits[i].portrait_ready():
		var icon := Sprites.icon_fitted(mon.art_species,160,.94,mon.shiny)
		if icon:
			draw_texture_rect(icon,Rect2(p-Vector2(r,r*2.),Vector2.ONE*2.*r),false,Sprites.tint(mon.species,mon.shiny))
	if not chosen:
		var tag := p+Vector2(0,r*.22+21)
		pill(tag,Vector2(143,28),Color("102f3ace"),Color("90eadd47"),14)
		caption(LocalLanguage.text(mon.display_name),tag+Vector2(-19,0),16,MILK,93.,false)
		caption("Lv.%s"%mon.level if not mon.egg else "—",tag+Vector2(46,0),13,GOLD,44.,false)
	else:
		for k in 4:
			var a := _time*1.47 + k * PI*.5
			star(p+Vector2(cos(a)*(r+18.),sin(a)*r*.2),4.1+2.1*cos(a*2.),GOLD)
		if _play < 1.18:
			for k in 4:
				var u := clampf((_play-k*.107)/.85,0.,1.)
				if u < .004 or u >= .998:
					continue
				var h := p+Vector2((108.+sin(k*6.83+u*4.)*17.)*(-1. if k%2 else 1.),-121.-u*148.)
				heart(h,15.*sin(PI*u),MILK)
				heart(h,12.5*sin(PI*u),Color("ff6680"))


func _data() -> void:
	var m = Game.party[selected]
	var p := Vector2(640,516)
	pill(p,Vector2(530,64),Color("fffcf0f7"),GOLD,32,true,3)
	for k in [-1.,1.]:
		var c := p+Vector2(k*306.,0)
		pill(c,Vector2(40,40),MILK if _hover!=(10 if k<0. else 11) else GOLD, Color.TRANSPARENT,20,true)
		stroke([c+Vector2(-3.*k,-7.),c+Vector2(5.*k,0),c+Vector2(-3.*k,7.)],INK,3.4)
	caption(LocalLanguage.text(m.display_name),p+Vector2(-165.,0),25,INK,162.,false)
	if m.egg:
		caption("孵化中" if zh else "Incubating",p+Vector2(81,0),20,INK,230.,false)
		return
	pill(p+Vector2(-47.,0.),Vector2(68,31),Color("ffcf62"))
	caption("Lv.%s"%m.level,p+Vector2(-47.,0.),16,INK,60.,false)
	caption("HP   %s / %s"%[m.hp,m.max_hp],p+Vector2(67.,-7.),16,INK,130.,false)
	pill(p+Vector2(67.,10.),Vector2(121,10),Color("1b4851"))
	var health := clampf(float(m.hp)/maxf(m.max_hp,1.),0.,1.)
	if health>0.:
		pill(p+Vector2(8.5+58.5*health,10.),Vector2(117.*health,6),Color("36c486") if health>.3 else Color("dc7246"))
	var types: Array = m.types
	for i in mini(types.size(),2):
		var key := String(types[i]).to_lower()
		var label := String(TYPES.get(key,key)) if zh else key.capitalize()
		var spot := p+Vector2(190.,0. if types.size()==1 else -13.+i*26.)
		pill(spot,Vector2(82.,30. if types.size()==1 else 23.),Color(PALETTE.get(key,"3c708a")))
		caption(label,spot,15,MILK,74.,false)
	heart(p+Vector2(246,0),9.,Color("cdbfa7") if int(m.friend)<55 else Color("eb726a"))


func _footer() -> void:
	var foot := Vector2(1041,678)
	if _noted>0.:
		pill(foot,Vector2(429,50),INK,GOLD,24,true)
		caption(_note,foot,19,GOLD,391.,false)
	elif Controls.is_touch():
		pill(foot,Vector2(438,50),Color("103849db"),Color("87ebd980"),25)
		caption("轻触切换伙伴  ·  拖动旋转  ·  摇一摇" if zh else "Tap to select  ·  Swipe to rotate  ·  Shake",foot,17,MILK,393.)
	else:
		pill(foot,Vector2(449,48),Color("0a3444e3"),Color("87ebd974"),24)
		if not Controls.is_pad():
			var keys:="← →" if _slot_hint.is_empty() else _slot_hint+" / ← →"
			var hint:="%s  选伙伴    ↑↓  菜单    %s  确认    %s  互动    %s  返回" if zh else "%s  Pick    ↑↓  Menu    %s  OK    %s  Play    %s  Back"
			caption(hint % [keys,Controls.key_label("pk_ok"),Controls.key_label("greet"),Controls.key_label("pk_back")],foot,16,MILK,427.,false)
			return
		keycap(foot+Vector2(-187,0),"↔",JADE)
		caption("切换" if zh else "Select",foot+Vector2(-143.,0),15,MILK,49.,false)
		keycap(foot+Vector2(-91,0),"↕",JADE)
		caption("菜单" if zh else "Menu",foot+Vector2(-45,0),15,MILK,57.,false)
		keycap(foot+Vector2(10,0),Controls.key_label("greet"),GOLD)
		caption("互动" if zh else "Play",foot+Vector2(54,0),15,MILK,48.,false)
		keycap(foot+Vector2(114,0),Controls.key_label("pk_back"))
		caption("返回" if zh else "Back",foot+Vector2(166,0),15,MILK,54.,false)
func _action(i: int) -> void:
	var on := _cursor==i or _hover==i
	var p := _tile(i)
	var hue := Color(COLORS[i])
	var inactive := not _blocked(i).is_empty()
	if inactive:
		hue = hue.lerp(Color("495f73"),.65)
	draw_set_transform(p,0. if on else -.075 if i<3 else .075,Vector2.ONE*(1.09 if on else 1.))
	if on:
		pill(Vector2.ZERO,Vector2(98,98),Color(GOLD,.21),GOLD,31,true,2)
	pill(Vector2(0,4),Vector2(86,86),hue.darkened(.28),Color(MILK,.26),24,true)
	pill(Vector2.ZERO,Vector2(86,86),hue,Color(MILK,.77),24,false,2)
	pill(Vector2(0,-14),Vector2(77,48),Color("ffffff26"),Color.TRANSPARENT,19)
	for k in 5:
		for j in range(7-k):
			draw_circle(Vector2(9.+j*4.,-32.+k*4.),.92,Color("fffbe955"))
	_icon(i,hue)
	if inactive:
		draw_circle(Vector2(32,31),14.,INK)
		draw_arc(Vector2(32,30),4.,PI,TAU,24,MILK,1.85,true)
		draw_rect(Rect2(26,30,12,8),MILK)
	draw_set_transform(Vector2.ZERO)
	caption(ZH[i] if zh else EN[i],p+Vector2(0.,66.),21,GOLD if on else MILK,149.)


func _icon(i: int, hue: Color) -> void:
	const IVORY := Color("fffdef")
	match i:
		0: # Field journal and magnifier
			pill(Vector2(-3,1),Vector2(44,50),IVORY,Color.TRANSPARENT,8)
			for y in [-13,1,15]:
				pill(Vector2(-23,y),Vector2(12,5),hue,Color.TRANSPARENT,2)
			draw_circle(Vector2(0,-3),13.,hue)
			draw_circle(Vector2(0,-3),7.,IVORY)
			draw_line(Vector2(8,6),Vector2(17,16),hue,5.,true)
		1: # Rucksack
			draw_arc(Vector2(0,-16),11.,PI,TAU,25,IVORY,4.,true)
			pill(Vector2(0,2),Vector2(47,42),IVORY,Color.TRANSPARENT,9)
			stroke([Vector2(-23,-6),Vector2(-7,1),Vector2(7,1),Vector2(23,-6)],hue,4.)
			pill(Vector2(0,3),Vector2(13,13),hue,IVORY,4,false,3)
			draw_line(Vector2(-9,15),Vector2(9,15),hue,3.)
		2: # Save
			pill(Vector2.ZERO,Vector2(48,48),IVORY,Color.TRANSPARENT,6)
			pill(Vector2(-3,-16),Vector2(27,16),hue,Color.TRANSPARENT,3)
			draw_line(Vector2(5,-21),Vector2(5,-13),IVORY,4.)
			pill(Vector2(0,12),Vector2(31,19),hue,Color.TRANSPARENT,4)
			for y in [9,15]:
				draw_line(Vector2(-9,y),Vector2(9,y),IVORY,2.)
		3: # Paw
			for k in 4:
				var a := -PI*.5+(k-1.5)*.732
				draw_circle(Vector2(cos(a)*23.,sin(a)*22.+2.),6.9,IVORY,true,-1.,true)
			draw_circle(Vector2(0,8),12.,IVORY,true,-1.,true)
			for k in [-1,1]:
				draw_circle(Vector2(9*k,14),8.,IVORY,true,-1.,true)
		4: # Folded map
			draw_colored_polygon(PackedVector2Array([Vector2(-26,-12),Vector2(-10,-18),Vector2(9,-10),Vector2(25,-17),Vector2(25,17),Vector2(9,24),Vector2(-10,17),Vector2(-26,23)]),IVORY)
			for x in [-9,9]:
				draw_line(Vector2(x,-10),Vector2(x,22),hue,3.)
			draw_circle(Vector2(6,-10),14.,hue)
			draw_circle(Vector2(6,-10),10.,IVORY)
			draw_circle(Vector2(6,-10),5.,hue)
			stroke([Vector2(-3,-6),Vector2(6,5),Vector2(14,-6)],IVORY,3.)
		5: # ID card
			pill(Vector2(0,2),Vector2(54,38),IVORY,Color.TRANSPARENT,7)
			pill(Vector2(0,-16),Vector2(21,13),IVORY,hue,4,false,3)
			draw_circle(Vector2(-11,-1),6.,hue)
			draw_arc(Vector2(-11,14),8.,PI,TAU,24,hue,5.,true)
			for y in [-3,6]:
				draw_line(Vector2(2,y),Vector2(19,y),hue,4.)
