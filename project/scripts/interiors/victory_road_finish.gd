extends Node3D

# The walls already use a room-local world projection. Share it with the long
# horizontal rock caps, whose source UVs otherwise stretch over up to 16 tiles.
func _ready() -> void:
	var props := get_node("Props")
	var stone: StandardMaterial3D = props.get_meta("cave_stone", {}).get(&"wall")
	if stone == null:
		return
	for cap in props.find_children("RockTop*", "Node3D", false, false):
		for mesh: MeshInstance3D in cap.find_children("*", "MeshInstance3D", true, false):
			mesh.material_override = stone
	var band := get_node_or_null("Room/_Generated/FloorBand") as MeshInstance3D
	if band:
		(band.material_override as StandardMaterial3D).albedo_color.a = 0.43
	var room = get_node("Room")
	_light_passage(room)
	var surface: ShaderMaterial
	for tile in room.find_children("*", "MeshInstance3D", true, false):
		var mat = tile.material_override
		if room.floor_texture and mat is ShaderMaterial and mat.get_shader_parameter("albedo_tex") == room.floor_texture:
			mat.shader = preload("res://shaders/vr_slate.gdshader")
			mat.set_shader_parameter("slate", room.floor_texture)
			mat.set_shader_parameter("grain", stone.albedo_texture)
			surface = mat
	if surface:
		var raised := surface.duplicate() as ShaderMaterial
		raised.set_shader_parameter("raised", true)
		for slab in props.find_children("Plat*", "Node3D", false, false):
			for mi in slab.find_children("*", "MeshInstance3D", true, false):
				if mi.material_override is StandardMaterial3D and mi.material_override.albedo_texture == room.floor_texture:
					mi.material_override = raised
	if room.exit_width > 0.0:
		_frame_exit(room.exit_x, room.size.y * 0.5, room.exit_width, 1.0, stone)
	if room.exit_north_width > 0.0:
		_frame_exit(room.exit_north_x, -room.size.y * 0.5, room.exit_north_width, -1.0, stone)


# Rest the daylit path between low, uneven stone flanks instead of a black void.
# Stay entirely outside the walkable opening and do not change door collisions.
func _frame_exit(x: float, z: float, width: float, direction: float, stone: StandardMaterial3D) -> void:
	for side in [-1.0, 1.0]:
		var edge: float = x + side * width * 0.5
		var apron := MeshInstance3D.new()
		var base := BoxMesh.new()
		base.size = Vector3(7.0, 0.4, 3.2)
		apron.mesh = base
		apron.material_override = stone
		apron.position = Vector3(edge + side * 3.5, -0.22, z + direction * 1.6)
		apron.name = "ExitShelfWest" if side < 0 else "ExitShelfEast"
		add_child(apron)
		for i in 5:
			var rock := MeshInstance3D.new()
			var lump := SphereMesh.new()
			lump.radial_segments = 7
			lump.rings = 3
			rock.mesh = lump
			rock.material_override = stone
			rock.scale = Vector3(1.5, 0.45 + 0.21 * ((i + int(side) + 3) % 3), 1.65)
			rock.position = Vector3(side * (i * 1.19 - 2.65), 0.18, direction * (0.29 + 0.15 * (i % 2) - 1.6))
			rock.rotation.y = i * 0.51
			apron.add_child(rock)
			if i == 0:
				var pillar := MeshInstance3D.new()
				var block := CylinderMesh.new()
				block.radial_segments = 8
				block.top_radius = 0.29
				block.bottom_radius = 0.43
				block.height = 1.46
				pillar.mesh = block
				pillar.material_override = stone
				pillar.position = Vector3(edge + side * 0.63, 0.71, z - direction * 1.35)
				add_child(pillar)
				_beacon(pillar.position + Vector3.UP * 0.73)


func _light_passage(room: Node3D) -> void:
	# The original additive quad placed its brightest row at the inner edge.
	# Taper both ends to avoid a hard rectangular cutoff at either approach.
	for pool in room.find_children("TonguePool*", "MeshInstance3D", true, false):
		var image := Image.create(64, 128, false, Image.FORMAT_RGBA8)
		for y in 128:
			var t := float(y) / 127.0
			var falloff := pow(smoothstep(0.0, 0.83, t), 1.065) * (1.0 - smoothstep(0.83, 1.0, t))
			for x in 64:
				var edge := absf(float(x) / 31.5 - 1.0)
				var alpha := 0.14 * falloff * (1.0 - smoothstep(0.32, 1.0, edge))
				image.set_pixel(x, y, Color(1, 1, 1, alpha))
		pool.material_override.albedo_texture = ImageTexture.create_from_image(image)
		pool.material_override.albedo_color = Color("ffebcd")


func _beacon(at: Vector3) -> void:
	var fixture := preload("res://scripts/world/viridian_facades.gd").new()
	var iron := Color("313e46")
	var brass := Color("a9733c")
	fixture._piece(iron, at + Vector3.UP*0.08, Vector3(0.36,0.16,0.36))
	fixture._piece(brass, at + Vector3.UP*0.18, Vector3(0.29,0.05,0.29))
	fixture._piece(Color("ffcc73"), at + Vector3.UP*0.36, Vector3(0.23,0.32,0.23))
	for x in [-0.12,0.12]:
		for z in [-0.12,0.12]:
			fixture._piece(iron, at+Vector3(x,0.36,z), Vector3(0.03,0.34,0.03))
	fixture._piece(iron, at + Vector3.UP*0.55, Vector3(0.34,0.08,0.34))
	fixture._piece(brass, at + Vector3.UP*0.62, Vector3(0.16,0.06,0.16))
	fixture._finish(self, [], "PassageLamp")
	var light := OmniLight3D.new()
	light.position = at + Vector3.UP * 0.4
	light.light_color = Color("ffbe76")
	light.light_energy = 2.55
	light.omni_range = 5.4
	light.shadow_enabled = false
	add_child(light)
