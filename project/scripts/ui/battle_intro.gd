extends Control
## The same HUD serves wild encounters, trainer duels, story matches and
## multiplayer. Only draw information already exposed by this battle.
const Data:=preload("res://scripts/dex.gd")
const UI:=preload("res://scripts/ui/ui_draw.gd")
const INK:=Color("0a202bec")
const GOLD:=Color("ffdc98")
const SOFT:=Color("e8fff4")
const VERMILION:=Color("ee8064")
const JADE:=Color("6fe4cb")
var _bars_tw:Tween
var _amount:=0.
var _telling:=false
var _age:=-1.
var _place:=""
var _call:=""
var _timer:=0.
var _style:=JADE
var _zh:=false
var _full:=false

func _ready()->void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_process(false)

func _set_bars(h:float)->void:
	_amount=h
	queue_redraw()

func bars(on:bool,secs:=.35)->void:
	Audio.play("sfx/battle/bars_slide",-6.)
	if _bars_tw:_bars_tw.kill()
	_telling=on
	_zh=TranslationServer.get_locale().begins_with("zh")
	if on:
		_call=""
		_age=-1.
		_timer=0.
		_style=VERMILION
		_full=is_instance_valid(Battle.wild) and Battle.in_battle
		var hud:=Game.get_hud()
		_place=LocalLanguage.text(String(hud._loc_zone)) if hud else ""
		set_process(true)
	_bars_tw=create_tween()
	_bars_tw.tween_method(_set_bars,_amount,1. if on else 0.,secs).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func cue(line:String,friendly:=false)->bool:
	if not _telling or not _full or not is_visible_in_tree() or Battle.online or Battle.online_guest:return false
	var localized:=LocalLanguage.text(line)
	if localized.length()>62 or localized.contains("\n"):return false
	_call=localized
	_timer=1.67
	_style=JADE if friendly else VERMILION
	queue_redraw()
	return true

func fight()->void:
	Audio.play("sfx/battle/fight")
	_age=.0
	set_process(true)
	queue_redraw()

func _process(dt:float)->void:
	if _age>=0.:
		_age+=dt
		if _age>.815:_age=-1.
	if _timer>0.:
		_timer=maxf(0.,_timer-dt)
	if _age<.0 and not _telling and _amount<=.0005:set_process(false)
	queue_redraw()

func reset()->void:
	if _bars_tw:_bars_tw.kill()
	_telling=false
	_set_bars(0.)
	_call=""
	_timer=.0
	_age=-1.
	set_process(false)

func _type(text:String,mid:Vector2,px:int,color:Color,bound:float,bold:=true)->void:
	if text.is_empty() or bound<=0.:return
	var font:=UiKit.header_font() if bold else UiKit.body_font()
	var length:=font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	if length>bound:px=maxi(10,floori(float(px)*bound/maxf(length,1.)))
	draw_string(font,Vector2(mid.x-bound*.5,mid.y+(font.get_ascent(px)-font.get_descent(px))*.5).round(),text,HORIZONTAL_ALIGNMENT_CENTER,bound,px,color)

func _glint(spot:Vector2,r:float,hue:Color)->void:
	var polygon:=PackedVector2Array()
	for i in 8:polygon.append(spot+Vector2.from_angle(PI*i*.25)*r*(1. if i%2==0 else .284))
	draw_colored_polygon(polygon,hue)

func _draw()->void:
	if size.x<12. or size.y<12.:return
	var u:=clampf(size.y/720.,.68,1.66)
	if _amount>.001:
		var high:=clampf(59.*u,38.,size.y*.11)
		var low:=clampf(81.*u,46.,size.y*.147)
		var y:=high*_amount
		var base:=size.y-low*_amount
		draw_rect(Rect2(0,0,size.x,y),INK)
		draw_rect(Rect2(0,base,size.x,size.y-base),INK)
		draw_line(Vector2(0,y),Vector2(size.x,y),Color(GOLD,.48*_amount),1.4,true)
		draw_line(Vector2(0,base),Vector2(size.x,base),Color(_style,.69*_amount),1.5,true)
		if _amount>.12 and _full:
			_caption(y-high*.5,base+low*.5,u,smoothstep(.29,.89,_amount))
	if _age>=0.:_burst(u)

func _caption(y:float,bottom:float,s:float,fade:float)->void:
	var inset:=28.*s
	var margin:=minf(183.*s,size.x*.325)
	var title:="野外遭遇" if _zh else "Wild encounter"
	if Battle.training:title="对战练习" if _zh else "Practice"
	elif not Battle.trainer_battle.is_empty():title="训练家对战" if _zh else "Trainer battle"
	var stamp:=Vector2(inset+8.*s,y)
	var tint:=Color(GOLD,fade)
	draw_circle(stamp,10.*s,tint,false,1.6,true)
	_glint(stamp,7.5*s,tint)
	var tw:=minf(134.*s,margin-17.*s)
	_type(title,Vector2(inset+(24.*s+tw*.5),y),roundi(21*s),Color(SOFT,fade),tw)
	_type(_place,Vector2(size.x-inset-margin*.5,y),roundi(20*s),tint,margin)
	if size.x>638.*s:
		var left:=inset+margin+7.*s
		draw_line(Vector2(left,y),Vector2(size.x-left,y),Color(GOLD,.32*fade),1.,true)
		for offset in [-1.,1.]:_glint(Vector2(size.x*.5+offset*18.*s,y),3.6*s,tint)
		_glint(Vector2(size.x*.5,y),7.2*s,tint)
	if not is_instance_valid(Battle.wild):return
	var subject:Node=Battle.wild
	var label:=LocalLanguage.text(String(subject.species))
	var lv:="Lv. %d"%int(subject.level)
	var name_box:=minf(size.x*.263,264.*s)
	var a:=Vector2(inset+7.*s,bottom)
	draw_line(a-Vector2.UP*15.*s,a+Vector2.UP*15.*s,Color(VERMILION,fade),4.*s,true)
	var name_w:=minf(name_box-56.*s,UiKit.header_font().get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(31.*s)).x+7.*s)
	_type(label,a+Vector2(16.*s+name_w*.5,0),roundi(31.*s),Color(SOFT,fade),name_w)
	_type(lv,a+Vector2(name_w+58.*s,1.),roundi(18.*s),tint,68.*s)
	var species:=Data.species(String(subject.species))
	var tags:Array=species.get("types",[])
	var edge:=a.x+name_w+110.*s
	if size.x>809.*s:
		for tag in tags:
			var color:=Data.type_color(String(tag)).lerp(Color("112836"),.396)
			var word:=LocalLanguage.text(String(tag).capitalize())
			var w:=maxf(52.*s,UiKit.header_font().get_string_size(word,HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(16.*s)).x+23.*s)
			if edge+w>size.x*.55:break
			UI.rounded(self,Rect2(edge,bottom-15.*s,w,30.*s),Color(color,fade),roundi(13.*s),1.,Color(SOFT,.38*fade))
			_type(word,Vector2(edge+w*.5,bottom),roundi(16.*s),Color(SOFT,fade),w-13.*s)
			edge+=w+8.*s
	if _timer>0.:
		var total:=minf(size.x-edge-inset-9.*s,UiKit.header_font().get_string_size(_call,HORIZONTAL_ALIGNMENT_LEFT,-1,roundi(23.*s)).x+5.*s)
		var alpha:=smoothstep(.0,.185,_timer)*smoothstep(0.,.14,1.67-_timer)*fade
		_type(_call,Vector2(size.x-inset-total*.5+15.*s*(1.-alpha),bottom),roundi(23.*s),Color(_style,alpha),total)

func _burst(u:float)->void:
	var a:=smoothstep(0.,.076,_age)*(1.-smoothstep(.49,.815,_age))
	if a<.005:return
	var settle:=1.-smoothstep(.0,.22,_age)
	var scale_value:=minf(u,size.x/466.)*(1.+.17*settle)
	var o:=Vector2(size.x*.5,size.y*.429)
	draw_set_transform(o,0.,Vector2.ONE*scale_value)
	for side in [-1.,1.]:
		for j in 4:
			var extent:=108.+(j+1)*15.+73.*smoothstep(.0,.7,_age)
			var start:=Vector2(side*(113.+14.*j),-17.+10.*j)
			var end:=Vector2(side*extent,start.y-3.)
			draw_line(start,end,Color(GOLD,a*(.89-.16*j)),1.5,true)
		var mark:=Vector2(side*(142.+52.*_age),-1.)
		_glint(mark,7.,Color(GOLD,a))
	var backing:=PackedVector2Array([Vector2(-126,-31),Vector2(124,-36),Vector2(109,30),Vector2(-137,34)])
	draw_colored_polygon(backing,Color("0c302e",a*.91))
	draw_line(Vector2(-129,-31),Vector2(123,-36),Color(JADE,a),2.3,true)
	draw_line(Vector2(-137,34),Vector2(109,30),Color(GOLD,a),2.2,true)
	_type("开 战" if _zh else "FIGHT",Vector2(-5,-1),44,Color(GOLD,a),208.)
	draw_set_transform(Vector2.ZERO)
