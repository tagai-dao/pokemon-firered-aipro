extends RefCounted
## Brass cabin lights and shipwright's joinery in room coordinates. The trim
## shares one mesh and never parents gameplay objects or changes a doorway.
const FINISH := preload("res://shaders/shipwright.gdshader")
const WOOD := Color("774536")
const HEART := Color("4d302c")
const TAR := Color("1d313e")
const BLUE := Color("275269")
const EDGE := Color("ad6b31")
const BRASS := Color("e7b65d")
const GOLD := Color("ffde94")
const LINEN := Color("f0ddae")
const GLASS := Color("71cbd8")
const WINE := Color("973f32")
enum { TIMBER, ENAMEL, METAL, WATER, LAMP, WEAVE }

var _points := PackedVector3Array()
var _directions := PackedVector3Array()
var _colors := PackedColorArray()
var _chart := PackedVector2Array()
var _swatches := PackedVector2Array()
var _ids := PackedInt32Array()

func _panel(a:Vector3,b:Vector3,c:Vector3,d:Vector3,dye:Color,finish:int,uv:=PackedVector2Array())->void:
	var n := (c-a).cross(b-a).normalized()
	var start := _points.size()
	_points.append_array(PackedVector3Array([a,b,c,d]))
	for i in 4:
		_directions.append(n)
		_colors.append(dye)
		_swatches.append(Vector2(finish,0))
	if uv.is_empty():
		_chart.append_array(PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]))
	else:_chart.append_array(uv)
	for i in [0,1,2,2,3,0]:_ids.append(start+i)

func _stock(center:Vector3,w:float,h:float,depth:float,dye:Color,finish:=TIMBER)->void:
	var r := Vector3.RIGHT*w*.5
	var u := Vector3.UP*h*.5
	var f := Vector3.BACK*depth*.5
	for basis in [[r,u,f],[-f,u,r],[r,-f,u]]:
		for sign_x:float in [-1.,1.]:
			var edge:Vector3=center+basis[2]*sign_x
			var right:Vector3=basis[0]*sign_x
			var up:Vector3=basis[1]
			_panel(edge-right+up,edge+right+up,edge+right-up,edge-right-up,dye,finish)

func _bezel(at:Vector3,outer:float,inner:float,lip:float,crown:float,dye:Color,finish:int,steps:int)->void:
	for i in steps:
		var p := Vector2.from_angle(i*TAU/steps)
		var q := Vector2.from_angle((i+1)*TAU/steps)
		var a:=Vector3(p.x,p.y,0.)
		var b:=Vector3(q.x,q.y,0.)
		_panel(at+b*outer+Vector3.BACK*lip,at+a*outer+Vector3.BACK*lip,
			at+a*inner+Vector3.BACK*crown,at+b*inner+Vector3.BACK*crown,dye,finish,
			PackedVector2Array([q,p,p*(inner/outer),q*(inner/outer)]))

func _porthole(center:Vector3)->void:
	_bezel(center,.509,.405,-.035,.04,HEART,TIMBER,36)
	_bezel(center,.462,.418,.02,.098,EDGE,METAL,36)
	_bezel(center,.418,.335,.098,.103,BRASS,METAL,36)
	_bezel(center,.335,.313,.103,.119,GOLD,METAL,36)
	_bezel(center,.313,.292,.119,.048,TAR,ENAMEL,36)
	_bezel(center,.296,.0,.057,.057,GLASS,WATER,36)
	for i in 8:
		var direction:=Vector2.from_angle(TAU/8.*i+PI/8.)
		var head:=center+Vector3(direction.x*.374,direction.y*.374,.102)
		_bezel(head,.024,.0,.0,.025,EDGE,METAL,8)
	for side:float in [-1.,1.]:
		_stock(center+Vector3(side*.438,0.,.052),.086,.149,.116,EDGE,METAL)
		_stock(center+Vector3(side*.438,.0,.098),.046,.196,.061,GOLD,METAL)

func _door(at:Vector3,scale:float)->void:
	var radius:=.617*scale
	var h:=1.733*scale
	var z:=.071*scale
	for sign_x:float in [-1.,1.]:
		var post:=at+Vector3(sign_x*(radius+.041),h*.5,z-.064)
		_stock(post,.124,h,.174,BLUE,ENAMEL)
		_stock(post+Vector3(-.045*sign_x,0.,.087),.031,h,.035,BRASS,METAL)
		_stock(post+Vector3(.0,.117-h*.5,.003),.193,.234,.202,HEART)
		_stock(post+Vector3(.0,.242-h*.5,.009),.202,.038,.209,BRASS,METAL)
		_stock(post+Vector3(.0,h*.5-.127,.005),.175,.065,.19,BRASS,METAL)
	_stock(at+Vector3(.0,h+.032,z-.075),2.*radius+.264,.119,.203,TAR,ENAMEL)
	_stock(at+Vector3(.0,h+.095,z-.078),2.*radius+.337,.035,.237,BRASS,METAL)
	# Recessed panels inside the outline of the imported cabin door.
	_stock(at+Vector3(.0,h*.5,z+.006),2.*radius-.057,h-.043,.01,WOOD)
	for panel:Vector2 in [Vector2(.355,.417),Vector2(.753,.311)]:
		var center:=at+Vector3(.0,h*panel.x,z+.016)
		_stock(center,2.*radius-.291,h*panel.y,.018,HEART)
		_stock(center+Vector3.BACK*.013,2.*radius-.333,h*panel.y-.046,.018,EDGE,METAL)
		_stock(center+Vector3.BACK*.022,2.*radius-.352,h*panel.y-.065,.018,WOOD)
	var knob:=at+Vector3(-radius+.132,h*.444,z+.012)
	_stock(knob,.108,.278,.025,TAR,ENAMEL)
	_bezel(knob,.056,.069,.014,.072,EDGE,METAL,16)
	_bezel(knob,.069,.0,.072,.092,GOLD,METAL,16)
	# A raised, enamel room marker echoes the gold thread on the runner.
	z+=.038
	_stock(at+Vector3(.0,h*.765,z+.022),.432,.181,.035,BRASS,METAL)
	_stock(at+Vector3(.0,h*.765,z+.041),.397,.145,.018,TAR,ENAMEL)
	_bezel(at+Vector3(.0,h*.765,z+.052),.058,.0,.0,.013,GOLD,METAL,4)
	for sign_x:float in [-1.,1.]:
		_stock(at+Vector3(sign_x*.119,h*.765,z+.053),.06,.019,.01,EDGE,METAL)
	# Cover only the top of the existing fixed doormat.
	_stock(at+Vector3(.0,.033,.66),1.025,.005,.704,WINE,WEAVE)

func _gallery(z:float,left:float,right:float,h:float)->void:
	if right-left<1.31:return
	var cx:=(left+right)*.5
	var w:=right-left
	_stock(Vector3(cx,.506,z-.043),w,.897,.043,BLUE,ENAMEL)
	_stock(Vector3(cx,.099,z),w,.136,.115,TAR,ENAMEL)
	_stock(Vector3(cx,.922,z),w,.096,.131,HEART)
	_stock(Vector3(cx,.968,z+.002),w,.031,.14,BRASS,METAL)
	var fields:=maxi(1,roundi(w/.8))
	for i in fields+1:
		var x:=left+(w-.047)*i/fields+.0235
		_stock(Vector3(x,.52,z-.018),.038,.728,.059,TAR,ENAMEL)
		_stock(Vector3(x+.013,.52,z+.007),.013,.728,.023,BRASS,METAL)
	_stock(Vector3(cx,h-.066,z),w,.143,.17,HEART)
	_stock(Vector3(cx,h-.157,z-.004),w,.039,.146,BRASS,METAL)
	_porthole(Vector3(cx,1.604,z-.008))
	for side:float in [-1.,1.]:
		if w<1.76:continue
		var base:=Vector3(cx+(w*.5-.167)*side,1.526,z)
		_stock(base,.156,.421,.097,TAR,ENAMEL)
		_stock(base+Vector3(.0,.0,.084),.109,.289,.109,LINEN,LAMP)
		for offset:float in [-.166,.166]:
			_stock(base+Vector3(.0,offset,.078),.165,.056,.143,BRASS,METAL)

func install(room,parent:Node3D,half:Vector2)->void:
	var id := str(room.get_parent().name)
	var w := 2.*half.x+.6
	var south := half.y
	# Cut through the ship's hull. Continue the band down to the water line.
	if room.exit_width<.01:
		_stock(Vector3(.0,.106,south+.238),w,1.015,.167,TAR,ENAMEL)
		_stock(Vector3(.0,.271,south+.319),w,.423,.027,BLUE,ENAMEL)
		_stock(Vector3(.0,.064,south+.334),w,.036,.032,BRASS,METAL)
		_stock(Vector3(.0,.502,south+.324),w,.038,.041,BRASS,METAL)
		_stock(Vector3(.0,.612,south+.145),w+.034,.066,.411,HEART)
		_stock(Vector3(.0,.652,south+.14),w+.062,.036,.431,WOOD)
		_stock(Vector3(.0,.674,south+.239),w+.05,.011,.027,BRASS,METAL)
		var ribs:=maxi(2,roundi(w/1.496))
		for i in ribs+1:
			var x:=(w-.068)*(float(i)/ribs-.5)
			_stock(Vector3(x,.22,south+.347),.081,.732,.054,TAR,ENAMEL)
			for y:float in [.179,.438]:
				_bezel(Vector3(x,y,south+.377),.023,.0,.0,.016,BRASS,METAL,8)
	for side:float in [-1.,1.]:
		_stock(Vector3(side*(half.x+.143),-.212,0.),.33,.466,2.*south,TAR,ENAMEL)
		_stock(Vector3(side*(half.x+.14),room.wall_height+.005,0.),.354,.072,2.*south,HEART)
		_stock(Vector3(side*(half.x+.066),room.wall_height+.039,0.),.037,.011,2.*south,BRASS,METAL)
		if room.wainscot_height>=.93:
			var x:=side*(half.x-.08)
			_stock(Vector3(x,.46,0.),.052,.837,2.*south,BLUE,ENAMEL)
			_stock(Vector3(x,.915,0.),.119,.081,2.*south,HEART)
			_stock(Vector3(x,.956,0.),.123,.022,2.*south,BRASS,METAL)
			_stock(Vector3(x,.084,0.),.115,.126,2.*south,TAR,ENAMEL)
			var divisions:=maxi(1,roundi(south*2.1))
			for i in divisions:
				_stock(Vector3(x-side*.019,.5,(float(i)/divisions-.5)*2.*south),.055,.743,.035,TAR,ENAMEL)
	if id in ["SSAnne1F","SSAnne2F","SSAnneB1F"]:
		var doors: Array[float] = []
		var z := 0.
		var props:Node = room.get_parent().get_node("Props")
		for prop in props.get_children():
			if not str(prop.name).begins_with("CabinDoorModel") or prop.get("model")!="royal_cabin_door":continue
			_door(prop.position,prop.model_scale)
			doors.append(prop.position.x)
			z = prop.position.z
		doors.sort()
		for i in range(1,doors.size()):
			if doors[i]-doors[i-1]<=6.01:
				_gallery(z,doors[i-1]+.802,doors[i]-.802,minf(2.4,room.wall_height))
		if id=="SSAnneB1F" and not doors.is_empty():
			_gallery(z,doors.back()+.802,half.x-.03,room.wall_height)
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=_points
	arrays[Mesh.ARRAY_NORMAL]=_directions
	arrays[Mesh.ARRAY_COLOR]=_colors
	arrays[Mesh.ARRAY_TEX_UV]=_chart
	arrays[Mesh.ARRAY_TEX_UV2]=_swatches
	arrays[Mesh.ARRAY_INDEX]=_ids
	var hull:=ArrayMesh.new()
	hull.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var finish:=ShaderMaterial.new()
	finish.shader=FINISH
	var model:=MeshInstance3D.new()
	model.name="Shipwright"
	model.mesh=hull
	model.material_override=finish
	model.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(model)
