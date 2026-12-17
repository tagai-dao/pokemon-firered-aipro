@tool
extends RefCounted
## One opaque surface per cabinet, shared by bank and marquee type. Local +Z faces the stool.

const INK := Color("#201d36")
const PLUM := Color("#443054")
const RED := Color("#ae354b")
const RUBY := Color("#ea5360")
const GOLD := Color("#eeb158")
const MINT := Color("#55e7da")
const CREAM := Color("#ffefb9")
const GLASS := Color("#1d4660")

static var _shared := {}
var _surface := SurfaceTool.new()
var _cube := BoxMesh.new().get_mesh_arrays()
var _round: Array


static func place(parent: Node3D, size: Vector3) -> void:
	# Colour-code each row and accent its end caps.
	var slot := parent.find_parent("Slot*")
	var bank := 0
	var marquee := false
	if slot != null:
		var name := String(slot.name)
		bank = maxi(0, "ABCDEF".find(name.substr(4, 1))) % 3
		marquee = name.substr(5) in ["4", "8"]
	var key := bank * 2 + int(marquee)
	if not _shared.has(key):
		_shared[key] = new()._build(bank, marquee)
	var cabinet := MeshInstance3D.new()
	cabinet.name = "ArcadeCabinet"
	cabinet.mesh = _shared[key]
	cabinet.scale = size
	parent.add_child(cabinet)


func _part(at: Vector3, size: Vector3, tint: Color, glow := 0.0, turn := Basis.IDENTITY, round_part := false) -> void:
	var shape := _round if round_part else _cube
	var points: PackedVector3Array = shape[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = shape[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = shape[Mesh.ARRAY_INDEX]
	tint.a = glow
	_surface.set_color(tint)
	for i in indices:
		_surface.set_normal(turn * (normals[i] / size).normalized())
		_surface.add_vertex(at + turn * (points[i] * size))


func _build(bank: int, marquee: bool) -> ArrayMesh:
	var enamel: Color = [Color("#326981"), Color("#13756e"), RED][bank]
	var lamp: Color = [MINT, GOLD, RUBY][bank]
	var cylinder := CylinderMesh.new()
	cylinder.radial_segments = 12
	cylinder.rings = 1
	cylinder.height = 1.0
	cylinder.top_radius = 0.5
	cylinder.bottom_radius = 0.5
	_round = cylinder.get_mesh_arrays()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Kick plate, lacquer base, inset payout tray and stepped control shelf.
	_part(Vector3(0, .045, -.025), Vector3(.91, .09, .83), INK)
	_part(Vector3(0, .235, -.025), Vector3(.92, .30, .82), enamel)
	_part(Vector3(0, .095, -.025), Vector3(.94, .023, .84), GOLD)
	_part(Vector3(0, .226, .387), Vector3(.60, .134, .045), INK)
	_part(Vector3(0, .175, .419), Vector3(.64, .030, .095), GOLD)
	_part(Vector3(0, .38, 0), Vector3(.97, .075, .97), INK)
	_part(Vector3(0, .392, .480), Vector3(.93, .017, .025), MINT, .72)
	_part(Vector3(0, .617, -.117), Vector3(.87, .47, .643), PLUM)
	# Tilt the illuminated reels towards the elevated field camera.
	var tilt := Basis(Vector3.RIGHT, -.29)
	var face := Vector3(0, .638, .250)
	_part(face, Vector3(.84, .366, .100), GOLD, .06, tilt)
	_part(face + tilt.z * .049, Vector3(.787, .331, .036), INK, 0, tilt)
	_part(face + tilt.z * .068, Vector3(.734, .264, .020), GLASS, .28, tilt)
	for i in 3:
		var x := (i - 1) * .222
		var jewel: Color = [RUBY, GOLD, MINT][(i + bank) % 3]
		_part(face + Vector3.RIGHT * x + tilt.z * .081, Vector3(.19, .186, .017), CREAM, .52, tilt)
		_part(face + Vector3.RIGHT * x + tilt.z * .093, Vector3(.097, .097, .012), jewel, .19,
			tilt * Basis(Vector3.BACK, PI * .25))
		_part(Vector3(x, .428, .408), Vector3(.105, .032, .105), jewel, .57, Basis.IDENTITY, true)
	# The end panels and lid dominate the view from the central aisle.
	var coin_turn := Basis(Vector3.BACK, PI * .5)
	for sign_x: float in [-1.0, 1.0]:
		_part(Vector3(.444 * sign_x, .627, -.110), Vector3(.046, .437, .668), enamel)
		for z: float in [-.418, .196]:
			_part(Vector3(.468 * sign_x, .625, z), Vector3(.014, .405, .028), GOLD, .24)
		var side := Vector3(.470 * sign_x, .642, -.112)
		_part(side, Vector3(.227, .018, .368), GOLD, .16, coin_turn, true)
		_part(side + Vector3.RIGHT * sign_x * .010, Vector3(.193, .013, .315), INK, 0, coin_turn, true)
		_part(side + Vector3.RIGHT * sign_x * .020, Vector3(.012, .106, .106), MINT, .70,
			Basis(Vector3.RIGHT, PI * .25))
		for i in 3:
			_part(Vector3(.472 * sign_x, .481 + .019 * i, -.112), Vector3(.014, .010, .248), INK)
	_part(Vector3(0, .849, -.074), Vector3(.978, .051, .815), GOLD, .13)
	_part(Vector3(0, .890, -.074), Vector3(.955, .062, .784), enamel)
	_part(Vector3(0, .890, .325), Vector3(.820, .042, .021), INK)
	_part(Vector3(0, .890, .340), Vector3(.650, .020, .014), CREAM, .80)
	# Recessed cooling fins and a sloped illuminated marquee with exposed shoulders.
	_part(Vector3(0, .925, -.285), Vector3(.710, .018, .218), INK)
	for i in 3:
		_part(Vector3(0, .938, -.350 + .065 * i), Vector3(.660, .015, .029), PLUM)
	var slope := Basis(Vector3.RIGHT, .19)
	var canopy := Vector3(0, .932, .067)
	_part(canopy, Vector3(.850, .060, .355), GOLD, .10, slope)
	_part(canopy + slope.y * .032, Vector3(.785, .018, .303), INK, 0, slope)
	if marquee:
		for sign_x: float in [-1.0, 1.0]:
			_part(canopy + slope.y * .046 + slope.x * sign_x * .276,
				Vector3(.134, .018, .046), lamp, .72, slope)
		_part(canopy + slope.y * .053, Vector3(.255, .036, .255), GOLD, .22, slope, true)
		_part(canopy + slope.y * .077, Vector3(.198, .021, .198), enamel, .13, slope, true)
		_part(canopy + slope.y * .091, Vector3(.095, .015, .095), CREAM, .73, slope * Basis(Vector3.UP, PI * .25))
	else:
		for i in 3:
			var jewel_pos := canopy + slope.y * .052 + slope.x * (i - 1) * .215
			_part(jewel_pos, Vector3(.128, .026, .128), lamp if i == 1 else enamel, .58 if i == 1 else .16,
				slope * Basis(Vector3.UP, PI * .25))
	var finish := ShaderMaterial.new()
	finish.shader = preload("res://shaders/arcade_cabinet.gdshader")
	_surface.set_material(finish)
	_surface.index()
	return _surface.commit()
