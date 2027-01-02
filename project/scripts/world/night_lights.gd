extends Node3D




















const WINDOW_ENERGY: = 1.0


const WINDOW_DARK: = Color(0.16, 0.08, 0.02)

var light: OmniLight3D
var window_mats: Array = []
var lamp_mats: Array[ShaderMaterial] = []
var _halo_mat: StandardMaterial3D
static var _halo_tex: ImageTexture
static var _halo_mesh: QuadMesh

var _light_base: = 0.0
var _lamps: = 0.0
var _windows: = 0.0
var _budget: = true


func _ready() -> void :
	add_to_group("night_lights")
	if light:
		_light_base = light.light_energy
		_attach_lamp_halo()
	var tod: = get_tree().get_first_node_in_group("time_of_day")
	if tod and tod.has_method("night_mult"):
		var m: Dictionary = tod.night_mult()
		_lamps = float(m["lamps"])
		_windows = float(m["windows"])
	_apply()



func set_period_mult(lamps: float, windows: float) -> void :
	_lamps = lamps
	_windows = windows
	_apply()



func set_budget(on: bool) -> void :
	if _budget == on:
		return
	_budget = on
	_apply()


func _apply() -> void :
	var lit: = _lamps > 0.001 and _budget
	if light:
		light.light_energy = _light_base * _lamps * (1.0 if _budget else 0.0)
		light.visible = lit
	if _halo_mat:
		var halo_a := clampf(_lamps * 0.42, 0.0, 0.48)
		_halo_mat.albedo_color = Color(1.0, 0.84, 0.52, halo_a)

	for m in lamp_mats:
		m.set_shader_parameter("lamp_energy", _lamps)
	for m in window_mats:
		m.emission_energy_multiplier = WINDOW_ENERGY * _windows
		var base: Color = m.get_meta("window_base", Color.WHITE)
		m.albedo_color = base.lerp(WINDOW_DARK, _windows)


func _attach_lamp_halo() -> void:
	if light == null:
		return
	if _halo_tex == null:
		var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var dx := (float(x) + 0.5) / 32.0 - 1.0
				var dy := (float(y) + 0.5) / 32.0 - 1.0
				var r := clampf(sqrt(dx * dx + dy * dy), 0.0, 1.0)
				var glow := pow(1.0 - r, 2.4)
				img.set_pixel(x, y, Color(1.0, 0.92, 0.72, glow))
		_halo_tex = ImageTexture.create_from_image(img)
		_halo_mesh = QuadMesh.new()
		_halo_mesh.size = Vector2(2.3, 2.3)
	_halo_mat = StandardMaterial3D.new()
	_halo_mat.albedo_texture = _halo_tex
	_halo_mat.albedo_color = Color(1.0, 0.84, 0.52, 0.0)
	_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_halo_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_halo_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_halo_mat.no_depth_test = false
	var halo := MeshInstance3D.new()
	halo.name = "LampHalo"
	halo.mesh = _halo_mesh
	halo.material_override = _halo_mat
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.position = light.position
	if light.get_parent():
		light.get_parent().add_child.call_deferred(halo)
