extends Node3D
## Wearable art in normalized model units. Follow the head bone in its own rest frame.
const ICON := preload("res://assets/collection/renaiss.png")

static func metal(tint: Color, polished := true) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.metallic = 0.65 if polished else 0.08
	material.roughness = 0.28 if polished else 0.67
	return material

func piece(mesh: PrimitiveMesh, mat: Material, at: Vector3) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.material_override = mat
	item.position = at
	add_child(item)
	return item

func disc(top: float, bottom: float, height: float, at: Vector3, mat: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 40
	piece(mesh,mat,at)

func gem(at: Vector3, size: Vector3, mat: Material) -> void:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 8
	mesh.rings = 4
	piece(mesh,mat,at).scale = size

const STYLES := {
	"91977082697214151695227027457125609240521496723113337334297039407383285376955": 0,
	"14239081528883152824262457925510087965963093475827028687277777197728686373896": 1,
	"108507224036259245448217727416972877699649020736524975988706004932213840985489": 2,
	"51736796226918634475306309030170638317593731902968947955129977056980154704835": 3,
	"86646969267870499441219729993247338930568504973442202955453485138006011242510": 4,
	"99357016486845636346084285396865530931330391991559146790449319148208376032611": 5,
	"22780391239648640992291856012027610362765137746516325124666630263643252755363": 6,
 }
const ACCENTS := ["#22dce6","#ae8aff","#ff799b","#fbb741","#66eca5","#75dfff","#ff87b4"]

func build(edition: String, token: String) -> void:
	var style := int(STYLES.get(token,-1))
	var gold := metal(Color("#efbd61"))
	gold.metallic = 0.32
	gold.roughness = 0.42
	var dark := metal(Color("#20384c"),false)
	if edition == "mew_v":
		var key := token.sha256_buffer()
		var halo := TorusMesh.new()
		halo.inner_radius = 0.486
		halo.outer_radius = 0.499
		halo.rings = 72
		halo.ring_segments = 8
		var orbit := piece(halo,gold,Vector3.ZERO)
		orbit.rotation_degrees = Vector3(14,0,18)
		for i in 7:
			var a := i * TAU / 7.0 - 0.15
			var pos := orbit.basis * Vector3(cos(a),0,sin(a))*0.493
			var glow := metal(Color.from_hsv(0.49+key[i]*0.0015,0.51,1.0),false)
			glow.emission_enabled = true
			glow.emission = glow.albedo_color*0.55
			var size := 0.035+key[i+7]*0.00015
			gem(pos,Vector3.ONE*size,glow)
			if i%3 == 0:
				gem(pos,Vector3(0.022,0.16,0.022),gold)
				gem(pos,Vector3(0.115,0.022,0.022),gold)
		return
	if edition == "prism":
		var key := token.sha256_buffer()
		var cut := key[30]%8
		var color := Color(preload("res://scripts/collection/prism.gd").COLORS[key[31]%8])
		if cut == 3: color = Color("#e54618")
		var lacquer := metal(color.darkened(0.18),false)
		var light := metal(color.lightened(0.42),false)
		var h := 0.069+0.015*(cut%4)+key[15]/14000.0
		var brim := 0.18+key[17]/7000.0
		disc(brim,brim,0.016,Vector3.ZERO,gold)
		disc(0.155 if cut%2 else 0.115,0.161,h,Vector3.UP*h*0.5,lacquer)
		disc(0.162,0.163,0.025,Vector3.UP*0.025,dark)
		disc(0.156 if cut%2 else 0.117,0.157 if cut%2 else 0.12,0.012,Vector3.UP*h,gold)
		if cut == 0:
			disc(0.108,0.108,0.014,Vector3.UP*(h+0.009),lacquer)
		if cut == 2 or cut == 3:
			disc(0.154,0.154,0.014,Vector3.UP*0.057,light)
		var crest_at := Vector3(-0.023,0.06,0.161)
		for i in 4+cut:
			var a := TAU*i/(4+cut)
			var ray := Vector3(sin(a),cos(a),0)
			gem(crest_at+ray*0.039,Vector3(0.041 if cut==0 else 0.028,0.071,0.029),light)
			get_child(-1).rotation.z = -a
		gem(crest_at+Vector3.BACK*0.02,Vector3.ONE*0.054,gold)
		if cut>=4:
			for i in 5:
				var a := i*TAU/5
				var peak := CylinderMesh.new()
				peak.top_radius = 0
				peak.bottom_radius = 0.044
				peak.height = 0.075 if cut>=6 else 0.095
				peak.radial_segments = 5
				piece(peak,light,Vector3(0.087*sin(a),h+0.041,0.087*cos(a)))
		return
	match edition:
		"tea":
			# Lacquered tea hat with a fluted gold rim and a cluster of enamel leaves.
			disc(0.205,0.196,0.018,Vector3.ZERO,gold)
			disc(0.145,0.167,0.12,Vector3.UP*0.067,metal(Color("#243e8f" if style==5 else "#7b2448" if style==6 else "#006447"),false))
			disc(0.161,0.167,0.027,Vector3.UP*0.025,gold)
			var bloom := Vector3(-0.089,0.089,0.136)
			var pink := metal(Color("#fff3af" if style==5 else "#ff93af" if style==6 else "#ff829d"),false)
			if style==5:
				disc(0.162,0.166,0.014,Vector3.UP*0.055,metal(Color("#6ae9ef"),false))
			if style==6:
				for j in 5:
					var a := TAU*j/5
					gem(Vector3(0.067+0.022*sin(a),0.128+0.021*cos(a),0.127),Vector3.ONE*0.033,pink)
			for i in 5:
				var angle := TAU*i/5
				gem(bloom+Vector3(sin(angle),cos(angle),0)*0.028,Vector3(0.045,0.045,0.026),pink)
			gem(bloom+Vector3.BACK*0.017,Vector3.ONE*0.032,gold)
		"burning_shadows":
			disc(0.17,0.18,0.048,Vector3.UP*0.025,metal(Color("#47304b")))
			disc(0.177,0.18,0.012,Vector3.UP*0.008,gold)
			var ember := metal(Color("#ff862b"),false)
			ember.emission_enabled = true
			ember.emission = Color("#e85316")
			for i in 3:
				gem(Vector3((i-1)*0.052-0.036,0.084,0.135),Vector3(0.056,0.145 if i==1 else 0.085,0.031),ember)
		"ash":
			var felt := metal(Color("#a93030"),false)
			var crown := SphereMesh.new()
			crown.is_hemisphere = true
			crown.height = 0.5
			piece(crown,felt,Vector3.UP*0.015).scale = Vector3(0.37,0.27,0.37)
			gem(Vector3.UP*0.152,Vector3(0.036,0.022,0.036),gold)
			var visor := SphereMesh.new()
			piece(visor,dark,Vector3(0,0.015,0.113)).scale = Vector3(0.39,0.035,0.29)
			disc(0.169,0.18,0.018,Vector3.UP*0.016,gold)
		"fossil":
			disc(0.14,0.15,0.025,Vector3.ZERO,gold)
			disc(0.139,0.091,0.034,Vector3.DOWN*0.021,metal(Color("#306598"),false))
			var ice := metal(Color("#a8eeff"))
			for i in 5:
				var a := (i-2)*0.46
				var crystal := Vector3(sin(a)*0.12,0.055,cos(a)*0.10)
				if style in [0,1,2,3,4]:
					var heights: Array = [[0.11,0.19,0.33,0.19,0.11],[0.32,0.18,0.12,0.18,0.32],[0.12,0.28,0.2,0.28,0.12],[0.21,0.14,0.28,0.14,0.21],[0.16,0.22,0.26,0.22,0.16]]
					var h: float = heights[style][i]
					var tint := metal(Color(ACCENTS[style]),false)
					tint.emission_enabled=true
					tint.emission=tint.albedo_color*0.7
					var shard := CylinderMesh.new()
					shard.radial_segments=5
					shard.height=h
					shard.top_radius=0.004
					shard.bottom_radius=0.055
					var node := piece(shard,tint,Vector3(sin(a)*0.17,h*0.47,cos(a)*0.098))
					node.rotation.z=-a*(0.22+0.1*style)
				else:
					gem(crystal,Vector3(0.065,0.14-absf(a)*0.04,0.055),ice)
	# Each stone uses a different byte of the token fingerprint, so cards of
	# the same edition retain an individual, stable enamel pattern.
	var fingerprint := token.sha256_buffer()
	crest(edition, fingerprint)
	for i in 5:
		var angle := (i - 2) * 0.42
		var tone := Color.from_hsv(float(fingerprint[i]) / 255.0, 0.54, 0.90)
		var radius := 0.15 if edition == "fossil" else 0.18
		gem(Vector3(sin(angle)*radius,0.035 if edition=="ash" else 0.023,cos(angle)*radius), Vector3(0.023,0.024,0.018), metal(tone))
	var enamel := StandardMaterial3D.new()
	enamel.albedo_texture = ICON
	enamel.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	enamel.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	enamel.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mark := QuadMesh.new()
	mark.size = Vector2(0.085,0.085)
	piece(mark,enamel,Vector3(0,0.063,0.173))
	var plate := Label3D.new()
	plate.text = token.right(6)
	plate.font_size = 24
	plate.pixel_size = 0.00095
	plate.outline_size = 3
	plate.position = Vector3(0,0.013,0.184)
	add_child(plate)

# Faceted reliefs share one draw call. Each silhouette is described from
# the left base, around the tip to the right base in the local XY plane.
func crest(edition: String, seed_bytes: PackedByteArray) -> void:
	var outline: PackedVector2Array
	var tint: Color
	var center: Vector3
	match edition:
		"ash":
			outline = PackedVector2Array([Vector2(-1,0),Vector2(-1.4,0.65),Vector2(1,1),Vector2(0.55,0.53),Vector2(0.8,0.5),Vector2(0,0)])
			tint = Color("#fff3cf")
			center = Vector3(0,0.065,0.158)
		"tea":
			outline = PackedVector2Array([Vector2(-0.6,0),Vector2(-1,0.45),Vector2(-0.6,0.78),Vector2(0,1),Vector2(0.85,0.67),Vector2(1,0.3),Vector2(0.5,0)])
			tint = Color("#75d894")
			center = Vector3(0,0.119,0.075)
		"burning_shadows":
			outline = PackedVector2Array([Vector2(-0.75,0),Vector2(-1,0.42),Vector2(-0.65,0.75),Vector2(-0.3,0.55),Vector2(0.42,1),Vector2(0.32,0.64),Vector2(1,0.29),Vector2(0.7,0)])
			tint = Color("#ff902b")
			center = Vector3(-0.036,0.054,0.153)
		"fossil":
			outline = PackedVector2Array([Vector2(-0.65,0),Vector2(-1,0.68),Vector2(0,1),Vector2(1,0.68),Vector2(0.65,0)])
			tint = Color("#61cfff")
			center = Vector3(0,0.025,0.055)
		_:
			return
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	for side in [-1,1]:
		for i in 3:
			var height := (0.108 - i*0.017) * (0.84 + seed_bytes[5+i]/700.0)
			if edition == "ash": height *= 0.75
			var width := 0.019 + seed_bytes[8+i]/28000.0
			var angle := 0.32 + i*0.46 + seed_bytes[11+i]/1500.0
			var base := center + Vector3(side*((0.023 if edition=="ash" else 0.066)+i*0.014),0,-i*0.024)
			var axis := Vector3(side*sin(angle),cos(angle),0)
			var across := Vector3(side*cos(angle),-sin(angle),0)
			for j in outline.size():
				var a := outline[j]
				var b := outline[(j+1)%outline.size()]
				for face in [-1,1]:
					surface.add_vertex(base + axis*height*0.39 + Vector3.BACK*face*0.016)
					for point in ([a,b] if face*side>0 else [b,a]):
						surface.add_vertex(base + axis*height*point.y + across*width*point.x)
	surface.generate_normals()
	var relief := MeshInstance3D.new()
	relief.name = "Crest"
	relief.mesh = surface.commit()
	relief.material_override = metal(tint,false)
	add_child(relief)
