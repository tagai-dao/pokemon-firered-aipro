extends RefCounted
## At conversational eye level the camera sees beyond the top of the two-
## metre maze. This gallery lives entirely outside the playable rectangle.
## Every triangle carries the inward direction of its own side for culling.
const FINISH := preload("res://shaders/stone_vault.gdshader")
var _vertices := PackedVector3Array()
var _edges := PackedVector2Array()
var _paint := PackedVector2Array()
var _random := RandomNumberGenerator.new()
var _eye:Vector2
var _shade:float

func _tri(a:Vector3,b:Vector3,c:Vector3,tone:float)->void:
	_vertices.append(a)
	_vertices.append(b)
	_vertices.append(c)
	for i in 3:
		_edges.append(_eye)
		_paint.append(Vector2(_shade,tone))

func _wall(start:Vector3,end:Vector3,inside:Vector3,h:float)->void:
	var side:=start.direction_to(end)
	var length:=start.distance_to(end)
	_eye=Vector2(inside.x,inside.z)
	# A continuous, distant face picks up the light of the mineral seams.
	_shade=0.
	var a:=start-inside*4.625+Vector3.UP*(h-.474)
	var b:=end-inside*4.625+Vector3.UP*(h-.474)
	var cap:=Vector3.UP*31.
	_tri(a,b,b+cap,.0)
	_tri(b+cap,a+cap,a,.0)
	# Actual ridges behind the wall; the upper and lower outlines have
	# different depths and profiles so they separate as the lens turns.
	for row in 3:
		var count:=ceili(length/[1.12,.812,.691][row])
		var top:=row==1
		var rear:=row==0
		var depth:=3.471 if rear else (2.172 if top else .931)
		var prev:=Vector3.ZERO
		var previous_end:=Vector3.ZERO
		for i in count+1:
			var phase:=float(i)/count
			var location:=start.lerp(end,phase)
			var span:=.0 if i==0 or i==count else _random.randf_range(-.179,.179)
			location+=side*span-inside*(depth+_random.randf_range(-.393,.274))
			var axis:=phase*length
			var wave:=sin(axis*.541+.249*row)+sin(axis*1.141+row*2.)*.41
			var height:=h+.541+.38*wave+_random.randf_range(-.172,.629)
			if rear:height+=.89+.05*wave+_random.randf_range(-.229,.468)
			if top:
				height=h+4.59+1.3*wave-_random.randf_range(.145,1.81)
				height=maxf(height,h+1.81)
			var spine:=location+Vector3.UP*(h+13. if top else h-.41)
			var tip:=location+Vector3.UP*height-inside*_random.randf_range(-.312,.354)
			if i>0:
				_shade=float(row+1)
				var tone:=_random.randf_range(.21,.855)
				_tri(prev,tip,spine,tone)
				_tri(prev,spine,previous_end,tone*.633)
				if not rear and i%2==1:
					# Split facets just beneath the point.
					var peak:=prev.lerp(tip,.551)+inside*.31
					peak.y+=(-1. if top else 1.)*_random.randf_range(.162,.876)
					var mid:=prev.lerp(previous_end,.213)
					_tri(tip,peak,prev,tone*.93)
					_tri(prev,peak,mid,tone*.53)
					_tri(peak,tip,mid,tone*.732)
			prev=tip
			previous_end=spine

func install(host:Node3D,half:Vector2,h:float,kind:int)->void:
	var reach:=half+Vector2(5.,5.)
	_random.seed=71681+roundi(half.x*17.+half.y*35.)
	for s:float in [-1.,1.]:
		_wall(Vector3(-reach.x,0.,s*half.y),Vector3(reach.x,0.,s*half.y),Vector3.FORWARD*s,h)
		_wall(Vector3(s*half.x,0.,-reach.y),Vector3(s*half.x,0.,reach.y),Vector3.LEFT*s,h)
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=_vertices
	arrays[Mesh.ARRAY_TEX_UV]=_paint
	arrays[Mesh.ARRAY_TEX_UV2]=_edges
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var material:=ShaderMaterial.new()
	material.shader=FINISH
	material.set_shader_parameter("mineral",kind)
	var gallery:=MeshInstance3D.new()
	gallery.mesh=mesh
	gallery.material_override=material
	gallery.name="Vault"
	gallery.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(gallery)
