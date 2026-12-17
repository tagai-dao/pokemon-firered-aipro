extends Node3D


func _ready() -> void:
	var field := $Props/SandField.get_node_or_null("_gen_mesh") as MeshInstance3D
	if field != null:
		var finish := ShaderMaterial.new()
		finish.shader = preload("res://shaders/league_floor.gdshader")
		finish.set_shader_parameter("field", $Props/SandField.texture)
		field.material_override = finish
	# The tall coliseum is one backdrop. Keep the actors' shadows on the sand.
	for mesh in $Props/Arena.find_children("*", "GeometryInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mesh is MeshInstance3D and mesh.mesh:
			for surface in mesh.mesh.get_surface_count():
				var mat := mesh.get_active_material(surface) as ShaderMaterial
				if mat == null or mat.shader != preload("res://shaders/prop_stylize.gdshader"):
					continue
				# This arena already has painted stone. Retain the masonry detail
				# instead of adding full-strength procedural noise in close shots.
				var stone := mat.duplicate() as ShaderMaterial
				stone.set_shader_parameter("noise_amount", 0.018)
				stone.set_shader_parameter("levels", 64.0)
				stone.set_shader_parameter("band_soft", 0.28)
				var base: Color = mat.get_shader_parameter("albedo")
				stone.set_shader_parameter("albedo", base * Color(0.84, 0.87, 0.96))
				mesh.set_surface_override_material(surface, stone)

	# The neighbouring hall streams alongside the arena. Its directional fill
	# reaches both rooms. RoomEnv changes the environment before updating Sun.
	var sun := get_node_or_null("../Sun")
	if sun != null and sun.has_signal("sun_changed"):
		sun.connect("sun_changed", _sync_fill.unbind(2))
	_sync_fill()


func _sync_fill() -> void:
	var env := get_node_or_null("../WorldEnvironment") as WorldEnvironment
	var hall_fill := get_node_or_null("../LeagueHall/AiproCharacterFill") as Light3D
	var in_arena: bool = env != null and env.environment != null and env.environment.resource_path == get_meta("env")
	$AiproCharacterFill.visible = not (in_arena and hall_fill != null and hall_fill.is_visible_in_tree())
