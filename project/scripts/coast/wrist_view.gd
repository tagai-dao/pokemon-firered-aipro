extends SubViewportContainer
## Original sleeve and brass watch share metric coordinates with the field equipment.
const Gear := preload("res://scripts/coast/field_kit.gd")
var stage: SubViewport
var forearm: Node3D

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(1024,242)
	stretch = true
	stage = SubViewport.new()
	stage.own_world_3d = true
	stage.transparent_bg = true
	stage.msaa_3d = Viewport.MSAA_4X
	stage.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(stage)
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.size = .722
	camera.near = .01
	camera.far = 2.
	camera.position = Vector3(-.045,.54,.199)
	camera.look_at(Vector3(-.045,0,0))
	var studio := Environment.new()
	studio.background_mode = Environment.BG_COLOR
	studio.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	studio.ambient_light_color = Color("fff6ef")
	studio.ambient_light_energy = .33
	camera.environment = studio
	_light(Vector3(-50,34,-23),.66,Color("ffefda"))
	_light(Vector3(-20,-115,10),.47,Color("aae5ff"))
	forearm = Node3D.new()
	stage.add_child(forearm)
	var style:=preload("res://scripts/coast/travel_style.gd")
	var skin:String=style.KEYS[style.current()]
	var path := Gear.ROOT + "sleeve_" + skin + ".glb"
	if ResourceLoader.exists(path):
		forearm.add_child((load(path) as PackedScene).instantiate())
	var watch := Gear.accessory("tidewatch")
	if watch:
		forearm.add_child(watch)
	_jacket(skin)
	forearm.rotation.y = -.052


func _light(rot: Vector3, energy: float, color: Color) -> void:
	var light := DirectionalLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.rotation_degrees = rot
	stage.add_child(light)


func _jacket(skin:String)->void:
	# A rolled hem follows the arm. One indexed draw includes edge piping,
	# the cuff folds and the broken line of stitches along the upper seam.
	const PALETTES:={
		"red":["ca3c33","ffe8c7","1c3440"],
		"green":["202333","7896ad","12182b"],
		"chase":["296699","fff3db","d74935"],
		"elaine":["152938","f0e6d6","2ec6ac"]
	}
	var dye:Array=PALETTES[skin]
	var colors:=[Color(dye[0]),Color(dye[1]),Color(dye[2]),Color("edbc6c")]
	const ROWS:=[
		[-.4,.08,0],[-.259,.074,0],[-.225,.073,0],[-.211,.071,0],
		[-.197,.068,0],[-.191,.07,0],[-.181,.071,0],[-.165,.069,0],
		[-.159,.066,0],[-.158,.066,3],[-.1565,.066,0],[-.153,.065,0],
		[-.15,.064,0],[-.146,.064,0],[-.144,.062,0],[-.14,.064,1],
		[-.136,.065,1],[-.131,.065,2],[-.128,.065,1],[-.124,.065,1],
		[-.121,.064,0],[-.112,.061,0],[-.103,.06,0],[-.1,.059,2],
		[-.0985,.059,0],[-.093,.057,0],[-.091,.056,2],[-.09,.054,2],
		[-.089,.051,2],[-.089,.041,2]
	]
	const SIDES:=120
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in ROWS.size()-1:
		for end in [r,r+1]:
			var x:float=ROWS[end][0]
			var rad:float=ROWS[end][1]
			var u:=smoothstep(-.19,-.099,x)
			for n in SIDES:
				var a:=TAU*n/SIDES
				var detail:=sin(a*7.+x*26.)*.0024+cos(a*12.-11.*x)*.0017
				var seam:=pow(maxf(.0,cos(a+.08)),126.)
				var radius:=rad+detail*(1.-.89*u)+seam*.00094
				var color:Color=colors[ROWS[r][2]]
				if r==9 and n%4==0:color=colors[0]
				if r==26 and n%3>0:color=colors[3]
				st.set_color(color.srgb_to_linear())
				st.add_vertex(Vector3(x+.004*detail*250.*(1.-.76*u),cos(a)*radius,sin(a)*radius))
		var o:=r*SIDES*2
		for n in SIDES:
			var m:=(n+1)%SIDES
			for i:int in [n,n+SIDES,m,m,n+SIDES,m+SIDES]:
				st.add_index(o+i)
	st.generate_normals()
	st.index()
	var textile:=StandardMaterial3D.new()
	textile.vertex_color_use_as_albedo=true
	textile.roughness=.84
	var jacket:=MeshInstance3D.new()
	jacket.mesh=st.commit()
	jacket.material_override=textile
	forearm.add_child(jacket)
