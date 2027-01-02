extends Node3D
## Atmospheric perspective uses the same clock and rain mix as the field.
## Each actual terrain ring is sampled on a circle so there is no azimuth seam.

const MOUNTAINS := preload("res://shaders/vista_mountain.gdshader")
const SUN := preload("res://shaders/coast_sky.gdshader")
const SKY_TEXTURE := "res://assets/coast/cloudbook.png"
static var _meshes: Dictionary = {}
var _surfaces: Array[ShaderMaterial] = []
var _dome: MeshInstance3D
var _swell:=.0
var _ridges:Array[MeshInstance3D]=[]

func register_distant(paint:ShaderMaterial)->void:
	if _surfaces.has(paint):return
	for key in [&"air",&"to_sun",&"night",&"dusk",&"cloud_cover"]:
		paint.set_shader_parameter(key,_surfaces.front().get_shader_parameter(key))
	_surfaces.append(paint)

func unregister_distant(paint:ShaderMaterial)->void:
	_surfaces.erase(paint)


# Used by both the Web export bake and the editor/runtime fallback.
const RINGS := [
	["Juniper", 144., 17.9, 1040, 91, Color("#2c8264"), Color("#72ad67"), .082],
	["FoothillsRing", 218., 39., 960, 83, Color("#2c756c"), Color("#5f9b78"), .196],
	["MountainRing", 319., 72., 864, 27, Color("#326693"), Color("#608bb1"), .34],
]

func _ready() -> void:
	for ring in RINGS:
		_build_ring.callv(ring)
	if ResourceLoader.exists(SKY_TEXTURE):
		var sphere := SphereMesh.new()
		sphere.radius = 414.
		sphere.height = 828.
		sphere.radial_segments = 84
		sphere.rings = 32
		var sky := ShaderMaterial.new()
		sky.shader = SUN
		sky.set_shader_parameter("banks",load(SKY_TEXTURE))
		_dome = _surface("CloudDeck",sphere,sky)
	add_to_group("coast_vista")


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		global_position = Vector3(cam.global_position.x, 0., cam.global_position.z)
		if _dome:
			_dome.position.y = cam.global_position.y
		# Let low saddles reveal water over the sea routes. Move gradually
		# between coastal and inland skylines before crossing the shore.
		var at:=global_position
		var offshore:=.0
		if get_tree().has_group("coast_offing"):
			var south:=smoothstep(145.,205.,at.z)
			offshore=maxf(south,(1.-smoothstep(72.,119.,at.x))*smoothstep(19.,81.,at.z))
		_swell=lerpf(_swell,offshore,1.-exp(-_delta*4.061))
		for i in _ridges.size():
			var radius:=1.+_swell*float([.83,.326,.063][i])
			_ridges[i].scale=Vector3(radius,1.,radius)
			_ridges[i].position.y=-_swell*float([10.437,12.6,13.1][i])


func set_light(state: Dictionary, grey: float) -> void:
	var el := deg_to_rad(float(state.sun_elevation))
	var az := deg_to_rad(float(state.sun_azimuth))
	var beam := Vector3(sin(az)*cos(el), sin(el), -cos(az)*cos(el))
	var night := smoothstep(.3,1.,float(state.windows))
	var dusk := (1. - smoothstep(8.,32.,float(state.sun_elevation))) * (1.-night)
	for mat in _surfaces:
		mat.set_shader_parameter("air",state.sky_horizon)
		mat.set_shader_parameter("to_sun",beam)
		mat.set_shader_parameter("night",night)
		mat.set_shader_parameter("dusk",dusk)
		mat.set_shader_parameter("cloud_cover",clampf(grey,0.,1.))
		if mat.shader == SUN:
			mat.set_shader_parameter("zenith",state.sky_top)


func _surface(label: String, mesh: Mesh, mat: ShaderMaterial) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.name = label
	view.mesh = mesh
	view.material_override = mat
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	view.extra_cull_margin = 40.0
	add_child(view)
	_surfaces.append(mat)
	return view


func _build_ring(label: String, radius: float, max_h: float, segs: int, seed_value: int, grass: Color, crest: Color, haze: float) -> void:
	if not _meshes.has(label):
		var path := "res://data/web_geometry/vista/" + label + ".res"
		if ResourceLoader.exists(path):
			_meshes[label] = load(path)
		else:
			_meshes[label] = _ridge_mesh(radius,max_h,segs,seed_value,grass.srgb_to_linear(),crest.srgb_to_linear())
	var paint := ShaderMaterial.new()
	paint.shader = MOUNTAINS
	paint.set_shader_parameter("haze_strength",haze)
	_ridges.append(_surface(label,_meshes[label],paint))


static func _ridge_mesh(radius: float, max_h: float, segments: int, seed_value: int, base: Color, peak: Color) -> ArrayMesh:
	var scale := FastNoiseLite.new()
	scale.seed = seed_value
	scale.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	scale.frequency = 1.
	scale.fractal_octaves = 5
	scale.fractal_gain = .48
	# Sample tangents across the seam and shade on shared vertices. Per-face
	# normals on nearly radial strips gave the shore vertical bands.
	const STEPS := 10
	var phase:=float(seed_value)*.456
	var pts:=PackedVector3Array()
	for i in segments:
		var a:=TAU*float(i)/segments
		var d:=Vector3(cos(a),0.,sin(a))
		var macro:=scale.get_noise_2d(d.x*2.2,d.z*2.2)
		var fine:=scale.get_noise_2d(d.x*8.5,d.z*8.5)
		var h:=max_h*clampf(.51+.51*macro+.2*fine+.127*cos(a*5.+phase),.14,.926)
		var crest:=radius+sin(a*4.+phase)*11.
		for j in STEPS+1:
			var t:=float(j)/STEPS
			var p:=d.rotated(Vector3.UP,(1.-t)*(.094*macro+sin(a*4.+phase)*.018))
			var spur:=scale.get_noise_2d(p.x*14.+t*1.47,p.z*14.-.936*t)
			var groove:=scale.get_noise_2d(p.x*38.-t*4.1,p.z*38.+t*3.38)
			var terrace:=sin(PI*t)
			var ridge:=(.537*spur+.333*fine+.13*groove)
			var r:=crest-38.*(1.-t)-ridge*terrace*minf(max_h*.49,12.4)
			var slope:=lerpf(-9.,h,pow(t,1.184))+max_h*.249*ridge*terrace
			if j==STEPS:slope+=scale.get_noise_2d(d.x*93.,d.z*93.)*minf(1.55,max_h*.05)
			pts.append(d*r+Vector3.UP*slope)
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step:=STEPS+1
	for i in segments:
		var before:=posmod(i-1,segments)*step
		var after:=(i+1)%segments*step
		for j in step:
			var k:=i*step+j
			var v:=pts[k]
			var along:=pts[after+j]-pts[before+j]
			var height:=pts[k+int(j<STEPS)]-pts[k-int(j>0)]
			var n:=along.cross(height).normalized()
			if n.dot(Vector3(v.x,0.,v.z))>0.:n=-n
			var altitude:=clampf((v.y+6.)/(max_h+6.),0.,1.)
			st.set_color(base.lerp(peak,altitude))
			st.set_uv(Vector2(float(j)/STEPS,altitude))
			st.set_normal(n)
			st.add_vertex(v)
			if j<STEPS:
				for idx in [k,k+1,after+j+1,k,after+j+1,after+j]:st.add_index(idx)
	return st.commit()
