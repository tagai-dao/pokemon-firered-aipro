extends Node3D
## Render-only replacement for a Sprite3D. The original node still receives poses and effects.

const MODELS := {
	"field_kid": ["field_kid", 1.74],
	"field_camper": ["field_camper", 1.74],
	"field_clerk": ["field_clerk", 1.74],
	"field_aide": ["field_aide", 1.72],
	"field_oak": ["field_oak", 1.72],
	"field_elder": ["field_elder", 1.72],
	"field_blue": ["field_blue", 1.72],
	"field_resident": ["field_resident", 1.72],
	"red": ["lets_go_red", 1.73],
	"green": ["lets_go_elaine", 1.73],
	"chase": ["lets_go_chase", 1.73],
	"Bulbasaur": ["bulbasaur", 1.15],
	"Pidgey": ["pidgey", 1.04],
}
const LETS_GO_CAST := {
	"field_aide": "scientist",
	"field_biker": "roughneck",
	"field_bill": "bill",
	"field_blaine": "blaine",
	"field_blue": "blue",
	"field_brock": "brock",
	"field_bug_catcher": "bug_catcher",
	"field_camper": "camper",
	"field_channeler": "channeler",
	"field_clerk": "clerk_male",
	"field_elder": "gentleman",
	"field_erika": "erika",
	"field_giovanni_gym": "giovanni",
	"field_kid": "youngster",
	"field_koga": "koga",
	"field_misty": "misty",
	"field_nurse": "nurse_joy",
	"field_oak": "oak",
	"field_resident": "lass",
	"field_rocket": "team_rocket_grunt_male",
	"field_rocket_f": "team_rocket_grunt_female",
	"field_sabrina": "sabrina",
	"field_surge": "lt_surge",
	"field_swimmer_f": "swimmer_female",
	"field_swimmer_m": "swimmer_male",
	"field_worker": "engineer",
	"field_mother": "mother",
	"field_captain": "captain",
	"field_warden": "warden",
	"field_fuji": "mr_fuji",
	"field_gym_guide": "gym_guide",
	"field_archer": "archer",
	"field_cook": "cook",
	"field_guard": "guard",
	"field_fat": "fat",
	"field_muscle": "muscle",
	"field_jenny": "officer_jenny",
	"field_clerk_female": "clerk_female",
}
const DexData := preload("res://scripts/dex.gd")
const RigMotion := preload("res://scripts/aipro_model_motion.gd")
const Props := preload("res://scripts/world/props.gd")
const CEL_SHADER := preload("res://shaders/aipro_character_cel.gdshader")
static var _contact_shadow_mat: StandardMaterial3D
static var _contact_shadow_mesh: PlaneMesh
const SMALL_STANCE_HEIGHT := {
	"Pidgey": 0.86, "Spearow": 0.87, "Rattata": 0.83,
	"Caterpie": 0.69, "Weedle": 0.72,
}
const FLOATING := ["Gastly", "Haunter", "Koffing", "Weezing", "Magnemite", "Magneton"]
const SWIMMERS := ["Goldeen", "Seaking", "Horsea", "Seadra", "Magikarp", "Lapras",
	"Poliwag", "Seel", "Dewgong", "Tentacool", "Tentacruel", "Shellder", "Cloyster"]
const SERPENTINE := ["Ekans", "Arbok", "Onix", "Dratini", "Dragonair", "Gyarados"]
const WINGED := [
	"Pidgey", "Pidgeotto", "Pidgeot", "Spearow", "Fearow", "Zubat", "Golbat",
	"Doduo", "Dodrio", "Aerodactyl", "Articuno", "Zapdos", "Moltres",
]
const FIRE_GLOW := ["Charmander", "Charmeleon", "Charizard", "Ponyta", "Rapidash", "Magmar", "Moltres"]

signal model_loaded

var _sprite: Sprite3D
var _layers: int
var _shadow: GeometryInstance3D.ShadowCastingSetting
var _animation: AnimationPlayer
var _motion_profile: StringName
var _motion: Node3D
var _clip: StringName
var _enabled := false
var _heading := 0.0
var _bank_roll := 0.0
var _prev_world_pos := Vector3.ZERO
var _has_prev_world_pos := false
var _move_speed := 0.0
var _accel_pitch := 0.0
var _idle_breath_t := 0.0
var _base_pose_height := 0.0
var _cel_mats: Array[ShaderMaterial] = []
var _hit_flash := 0.0
var _hit_flash_color := Color(1.0, 0.96, 0.88)
var _impact_shake_x := 0.0
var _flame_light: OmniLight3D
var _flame_t := 0.0
var display_height := 1.0
var _rest_scale := Vector3.ONE
var _rider: RefCounted
var _trainer_gait := false



static func pokemon_height(species: String, sprite_height: float) -> float:
	var dex_height := float(DexData.species(species).get("height_m", 0.0))
	if dex_height <= 0.0:
		return sprite_height
	# Pokédex height is sometimes a length. Compress the tallest species to
	# fit the original interiors while keeping small species legible.
	var readable := 0.43 + sqrt(dex_height) * 0.57
	readable = maxf(readable, float(SMALL_STANCE_HEIGHT.get(species, 0.0)))
	return clampf(maxf(sprite_height * 1.22, readable), 0.50, 3.35)


static func _pack_key(path: String) -> String:
	var model := path.get_file().get_basename()
	if model.begins_with("lets_go_"):
		return "actor-" + model
	if path.contains("/kanto/"):
		return "dex-" + model
	return ""


static func _available(path: String) -> bool:
	return ResourceLoader.exists(path) or WebRegion.available(_pack_key(path))


static func attach(sprite: Sprite3D, species: String, height: float, shiny := false, enable_when_loaded := false, edition := "") -> Node3D:
	var path := ""
	var asset_height := 1.0
	var dex_number := int(DexData.species(species).get("dex_no", 0))
	var fit_bounds := false
	var authored_rig := false
	if (species == "Pikachu" and edition in ["ash","tea","burning_shadows"]) or (species == "Articuno" and edition == "fossil"):
		path = "res://assets/aipro_3d/lets_go_collector_%s.glb" % species.to_lower()
		fit_bounds = true
	elif species.begins_with("lets_go_"):
		path = "res://assets/aipro_3d/%s.glb" % species
		asset_height = 1.73
	elif species in ["Pikachu", "Eevee"]:
		var pet := "pikachu" if species == "Pikachu" else "partner_eevee"
		path = "res://assets/aipro_3d/lets_go_%s.glb" % pet
		fit_bounds = true
	elif LETS_GO_CAST.has(species) and _available("res://assets/aipro_3d/lets_go_%s.glb" % LETS_GO_CAST[species]):
		path = "res://assets/aipro_3d/lets_go_%s.glb" % LETS_GO_CAST[species]
		asset_height = 1.73
	elif species.begins_with("field_"):
		path = "res://assets/aipro_3d/%s.glb" % species
		asset_height = 1.73
	elif dex_number >= 1 and dex_number <= 151:
		path = "res://assets/aipro_3d/kanto/%s.glb" % dex_number
		fit_bounds = true
	if (path.is_empty() or not _available(path)) and MODELS.has(species):
		fit_bounds = false
		var entry: Array = MODELS[species]
		path = "res://assets/aipro_3d/%s.glb" % entry[0]
		asset_height = float(entry[1])
	if path.is_empty() or not _available(path):
		return null
	authored_rig = path.get_file().begins_with("lets_go_")
	if authored_rig and not fit_bounds:
		asset_height = 1.73
	var rig: Node3D = new()
	rig.name = "AIPROModel"
	rig._trainer_gait = not fit_bounds and dex_number == 0
	rig.display_height = height
	if enable_when_loaded:
		rig.model_loaded.connect(rig.set_enabled.bind(true), CONNECT_ONE_SHOT)
	rig._motion_profile = &"hover" if species in FLOATING else &"ground"
	if edition == "fossil" and species == "Articuno":
		rig._motion_profile = &"collector_bird"
	elif species == "Pikachu":
		rig._motion_profile = &"partner_mouse"
	elif species in ["Charmander", "Charmeleon", "Squirtle", "Wartortle", "Psyduck"]:
		rig._motion_profile = &"biped"
	elif species in SWIMMERS:
		rig._motion_profile = &"swim"
	elif species in SERPENTINE:
		rig._motion_profile = &"slither"
	rig._setup(sprite, path, height / asset_height, species in WINGED, fit_bounds, authored_rig, dex_number if shiny else 0)
	if species in FIRE_GLOW:
		rig._attach_flame_glow()
	return rig

func _setup(sprite: Sprite3D, path: String, size: float, winged: bool, fit_bounds: bool, authored_rig: bool, shiny_dex: int) -> void:
	_sprite = sprite
	_layers = sprite.layers
	_shadow = sprite.cast_shadow
	visible = false
	sprite.add_child(self)
	_motion = RigMotion.new()
	_motion.name = "Motion"
	add_child(_motion)
	_attach_contact_shadow()
	_rest_scale = Vector3.ONE * size
	scale = _rest_scale
	var key := _pack_key(path)
	if key != "" and WebRegion.available(key) and not WebRegion.mounted.has(key):
		add_to_group("pending_web_model")
		await WebRegion.ensure(key)
		remove_from_group("pending_web_model")
	var asset := load(path) as PackedScene
	if not asset:
		push_error("Unable to load model " + path)
		return
	var model := asset.instantiate() as Node3D
	_motion.add_child(model)
	if fit_bounds:
		_fit_imported_model(model)
	_calibrate_materials(model)
	if shiny_dex > 0 and shiny_dex <= 151:
		_apply_shiny(model, shiny_dex)
	if authored_rig and not fit_bounds:
		# Some imported skin bounds describe bind-space geometry only. Keep the
		# animated character inside the culling bounds in mesh-local coordinates.
		var extent := AABB(Vector3(-1.5, -0.5, -1.5), Vector3(3, 3, 3))
		for mesh: MeshInstance3D in Props.meshes(model):
			if mesh.skin != null:
				mesh.custom_aabb = (mesh.global_transform.affine_inverse() * model.global_transform) * extent
	_motion.bind(model, winged, _motion_profile)
	_animation = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _animation:
		for clip in ["Idle", "Walk", "Run", "Fly", "Ride", "Swim"]:
			if _animation.has_animation(clip):
				var cycle := _animation.get_animation(clip)
				cycle.loop_mode = Animation.LOOP_LINEAR
				if _trainer_gait and clip in ["Walk", "Run"]:
					_shape_arm_swing(cycle, 1.38 if clip == "Run" else 1.24)
	model_loaded.emit()


# Increase the swing around each arm track's authored centre. The leg tracks
# keep their original foot-contact timing. Imported cycles may be shared.
func _shape_arm_swing(cycle: Animation, gain: float) -> void:
	if cycle.has_meta(&"aipro_arm_swing"):
		return
	cycle.set_meta(&"aipro_arm_swing", true)
	for track in cycle.get_track_count():
		if cycle.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var bone := cycle.track_get_path(track).get_concatenated_subnames()
		if bone not in [&"LArm", &"RArm", &"LForeArm", &"RForeArm"]:
			continue
		var count := cycle.track_get_key_count(track)
		if count < 3:
			continue
		var first: Quaternion = cycle.track_get_key_value(track, 0)
		var opposite: Quaternion = cycle.track_get_key_value(track, count / 2)
		var center := first.slerp(opposite, 0.5)
		for key in count:
			var original: Quaternion = cycle.track_get_key_value(track, key)
			cycle.track_set_key_value(track, key, center.slerp(original, gain).normalized())


func dress_collection(edition: String, token: String) -> void:
	if edition not in ["ash","tea","burning_shadows","fossil"]:
		return
	if _motion.get_child_count() == 0:
		model_loaded.connect(dress_collection.bind(edition, token), CONNECT_ONE_SHOT)
		return
	var ornament := preload("res://scripts/collection/edition_model.gd").new()
	var skeleton := _motion.find_children("*","Skeleton3D",true,false)
	var anchor: Node3D = _motion
	var head := -1
	if not skeleton.is_empty():
		var rig: Skeleton3D = skeleton[0]
		for i in rig.get_bone_count():
			if str(rig.get_bone_name(i)).to_lower().get_slice(" ", str(rig.get_bone_name(i)).count(" ")).get_slice("_",0) == "head":
				head = i
				break
		if head >= 0:
			var joint := BoneAttachment3D.new()
			rig.add_child(joint)
			joint.bone_idx = head
			anchor = joint
	anchor.add_child(ornament)
	if head >= 0:
		var rig: Skeleton3D = skeleton[0]
		var frame := rig.global_transform * rig.get_bone_global_pose(head)
		ornament.basis = frame.basis.inverse() * _motion.global_basis
		ornament.position = ornament.basis * Vector3(0,0.28 if edition != "fossil" else 0.23,0.008)
		if edition == "fossil":
			ornament.scale *= 0.62
	else:
		ornament.position.y = 0.84
		if edition == "fossil":
			ornament.position.x = 0.035
			ornament.scale *= 0.52
	ornament.build(edition, token)


func _attach_contact_shadow() -> void:
	if _contact_shadow_mat == null:
		var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var dx := (float(x) + 0.5) / 32.0 - 1.0
				var dy := (float(y) + 0.5) / 32.0 - 1.0
				var r := sqrt(dx * dx + dy * dy)
				var a := clampf(1.0 - smoothstep(0.18, 1.0, r), 0.0, 1.0)
				a = a * a * 0.44
				img.set_pixel(x, y, Color(0.06, 0.08, 0.14, a))
		var tex := ImageTexture.create_from_image(img)
		_contact_shadow_mat = StandardMaterial3D.new()
		_contact_shadow_mat.albedo_texture = tex
		_contact_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_contact_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_contact_shadow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_contact_shadow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_contact_shadow_mat.render_priority = -1
		_contact_shadow_mesh = PlaneMesh.new()
		_contact_shadow_mesh.size = Vector2(1.0, 1.0)
	var disc := MeshInstance3D.new()
	disc.name = "ContactShadow"
	disc.mesh = _contact_shadow_mesh
	disc.material_override = _contact_shadow_mat
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var radius := 0.92 if _trainer_gait else 1.08
	disc.scale = Vector3(radius, 1.0, radius)
	disc.position = Vector3(0.0, 0.018, 0.0)
	add_child(disc)


func _calibrate_materials(model: Node3D) -> void:
	for mesh: MeshInstance3D in Props.meshes(model):
		if mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			var base := mesh.get_active_material(surface) as BaseMaterial3D
			if base == null:
				continue
			var mat_name := (base.resource_name + " " + mesh.name).to_lower()
			var cel := ShaderMaterial.new()
			cel.shader = CEL_SHADER
			var tex := base.albedo_texture
			cel.set_shader_parameter("use_tex", tex != null)
			if tex != null:
				cel.set_shader_parameter("albedo_tex", tex)
			cel.set_shader_parameter("base_color", base.albedo_color)
			if mat_name.contains("eye") or mat_name.contains("iris") or mat_name.contains("pupil") or mat_name.contains("cornea"):
				cel.set_shader_parameter("is_eye", true)
				cel.set_shader_parameter("roughness_val", 0.16)
				cel.set_shader_parameter("metallic_val", 0.0)
				cel.set_shader_parameter("spec_strength", 1.15)
				cel.set_shader_parameter("rim_strength", 0.18)
			elif mat_name.contains("metal") or mat_name.contains("steel") or mat_name.contains("iron") \
					or mat_name.contains("gold") or mat_name.contains("silver") or mat_name.contains("buckle") \
					or mat_name.contains("badge") or mat_name.contains("glasses") or mat_name.contains("ring"):
				cel.set_shader_parameter("roughness_val", 0.28)
				cel.set_shader_parameter("metallic_val", 0.65)
				cel.set_shader_parameter("spec_strength", 0.95)
				cel.set_shader_parameter("rim_strength", 0.48)
			elif mat_name.contains("hair"):
				cel.set_shader_parameter("roughness_val", 0.56)
				cel.set_shader_parameter("spec_strength", 0.26)
				cel.set_shader_parameter("rim_strength", 0.30)
			elif mat_name.contains("skin") or mat_name.contains("face") or mat_name.contains("mouth"):
				cel.set_shader_parameter("roughness_val", 0.72)
				cel.set_shader_parameter("spec_strength", 0.12)
				cel.set_shader_parameter("rim_strength", 0.22)
				cel.set_shader_parameter("shadow_tint", Color(0.76, 0.56, 0.60))
			elif _trainer_gait:
				cel.set_shader_parameter("roughness_val", 0.78)
				cel.set_shader_parameter("spec_strength", 0.16)
				cel.set_shader_parameter("rim_strength", 0.26)
			else:
				# Vibrant Pokemon anime-PBR shading.
				cel.set_shader_parameter("roughness_val", 0.64)
				cel.set_shader_parameter("spec_strength", 0.24)
				cel.set_shader_parameter("rim_strength", 0.30)
			_cel_mats.append(cel)
			mesh.set_surface_override_material(surface, cel)


func _process(delta: float) -> void:
	if _hit_flash > 0.0:
		_hit_flash = maxf(_hit_flash - delta * 8.5, 0.0)
		for m in _cel_mats:
			m.set_shader_parameter("hit_flash", _hit_flash)
	if _flame_light != null:
		_flame_t = fposmod(_flame_t + delta, TAU * 10.0)
		_flame_light.light_energy = 1.05 + sin(_flame_t * 11.0) * 0.16 + sin(_flame_t * 17.3) * 0.09


func _attach_flame_glow() -> void:
	_flame_light = OmniLight3D.new()
	_flame_light.name = "FlameGlow"
	_flame_light.light_color = Color(1.0, 0.56, 0.20)
	_flame_light.light_energy = 1.05
	_flame_light.omni_range = 2.6
	_flame_light.omni_attenuation = 1.8
	_flame_light.shadow_enabled = false
	_flame_light.position = Vector3(0.0, 0.55, -0.42)
	add_child(_flame_light)


func trigger_hit_flash(intensity := 1.0, color := Color(1.0, 0.96, 0.88)) -> void:
	_hit_flash = clampf(intensity, 0.0, 1.0)
	_hit_flash_color = color
	for m in _cel_mats:
		m.set_shader_parameter("hit_flash", _hit_flash)
		m.set_shader_parameter("hit_flash_color", _hit_flash_color)


func set_impact_shake(offset_x: float) -> void:
	_impact_shake_x = offset_x
	if _motion != null:
		_motion.position.x = offset_x


func _apply_shiny(model: Node3D, dex: int) -> void:
	for mesh: MeshInstance3D in Props.meshes(model):
		for surface in mesh.mesh.get_surface_count():
			var original := mesh.get_active_material(surface) as BaseMaterial3D
			if not original:
				continue
			var material := ShaderMaterial.new()
			material.shader = preload("res://shaders/aipro_shiny.gdshader")
			material.set_shader_parameter("palette", load("res://assets/aipro_3d/shiny_palette.png"))
			material.set_shader_parameter("dex", dex)
			material.set_shader_parameter("body", original.albedo_texture)
			material.set_shader_parameter("base", original.albedo_color)
			mesh.set_surface_override_material(surface, material)


func _fit_imported_model(model: Node3D) -> void:
	var to_rig := global_transform.affine_inverse()
	var bounds := AABB()
	var first := true
	for mesh: MeshInstance3D in Props.meshes(model):
		var mesh_bounds := (to_rig * mesh.global_transform) * mesh.get_aabb()
		bounds = mesh_bounds if first else bounds.merge(mesh_bounds)
		first = false
	if bounds.size.y <= 0.001:
		return
	var origin := bounds.get_center()
	origin.y = bounds.position.y
	# Fit the imported scene beneath Motion so hops and attack lunges keep
	# their original distance in game units.
	var normalization := 1.0 / bounds.size.y
	model.position = (model.position - origin) * normalization
	model.scale *= normalization


func set_enabled(enabled: bool) -> void:
	if _enabled == enabled:
		return
	_enabled = enabled
	visible = enabled
	_sprite.layers = 0 if enabled else _layers
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if enabled else _shadow


func set_appearance_scale(amount: float) -> void:
	scale = _rest_scale * maxf(amount, 0.01)


static func set_subject_opacity(amount: float, sprite: Sprite3D) -> void:
	sprite.modulate.a = amount
	var visual := sprite.get_node_or_null("AIPROModel")
	if visual != null and visual._enabled:
		visual.visible = amount > 0.001
		visual.set_appearance_scale(amount)


func set_pose_pitch(pitch: float) -> void:
	_motion.rotation.x = pitch


func set_pose_height(height: float) -> void:
	_base_pose_height = height
	_motion.position.y = height


func _clip_blend_time(from_clip: StringName, to_clip: StringName) -> float:
	if (from_clip == &"Idle" and to_clip == &"Walk") or (from_clip == &"Walk" and to_clip == &"Idle"):
		return 0.22
	if (from_clip == &"Walk" and to_clip == &"Run") or (from_clip == &"Run" and to_clip == &"Walk"):
		return 0.18
	if (from_clip == &"Idle" and to_clip == &"Run") or (from_clip == &"Run" and to_clip == &"Idle"):
		return 0.20
	return 0.14


func pose(direction: Vector3, clip: StringName, delta: float, progress := -1.0) -> void:
	if not _enabled:
		return
	_face(direction, delta)
	if _trainer_gait:
		var world_pos := global_position
		var inst_speed := 0.0
		if _has_prev_world_pos and delta > 0.0001:
			var disp := world_pos - _prev_world_pos
			disp.y = 0.0
			inst_speed = disp.length() / delta
		_prev_world_pos = world_pos
		_has_prev_world_pos = true
		var prev_speed := _move_speed
		_move_speed = lerpf(_move_speed, inst_speed, 1.0 - exp(-10.0 * delta))
		var accel := (_move_speed - prev_speed) / maxf(delta, 0.001)
		var target_accel_pitch := clampf(accel * 0.0085, -0.075, 0.085)
		_accel_pitch = lerpf(_accel_pitch, target_accel_pitch, 1.0 - exp(-9.0 * delta))

		var roll := 0.0
		var lean := _accel_pitch
		var stride_bounce := 0.0
		var breath_scale_y := 1.0
		if clip in [&"Walk", &"Run"] and _animation and _animation.current_animation == clip:
			var phase := TAU * _animation.current_animation_position / maxf(_animation.current_animation_length, 0.01)
			var is_run := clip == &"Run"
			roll = sin(phase) * (0.052 if is_run else 0.032) + _bank_roll * (1.28 if is_run else 0.88)
			lean += (0.115 if is_run else 0.036)
			# Athletic double-frequency vertical stride spring (purely on _motion.position.y, zero bone distortion).
			if _base_pose_height <= 0.01:
				stride_bounce = (0.038 if is_run else 0.018) * (0.5 - 0.5 * cos(2.0 * phase))
			breath_scale_y = 1.0 + (0.014 if is_run else 0.007) * sin(2.0 * phase)
			# Subtle speed-matched playback cadence so footsteps never look floaty.
			var ref_speed := 6.2 if is_run else 3.4
			var speed_ratio := clampf(_move_speed / ref_speed, 0.82, 1.24) if _move_speed > 0.35 else 1.0
			_animation.speed_scale = lerpf(_animation.speed_scale, speed_ratio, 1.0 - exp(-8.0 * delta))
		elif _animation:
			_idle_breath_t = fposmod(_idle_breath_t + delta, TAU * 100.0)
			# Alive subtle idle breathing & gentle weight shift (safe whole-body motion).
			roll = sin(_idle_breath_t * 0.85) * 0.012
			breath_scale_y = 1.0 + sin(_idle_breath_t * 2.1) * 0.0085
			_animation.speed_scale = lerpf(_animation.speed_scale, 1.0, 1.0 - exp(-10.0 * delta))
		var blend := 1.0 - exp(-12.0 * delta)
		rotation.z = lerpf(rotation.z, roll, blend)
		rotation.x = lerpf(rotation.x, lean, blend)
		_motion.position.y = lerpf(_motion.position.y, _base_pose_height + stride_bounce, blend)
		var inv_xz := 1.0 / sqrt(clampf(breath_scale_y, 0.96, 1.04))
		_motion.scale = _motion.scale.lerp(Vector3(inv_xz, breath_scale_y, inv_xz), blend)
	if _animation == null or not _animation.has_animation(clip):
		if _animation != null:
			_animation.stop()
		_clip = &""
		_motion.update_pose(clip, delta, progress)
		return
	_motion.clear_pose()
	if _clip != clip:
		var blend_time := _clip_blend_time(_clip, clip)
		_clip = clip
		_animation.play(clip, blend_time, 0.0 if progress >= 0.0 else 1.0)
	if progress >= 0.0:
		var length := _animation.get_animation(clip).length
		_animation.seek(length * clampf(progress, 0.0, 1.0), true)


func _face(direction: Vector3, delta: float) -> void:
	var target_bank := 0.0
	if Vector2(direction.x, direction.z).length_squared() > 0.001:
		var desired := atan2(direction.x, direction.z)
		var prev_heading := _heading
		_heading = lerp_angle(_heading, desired, 1.0 - exp(-18.0 * delta))
		var turn_rate := angle_difference(prev_heading, _heading) / maxf(delta, 0.001)
		target_bank = clampf(-turn_rate * 0.022, -0.11, 0.11)
		rotation.y = _heading
	_bank_roll = lerpf(_bank_roll, target_bank, 1.0 - exp(-10.0 * delta))


func pose_rider(direction: Vector3, flying: bool, delta: float) -> void:
	_face(direction, delta)
	if _motion.get_child_count() == 0:
		return
	if _rider == null:
		_rider = preload("res://scripts/aipro_rider_pose.gd").new(self)
	if _clip != &"Seated":
		rotation.x = 0.0
		rotation.z = 0.0
		if _animation != null:
			_animation.stop()
		_motion.clear_pose()
		_clip = &"Seated"
	_rider.apply(self, flying)
