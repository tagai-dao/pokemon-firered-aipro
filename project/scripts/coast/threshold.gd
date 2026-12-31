extends RefCounted
## Cosmetic cutaway for the existing rooms. All lengths are in metres in
## the room's own basis. The original floor, triggers and collisions own
## traversal. Neither the lights nor the steps create physics bodies.
const SOURCE := "res://assets/coast/halls/gatehouse.glb"
const FINISH := preload("res://shaders/coast_threshold.gdshader")
const COURT := preload("res://shaders/courtyard.gdshader")
const PALETTES := {
	# Lacquer, tiles, lamp, ground cover.
	"PewterGym":["a25937","3e5358","ffcc76","709441"],
	"CeruleanGym":["21799e","328788","beffed","2c977e"],
	"VermilionGym":["aa6930","365470","ffce52","83ad50"],
	"CeladonGym":["25715c","4c7955","ffdb8f","3e9a56"],
	"FuchsiaGym":["913958","494364","ffab92","64814c"],
	"SaffronGym":["69429e","483e60","e8baff","518686"],
	"CinnabarGym":["a63926","493235","ff934a","a45e4a"],
	"ViridianGym":["366260","2e484b","ffe182","328055"],
	"LeagueHall":["433c79","353059","ffe9a0","2f907a"],
	"Tower":["635076","493e55","ffbd7d","597d6f"],
	"Ice":["307b91","365470","9af8ff","5ba3ae"],
	"Stone":["957256","3c4d57","ffcc81","498476"],
	"Office":["296485","435763","ace6ff","398968"],
	"Ship":["294974","345774","ffe595","329283"],
	"House":["9d3829","365562","ffd376","529142"]
}
static var _kit: Dictionary = {}
var _pieces: Dictionary = {}
var _finish: ShaderMaterial
var _set: Node3D

static func install(room: Node3D, shell: Node3D, floor_mat: ShaderMaterial, wall_mat: ShaderMaterial) -> void:
	if room.get_parent().name == &"LeagueArena":
		return
	if _kit.is_empty():
		if not ResourceLoader.exists(SOURCE):
			return
		var source := load(SOURCE) as PackedScene
		if not source:
			return
		var display := source.instantiate()
		for mesh in display.find_children("*", "MeshInstance3D", true, false):
			_kit[str(mesh.name)] = mesh.mesh
		display.free()
	if _kit.size() == 11:
		new()._place(room, shell, floor_mat, wall_mat)

func _add(key: String, at: Vector3, size := Vector3.ONE, yaw := 0.0) -> void:
	if not _pieces.has(key):
		_pieces[key] = []
	_pieces[key].append(Transform3D(Basis(Vector3.UP, yaw).scaled_local(size), at))

func _batch() -> void:
	for key: String in _pieces:
		var transforms: Array = _pieces[key]
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = _kit[key]
		instances.instance_count = transforms.size()
		for i in transforms.size():
			instances.set_instance_transform(i, transforms[i])
		var section := MultiMeshInstance3D.new()
		section.name = key
		section.multimesh = instances
		section.material_override = _finish
		section.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_set.add_child(section)

func _place(room, shell: Node3D, floor_mat: ShaderMaterial, wall_mat: ShaderMaterial) -> void:
	var name := str(room.get_parent().name)
	var texture: String = room.floor_texture.resource_path.get_file() if room.floor_texture else ""
	var cave: bool = room.cave_exit or room.cave_exit_light or texture.begins_with("cave_") or name.contains("Tunnel") or name.contains("Volcano")
	var ice := texture.contains("_ice") or name.begins_with("Seafoam")
	var ship := name.begins_with("SSAnne")
	var works := name.begins_with("Silph") or name.begins_with("RocketHideout") or name == "PowerPlant"
	var tower := name.begins_with("PokemonTower")
	var lava := name.contains("Volcano") or name == "CinnabarGym"
	var style := "House"
	if cave: style = "Ice" if ice else "Stone"
	if works: style = "Office"
	if ship: style = "Ship"
	if tower: style = "Tower"
	if PALETTES.has(name): style = name
	var colors: Array = PALETTES[style]
	var half: Vector2 = room._layout_size() * .5
	var width: float = room.exit_width
	var x: float = room.exit_x
	var height: float = room.wall_height
	var south := half.y
	var north := -half.y
	var gate := Vector2(x, width * .5)
	_set = Node3D.new()
	_set.name = "Threshold"
	shell.add_child(_set)
	_finish = ShaderMaterial.new()
	_finish.shader = FINISH
	_finish.set_shader_parameter("mineral", 3 if cave and lava else (2 if ice else (1 if cave else 0)))
	for i in 4:
		_finish.set_shader_parameter(["lacquer","tile","paper","leaves"][i], Color(colors[i]))
	for surface: ShaderMaterial in [floor_mat, wall_mat]:
		surface.set_shader_parameter("hall", Vector4(room.global_position.x, room.global_position.z, half.x, half.y))
		surface.set_shader_parameter("gate", gate)
		surface.set_shader_parameter("wash", Color(colors[0]))
		surface.set_shader_parameter("glow", Color(colors[2]))
		surface.set_shader_parameter("masonry", 2 if cave else (3 if works or ship else 1))
		surface.set_shader_parameter("is_floor", surface == floor_mat)
	if ice:
		floor_mat.set_shader_parameter("ice_sheet",true)
	var mat := shell.get_node_or_null("DoorRunner") as MeshInstance3D
	if mat:
		# The continuation inside the room has no collision. Keep the whole
		# striped marker for caves, and match the woven part of the steps elsewhere.
		if not cave:
			mat.scale.x = 1.43 / 2.4
			mat.position.z = south - .404
			mat.scale.z = 1.024
		mat.material_override.set_shader_parameter("runner", true)
		mat.material_override.set_shader_parameter("tint", Color(colors[0]))
	# A backdrop entirely outside the floor, never behind pools, wells or pits.
	var court := PlaneMesh.new()
	court.size = Vector2(half.x * 2.0 + 12.0, 10.0)
	var backing := ShaderMaterial.new()
	backing.shader = COURT
	backing.set_shader_parameter("size_m", court.size)
	backing.set_shader_parameter("glow", Color(colors[2]))
	backing.set_shader_parameter("gate", gate)
	backing.set_shader_parameter("terrain", 3 if lava else (2 if cave else (1 if ship or works else 0)))
	var apron := MeshInstance3D.new()
	apron.name = "Forecourt"
	apron.mesh = court
	apron.material_override = backing
	apron.position = Vector3(0, -.63, south + 5.0)
	apron.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if cave or ship:
		court.size = half * 2. + Vector2(40.,40.)
		backing.set_shader_parameter("size_m", court.size)
		backing.set_shader_parameter("terrain",4 if ship else (7 if lava else (6 if ice else 5)))
		apron.position = Vector3(0.,-.363 if ship else -.63,0.)
	if ship:
		preload("res://scripts/coast/shipwright.gd").new().install(room,_set,half)
	_set.add_child(apron)
	if cave:
		if not name.begins_with("RockTunnel"):
			preload("res://scripts/coast/vault.gd").new().install(_set,half,height,1 if ice else (2 if lava else 0))
		# Camera-facing cliffs are deliberately low in front. The full-height
		# stone course follows only unbroken wall spans, including off-centre
		# cave entrances. Limit the number of sections on the large puzzle maps.
		var band := shell.get_node_or_null("FloorBand") as MeshInstance3D
		if band and band.material_override is StandardMaterial3D:
			band.material_override.albedo_color.a = .64
		var step := shell.get_node_or_null("CaveBridge") as MeshInstance3D
		if step:
			step.hide() # The sibling StaticBody3D is left in place.
			_add("Underpass", Vector3(x, .004, south), Vector3(width/2.4, 1., 1.))
		var unit := clampf((half.x+half.y)*.066, 2.31, 4.52)
		for interval in room._back_spans(half.x*2.):
			_strata(interval[0],interval[1],north,height,0.,unit)
		for sign_x: float in [-1., 1.]:
			_strata(north,south,half.x*sign_x,height,-sign_x*PI*.5,unit)
	var spans := [Vector2(-half.x, half.x)]
	if width > .01:
		spans = [Vector2(-half.x, x - gate.y), Vector2(x + gate.y, half.x)]
	for span: Vector2 in spans:
		var length := span.y - span.x
		if length < .06:
			continue
		var count := maxi(1, roundi(length / 2.4))
		var step := length / count
		for i in count:
			var center := span.x + step * (i + .5)
			var scale_x := step / 2.4
			if cave:
				var rock_width := scale_x * (-1. if i % 3 == 1 else 1.)
				_add("QuartzShelf", Vector3(center, .043*sin(i), south+.39+.11*cos(i*2.056)),
					Vector3(rock_width, .95+.17*cos(i*5.), 1.+.139*sin(i*2.483)))
				if fmod(i*17.37+width+half.x*.43,4.0) < (2.134 if ice else 1.52):
					var s := .894+.32*sin(i*5.192+south)
					_add("Vein", Vector3(center+.327*cos(i+south), .31, south+.877), Vector3(s,s,s), .734*i)
			elif not (works or ship):
				_add("CloudEaves", Vector3(center, 0.0, south), Vector3(scale_x, 1., 1.))
				if not (lava or tower):
					_add("CourtyardGreen", Vector3(center, 0.0, south+1.613),
						Vector3(scale_x, 1., .92+.042*sin(i*2.35)))
			elif i % 2 == 0 and absf(center-x) > gate.y+1.2:
				_add("CopperStanchion", Vector3(center, .0, south+.355))
	if width > .01:
		if not (cave or bool(room.cave_exit)):
			_add("Landing", Vector3(x, 0, south), Vector3(width/2.4, 1., 1.))
		for sign_x: float in [-1., 1.]:
			var side := x + sign_x * gate.y
			if sign_x * side > half.x - .421:
				continue
			if cave or works or ship or lava:
				_add("CopperStanchion", Vector3(side+sign_x*.26, .17 if cave else .0, south+.487))
			else:
				_add("PineRail", Vector3(side+sign_x*.102, 0, south))
				_add("GlazedLamp", Vector3(side+sign_x*.59, .0, south+.58))
	# Existing picture windows, doorways, puzzles and props take priority.
	var panelled := name.ends_with("Gym") or name.contains("Dojo") or name == "LeagueHall"
	if panelled and not (works or cave or lava) and room.window_side == 0:
		var scale_y := clampf(height / 3.04, .725, 1.27)
		var available: float = half.x - maxf(absf(room.exit_north_x) + room.exit_north_width*.5, 1.81) - .4
		if available >= 1.917:
			var count := mini(6, maxi(1, roundi(available/2.44)))
			var step := minf(available/count, 2.5)
			for i in count:
				for sign_x: float in [-1., 1.]:
					var center := (half.x-available-.28+step*(i+.5))*sign_x
					_add("ApricotScreen", Vector3(center, 0, north+.07), Vector3(step/2.4, scale_y, 1.))
	_batch()

func _strata(lo: float, hi: float, edge: float, height: float, yaw: float, unit: float) -> void:
	var length := hi-lo
	if length<.15:
		return
	var count := maxi(1, ceili(length/unit))
	var step := length/count
	for i in count:
		var axis := lo+step*(i+.5)
		var at := Vector3(axis,0.,edge) if yaw==0. else Vector3(edge,0.,axis)
		var width := step/2.4*(-1. if i%3==0 else 1.)
		_add("Strata", at, Vector3(width, height/2.83, .735+.192*sin(i*3.35+edge)), yaw)
