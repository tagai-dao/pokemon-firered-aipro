extends Control
## Reusable vector ornaments drawn in a 1280 × 720 design space.
const JADE := Color("83fff1")
const INK := Color("092e3a")
const MILK := Color("fffae9")
const GOLD := Color("ffda85")
const FRAME := Vector2(1280,720)
var zh := false
var frame_ratio := 1.
var bounds := Rect2(0,0,1280,720)


func fit() -> void:
	var dims := get_viewport_rect().size
	frame_ratio = minf(dims.x / FRAME.x, dims.y / FRAME.y)
	position = (dims - FRAME*frame_ratio)*.5
	scale = Vector2.ONE * frame_ratio
	size = FRAME
	bounds = Rect2(-position/frame_ratio, dims/frame_ratio)
	zh = TranslationServer.get_locale().begins_with("zh")
	queue_redraw()


func pill(at: Vector2, extent: Vector2, fill: Color, rim := Color.TRANSPARENT, curve := 22, elevated := false, line_width := 1) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.set_corner_radius_all(curve)
	if rim.a > .005:
		sb.set_border_width_all(line_width)
		sb.border_color = rim
	if elevated:
		sb.shadow_color = Color("06222f57")
		sb.shadow_size = 8
		sb.shadow_offset = Vector2(0,4)
	draw_style_box(sb,Rect2(at-extent*.5,extent))


func caption(label: String, at: Vector2, px: int, col := MILK, limit := 460., shadow := true, bold := true) -> void:
	var font := UiKit.header_font() if bold else UiKit.body_font()
	var width := font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	if width > limit:
		px = maxi(10,floori(px * limit / width))
	var baseline := Vector2(at.x-limit*.5,at.y+(font.get_ascent(px)-font.get_descent(px))*.5).round()
	if shadow:
		draw_string_outline(font,baseline+Vector2.DOWN,label,HORIZONTAL_ALIGNMENT_CENTER,limit,px,4,Color("031d286b"))
	draw_string(font,baseline,label,HORIZONTAL_ALIGNMENT_CENTER,limit,px,col)


func stroke(p: Array, col: Color, width := 2.) -> void:
	draw_polyline(PackedVector2Array(p),col,width,true)


func orbit(at: Vector2, rx: float, ry: float, col: Color, width := 1., start := 0., length := TAU, steps := 90) -> void:
	var points := PackedVector2Array()
	points.resize(steps+1)
	for i in steps + 1:
		var a := start+length*i/float(steps)
		points[i] = at + Vector2(cos(a)*rx,sin(a)*ry)
	draw_polyline(points,col,width,true)


func lens(at: Vector2, radius: Vector2, col: Color) -> void:
	draw_set_transform(at,0.,Vector2(1.,radius.y/radius.x))
	draw_circle(Vector2.ZERO,radius.x,col,true,-1.,true)
	draw_set_transform(Vector2.ZERO)


func jewel(at: Vector2, r: float, hue: Color, stretch := 1.) -> void:
	draw_colored_polygon(PackedVector2Array([at + Vector2.LEFT*r,at+Vector2.UP*r*stretch,at+Vector2.RIGHT*r,at+Vector2.DOWN*r*stretch]),hue)


func star(at: Vector2, r: float, col: Color) -> void:
	if r < .55:
		return
	var tips := PackedVector2Array()
	for i in 8:
		tips.append(at + Vector2.from_angle(i*TAU/8.) * r * (.28 if i%2 else 1.0))
	draw_colored_polygon(tips,col)


func heart(c: Vector2, r: float, col: Color) -> void:
	if r < .85:
		return
	var shape := PackedVector2Array()
	for i in 36:
		var t := TAU*i/36.
		shape.append(c + r * Vector2(pow(absf(sin(t)),3.) * signf(sin(t)), (-13.*cos(t)+5.*cos(2.*t)+2.*cos(3.*t)+cos(4.*t))/16.))
	draw_colored_polygon(shape,col)


func keycap(center: Vector2, key: String, hue := MILK, px := 15) -> void:
	var h := float(px+10)
	var w := maxf(h,UiKit.header_font().get_string_size(key,0,-1,px).x + 14.)
	pill(center,Vector2(w,h),hue,Color.TRANSPARENT,8)
	caption(key,center,px,INK,w-6.,false)
