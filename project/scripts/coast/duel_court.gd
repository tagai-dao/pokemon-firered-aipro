extends Control
## Foreground over the two independent actor cameras, beneath the party tokens.
const GOLD := Color("ffda8a")
const TEA := Color("fff1cb")
const LACQUER := Color("091a28")
var labels: Array[String]=[]
var captions: Array[String]=[]
var ink: ShaderMaterial
var quick:=false
var age:=0.
var main:Font
var small:Font
var advance:=true

func _ready()->void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	main=UiKit.title_font()
	small=UiKit.header_font()

func _process(delta:float)->void:
	if not advance:return
	age+=delta*(1.52 if quick else 1.)
	ink.set_shader_parameter("age",age)
	queue_redraw()

func _diamond(p:Vector2,d:float,c:Color,w:=.78)->void:
	draw_colored_polygon(PackedVector2Array([p+Vector2.UP*d,p+Vector2.RIGHT*w*d,p+Vector2.DOWN*d,p+Vector2.LEFT*w*d]),c)

func _text(p:Vector2,text:String,fs:int,col:Color,font:Font,w:float)->void:
	while fs>10 and font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x>w:
		fs-=1
	draw_string(font,p-Vector2(w*.5,0.),text,HORIZONTAL_ALIGNMENT_CENTER,w,fs,col)

func _draw()->void:
	var k:=minf(size.y/720.,size.x/1140.)
	var y:=size.y-110.*k
	var q:=smoothstep(.11,.48,age)
	var offset:=31.*(1.-q)*k
	var center:=Vector2(size.x*.5,size.y*.434)
	var rad:=112.*k
	draw_circle(center,rad,Color(LACQUER,.38*q))
	for r:float in [1.,1.042]:
		draw_arc(center,rad*r,0.,TAU,108,Color(GOLD,.72*q),1.64*k,true)
	for i in 36:
		var a:=float(i)*TAU/36.+age*.228
		_diamond(center+Vector2.from_angle(a)*rad, (7. if i%3==0 else 3.)*k, Color(GOLD,.94*q))
	var breathing:=.5*(size.y-1.02*size.x)
	if breathing>120.*k:
		var pos:=Vector2(center.x,breathing*.5)
		var heading:="训练家对战" if TranslationServer.get_locale().begins_with("zh") else "TRAINER BATTLE"
		var width:=minf(size.x*.62,582.*k)
		var top:=pos-Vector2(width*.5,47.*k)
		draw_rect(Rect2(top,Vector2(width,94.*k)),Color(LACQUER,.85*q))
		for sign_x:float in [-1.,1.]:
			var delta_y:=Vector2(0.,47.*sign_x*k)
			draw_line(top+delta_y+Vector2.DOWN*47.*k,top+delta_y+Vector2(width,47.*k),Color(GOLD,q),2.*k)
			_diamond(pos+Vector2(width*.416*sign_x,0),8.*k,Color(GOLD,q))
		_text(pos+Vector2(0,14.*k),heading,roundi(39.*k),Color(TEA,q),small,width*.74)
	# Two weighted silk bands mask the bottom of cropped character cameras.
	for side in 2:
		var accent:=Color("ffac6a") if side==0 else Color("81e1dc")
		var sign_x:=1. if side==0 else -1.
		var start:=Vector2(float(side)*size.x,y+offset)
		var extent:=size.x*.459
		var inner:=start+Vector2(sign_x*extent,-4.*k)
		var end:=inner-Vector2(sign_x*41.*k,0)
		var lift:=Vector2.UP*112.*k
		draw_colored_polygon(PackedVector2Array([start+lift,inner+lift,end+Vector2(0,22.*k),start+Vector2(0,22.*k)]),Color(LACQUER,.952))
		draw_colored_polygon(PackedVector2Array([start+lift,start+lift*.29,start+lift+Vector2(104.*sign_x*k,0.)]),Color(accent,.14))
		draw_polyline(PackedVector2Array([start+lift,inner+lift,end+Vector2(0,22.*k)]),accent,2.12*k,true)
		var margin:=36.*k
		var line:=inner+Vector2(-sign_x*25.*k,-99.*k)
		draw_line(line,line-Vector2(sign_x*100.*k,0.),Color(accent,.6),1.6*k,true)
		_diamond(line,5.*k,accent)
		var mid:=start+Vector2(sign_x*size.x*.235,0.)
		if side>=labels.size():continue
		var caption:=captions[side]
		var title:=mid-Vector2(0.,76.*k)
		var len:=small.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,maxi(10,roundi(19.*k))).x
		_text(title,caption,maxi(10,roundi(19.*k)),Color(accent,q),small,extent-margin*3.)
		for j:float in [-1.,1.]:
			if len<extent-margin*5.:
				_diamond(title+Vector2(j*(len*.5+17.*k),-7.*k),4.2*k,Color(accent,q))
		_text(mid-Vector2(0.,20.*k),labels[side],maxi(16,roundi(50.*k)),Color(TEA,q),main,extent-margin*3.)
	var baseline:=roundf(size.y-92.*k)
	draw_rect(Rect2(0.,baseline,size.x,size.y-baseline),Color("091724"))
	draw_line(Vector2(0.,baseline),Vector2(size.x,baseline),Color("ebcb8766"),maxf(1.,1.5*k))
	var fold:=size-Vector2(0.,10.*k)
	draw_line(Vector2(0.,fold.y),fold,Color("edcb89ad"),1.68*k)
	for i in 3:
		_diamond(Vector2(size.x*.5+(i-1)*23.*k,baseline+35.*k),(8. if i==1 else 4.)*k,Color("edcb89ad"))
	for i in 64:
		var seed_x:=float(i)*1.7371
		var raw:=Vector2(fposmod(seed_x*.173,1.),fposmod(seed_x*.401-age*(.034+.025*sin(seed_x)),1.))
		if raw.y>.634 or raw.x<.427 and raw.x>.092 or raw.x>.568 and raw.x<.91:continue
		var pin:=raw*size
		var v:=sin(seed_x*2.17+age*3.)
		_diamond(pin,(3.+2.*v)*k,Color(GOLD,.54+.36*v),.61)
