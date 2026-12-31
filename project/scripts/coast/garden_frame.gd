extends RefCounted
## A blossoming branch drawn directly onto the photograph, at export resolution.
const BLOOM:=Color("ffd0c0")
const PORCELAIN:=Color("fff4d1")
const INK:=Color("132e36")
const GLASS:=Color("56bec0")
const GOLD:=Color("ebb463")


static func flower(canvas:Control,c:Vector2,r:float,ang:float,dye:Color)->void:
	for k in 5:
		var scale:=-.087*sin(k*5.16)+1.
		var a:=ang+TAU*k/5.
		var u:=Vector2.from_angle(a)
		var l:=Vector2(-u.y,u.x)
		var face:=PackedVector2Array()
		for p in [Vector2(.082,0.),Vector2(.4,-.261),Vector2(.67,-.315),Vector2(.91,-.234),Vector2(1.,-.061),Vector2(.863,.0),Vector2(.968,.09),Vector2(.865,.228),Vector2(.668,.279),Vector2(.38,.237)]:
			face.append(c+(u*p.x+l*p.y)*r*scale)
		canvas.draw_colored_polygon(face,dye)
		canvas.draw_line(c+u*.15*r,c+u*.667*r,Color("e5826cba"),maxf(1.,r*.053),true)
	canvas.draw_circle(c,r*.183,GOLD,true,-1.,true)
	for k in 5:
		canvas.draw_circle(c+Vector2.from_angle(ang+TAU*k/5.)*r*.284,r*.057,PORCELAIN,true,-1.,true)


static func border(canvas:Control)->void:
	var bounds:Rect2=canvas.bounds
	var c:=bounds.get_center()
	var black:=Color("0c3641")
	canvas.draw_rect(bounds.grow(-5.4),black,false,12.,true)
	canvas.draw_rect(bounds.grow(-7.),GOLD,false,1.72,true)
	canvas.draw_rect(bounds.grow(-15.),Color("fff1cdbc"),false,1.36,true)
	for style in [-1.,1.]:
		var origin:=c+bounds.size*Vector2(style,-style)*.5
		var flip:=Vector2(-style,style)
		var arm:=[Vector2(239,5),Vector2(192,36),Vector2(135,41),Vector2(94,66),Vector2(58,63),Vector2(11,141)]
		var forks:=[arm,[arm[1],Vector2(181,57),Vector2(147,76)],[arm[3],Vector2(69,95),Vector2(88,132)],[arm[4],Vector2(21,49)]]
		for branch in forks:
			var path:=PackedVector2Array()
			for p:Vector2 in branch:path.append(origin+flip*p)
			canvas.draw_polyline(path,black,4.,true)
			canvas.draw_polyline(path,GOLD,1.59,true)
		for p in [Vector2(152,45),Vector2(90,77),Vector2(43,97),Vector2(198,36)]:
			var x:Vector2=origin+p*flip
			var unit:=Vector2.from_angle(p.x)*9.
			var v:=Vector2(-unit.y,unit.x)*.312
			canvas.draw_colored_polygon(PackedVector2Array([x-unit,x+v,x+unit,x-v]),GLASS)
		for index in 6:
			var p:Vector2=[Vector2(65,66),Vector2(159,73),Vector2(187,36),Vector2(75,121),Vector2(106,49),Vector2(34,41)][index]
			flower(canvas,origin+p*flip,[31.,19.,14.,13.,11.,11.][index],index*2.86,BLOOM if index%2==0 else PORCELAIN)
	var mark:=Vector2(bounds.end.x-75.,bounds.end.y-66.)
	canvas.pill(mark,Vector2(61.,72.),Color("ad3725"),PORCELAIN,8,true,2)
	canvas.caption("花",mark+Vector2(.0,-15.),25,PORCELAIN,30.,false)
	canvas.caption("影",mark+Vector2(.0,15.),25,PORCELAIN,30.,false)
