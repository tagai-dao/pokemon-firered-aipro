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

func build(edition: String, token: String) -> void:
	var gold := metal(Color("#efbd61"))
	var dark := metal(Color("#20384c"),false)
	match edition:
		"tea":
			# Lacquered tea hat with a fluted gold rim and a cluster of enamel leaves.
			disc(0.205,0.196,0.018,Vector3.ZERO,gold)
			disc(0.145,0.167,0.12,Vector3.UP*0.067,metal(Color("#18574e")))
			disc(0.161,0.167,0.027,Vector3.UP*0.025,gold)
			for i in 3:
				gem(Vector3(0.12+i*0.019,0.09+i*0.021,0.056),Vector3(0.045,0.068,0.033),metal(Color("#e98298")))
		"burning_shadows":
			disc(0.17,0.18,0.048,Vector3.UP*0.025,metal(Color("#47304b")))
			disc(0.177,0.18,0.012,Vector3.UP*0.008,gold)
			var ember := metal(Color("#e85b29"))
			for i in 3:
				gem(Vector3((i-1)*0.045,0.065,0.14),Vector3(0.043,0.09 if i==1 else 0.06,0.031),ember)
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
			var ice := metal(Color("#a8eeff"))
			for i in 5:
				var a := (i-2)*0.46
				var crystal := Vector3(sin(a)*0.12,0.055,cos(a)*0.10)
				gem(crystal,Vector3(0.065,0.14-absf(a)*0.04,0.055),ice)
	# Each stone uses a different byte of the token fingerprint, so cards of
	# the same edition retain an individual, stable enamel pattern.
	var fingerprint := token.sha256_buffer()
	for i in 5:
		var angle := (i - 2) * 0.42
		var tone := Color.from_hsv(float(fingerprint[i]) / 255.0, 0.54, 0.90)
		var radius := 0.15 if edition == "fossil" else 0.18
		gem(Vector3(sin(angle)*radius,0.023,cos(angle)*radius), Vector3(0.023,0.024,0.018), metal(tone))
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
