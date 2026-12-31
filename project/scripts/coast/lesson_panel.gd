extends PanelContainer
## A compact, tap-through guide. No input interception or pause handling here.
const SAND := Color("fff4d9")
const GOLD := Color("f6c36c")
const JADE := Color("7ae0c0")
const INK := Color("102736f9")
const SOURCE := "res://assets/coast/style/oak.webp"
var _face: Texture2D
var _page := 0
var _count := 6
var _word := ""
var _font: Font

func _init()->void:
	theme = UiKit.theme()
	_font = UiKit.header_font()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := StyleBoxFlat.new()
	panel.bg_color = INK
	panel.border_color = Color("a5cfbbbd")
	panel.set_corner_radius_all(17)
	panel.set_border_width_all(1)
	panel.shadow_color = Color(.007,.04,.055,.35)
	panel.shadow_size = 9
	panel.shadow_offset = Vector2(0,4)
	panel.content_margin_top = 51.
	panel.content_margin_left = 106.
	panel.content_margin_right = 21.
	panel.content_margin_bottom = 22.
	add_theme_stylebox_override("panel",panel)
	if ResourceLoader.exists(SOURCE):
		_face=load(SOURCE)
	resized.connect(queue_redraw)

func open(index:int,count:int) -> void:
	_page=index
	_count=count
	_word=LocalLanguage.text("Prof. Oak")
	queue_redraw()

func _draw()->void:
	var center:=Vector2(53.,size.y*.5)
	draw_circle(center,38.,Color("366969"))
	draw_circle(center,33.,Color("478478"))
	draw_circle(center+Vector2(7.,-6.),22.,Color("efb76034"))
	if _face:
		draw_texture_rect(_face,Rect2(center-Vector2(38.,38.),Vector2(76.,76.)),false)
	draw_arc(center,39.8,0,TAU,68,Color("ffe0a2a6"),1.15,true)
	draw_arc(center,43.,PI*.77,PI*1.47,30,JADE,2.,true)
	draw_circle(center+Vector2.from_angle(PI*1.47)*43.,2.5,JADE)
	draw_string(_font,Vector2(106,35),_word,HORIZONTAL_ALIGNMENT_LEFT,177.,21,GOLD)
	for i in _count:
		var p:=Vector2(size.x-29.-16.*(_count-1-i),26.)
		var radius:=5.3 if i==_page else 3.9
		var col:=GOLD if i==_page else (JADE if i<_page else Color("63848a"))
		draw_colored_polygon(PackedVector2Array([p+Vector2.UP*radius,p+Vector2.RIGHT*radius,p+Vector2.DOWN*radius,p+Vector2.LEFT*radius]),col)
	draw_line(Vector2(106,44),Vector2(size.x-22.,44),Color("63989376"),1.2,true)
