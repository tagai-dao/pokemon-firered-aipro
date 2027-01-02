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
# These Kanto imports use +Z as up and -Y as forward. Use the asset number
# rather than the species so alternate and authored models keep their axes.
const Z_UP_KANTO := [
	2, 3, 7, 8, 9, 10, 11, 12, 13, 26, 27, 28, 29, 30, 31, 32, 33, 34, 59, 63, 64, 65,
	66, 67, 68, 70, 79, 80, 84, 86, 87, 94, 104, 105, 107, 112, 115, 122, 123,
	127, 129, 130, 137, 138, 139, 142, 145, 151,
]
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
var _secondary_dex := 0
var _motion_profile: StringName
var _raised_tail_clips := false
var _native_strike := false
var _motion: Node3D
var _clip: StringName
var _enabled := false
const CloseMesh:=preload("res://scripts/coast/close_mesh.gd")
var _close_mesh:CloseMesh
var _listening := false
var _model_ready := false
var _want_enabled := false
var _subject_visible := true
var _heading := 0.0
var _bank_roll := 0.0
var _prev_world_pos := Vector3.ZERO
var _has_prev_world_pos := false
var _move_speed := 0.0
var _accel_pitch := 0.0
var _idle_breath_t := 0.0
var _idle_phase := -1.0
var _base_pose_height := 0.0
var _cel_mats: Array[ShaderMaterial] = []
var _sightline := Vector4.ZERO
var _controlled := false
var _dissolve:=0.


func clear_sight(amount:float)->void:
	if absf(amount-_dissolve)<.003 and (amount>0. or _dissolve==0.):return
	_dissolve=amount
	for mat in _cel_mats:
		mat.set_shader_parameter("crowd_fade",amount)


func protect_fighter(point: Vector4, controlled := false) -> void:
	if controlled != _controlled:
		_controlled = controlled
		for mat in _cel_mats:
			mat.set_shader_parameter("controlled_body", controlled)
	if point == _sightline:
		return
	_sightline = point
	for mat in _cel_mats:
		mat.set_shader_parameter("fighter_sightline", point)
var _hit_flash := 0.0
var _hit_flash_color := Color(1.0, 0.96, 0.88)
var _impact_shake_x := 0.0
var _flame_light: OmniLight3D
var _flame_t := 0.0
var display_height := 1.0
var _rest_scale := Vector3.ONE
var _cast_multiplier := 1.0
var _appearance_multiplier := 1.0
var _rider: RefCounted
var _rider_active := false
var _trainer_gait := false
var expression:=preload("res://scripts/coast/expression.gd").new()
var _field_gait := false
var _short_gait := false
var _center_steps := false
var _contact_shadow: MeshInstance3D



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
	if dex_number > 0 and dex_number not in [9,18,25,59,149]:
		rig._secondary_dex = dex_number
	rig.display_height = height
	# A later disable during a streamed load must supersede this initial choice.
	rig._want_enabled = enable_when_loaded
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
	if edition == "prism":
		rig.set_meta("prism_species",species)
	rig._setup(sprite, path, height / asset_height, species in WINGED, fit_bounds, authored_rig, dex_number if shiny else 0)
	if species in FIRE_GLOW:
		rig._attach_flame_glow()
	return rig

# Even resident models can take several milliseconds to instantiate and
# bind. Spread a crowd across frames while their fallback sprites remain live.
static var _crowd_frame := -1


func _setup(sprite: Sprite3D, path: String, size: float, winged: bool, fit_bounds: bool, authored_rig: bool, shiny_dex: int) -> void:
	_sprite = sprite
	_layers = sprite.layers
	_shadow = sprite.cast_shadow
	visible = false
	sprite.add_child(self)
	_motion = RigMotion.new()
	_motion.name = "Motion"
	add_child(_motion)
	_rest_scale = Vector3.ONE * size
	scale = _rest_scale
	_attach_contact_shadow()
	var key := _pack_key(path)
	if key != "" and WebRegion.available(key) and not WebRegion.mounted.has(key):
		add_to_group("pending_web_model")
		var ready_pack := await WebRegion.ensure(key, true)
		remove_from_group("pending_web_model")
		if not ready_pack:
			return
		if is_queued_for_deletion() or not is_instance_valid(_sprite) or get_parent() != _sprite:
			return
	if OS.has_feature("web") and is_inside_tree() and not Battle.in_battle and (
			sprite.get_parent().is_in_group("npc") or sprite.get_parent().is_in_group("wild")):
		while _crowd_frame == Engine.get_process_frames():
			await get_tree().process_frame
			if not is_inside_tree() or is_queued_for_deletion() or not is_instance_valid(_sprite) or get_parent() != _sprite:
				return
		_crowd_frame = Engine.get_process_frames()
	var asset := load(path) as PackedScene
	if not asset:
		push_error("Unable to load model " + path)
		return
	var model := asset.instantiate() as Node3D
	_motion.add_child(model)
	var wartortle := path.ends_with("/kanto/8.glb")
	if fit_bounds:
		if path.contains("/kanto/") and path.get_file().get_basename().to_int() in Z_UP_KANTO:
			model.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO) * model.transform
		model.set_meta(&"upright_fixed", true)
		preload("res://scripts/field_skin.gd").prepare(model)
		preload("res://scripts/coast/model_finish.gd").apply(model)
		_fit_imported_model(model)
		if path == "res://assets/aipro_3d/kanto/26.glb":
			_center_raichu_stance(model)
	else:
		preload("res://scripts/coast/model_finish.gd").apply(model)
		_fit_contact_shadow(model)
	if path.ends_with("lets_go_collector_articuno.glb"):
		_curve_collector_tail(model)
	_calibrate_materials(model)
	# Sightline and control normally only write on change. The values may
	# already be current even though these materials did not exist yet.
	if _controlled or _sightline != Vector4.ZERO:
		for mat in _cel_mats:
			mat.set_shader_parameter("controlled_body", _controlled)
			mat.set_shader_parameter("fighter_sightline", _sightline)
	if _hit_flash > 0.0:
		trigger_hit_flash(_hit_flash, _hit_flash_color)
	expression.mount(model)
	if shiny_dex > 0 and shiny_dex <= 151:
		_apply_shiny(model, shiny_dex)
	if path == "res://assets/aipro_3d/kanto/6.glb":
		for mesh: MeshInstance3D in Props.meshes(model):
			if mesh.name in ["Object_10", "Object_11"]:
				apply_tail_flame(mesh)
	if authored_rig and not fit_bounds:
		# Some imported skin bounds describe bind-space geometry only. Keep the
		# animated character inside the culling bounds in mesh-local coordinates.
		var extent := AABB(Vector3(-1.5, -0.5, -1.5), Vector3(3, 3, 3))
		for mesh: MeshInstance3D in Props.meshes(model):
			if mesh.skin != null:
				mesh.custom_aabb = (mesh.global_transform.affine_inverse() * model.global_transform) * extent
	# Short forelimbs need clearance above the knee in the neutral stance.
	var squirtle := path.ends_with("/kanto/7.glb")
	# The lifted tail is the lowest point in the bind pose. Set the
	# standing plane before measuring the heel for the foot solver.
	if wartortle:model.position.y-=.265
	_motion._secondary_dex = _secondary_dex
	_motion.bind(model, winged, _motion_profile, 0.39 if squirtle else 0.63, 1.15 if wartortle else 0.0)
	if _sprite.get_parent() is CharacterBody3D:
		# Heel/toe pivots and mid-stance in fitted model space. The 008 leg
		# chain measures 0.173 here compared with 0.248 on 007. Its long
		# toes need a flatter swing to clear the ground after push-off.
		if squirtle:
			_short_gait = _motion.bind_short_legs(-0.066, 0.148, 0.112, 1.0, 0.48)
		elif wartortle:
			_short_gait = _motion.bind_short_legs(-0.039, 0.120, 0.048, 0.70, 0.0)
		elif path.ends_with("/kanto/54.glb"):
			_short_gait = _motion.bind_webbed_feet()
		elif path.ends_with("/kanto/4.glb"):
			# The long toes need to unroll early to clear the ground.
			_short_gait = _motion.bind_short_legs(-0.066, 0.198, 0.306, 0.90, -0.40, 0.064)
			_center_steps = _short_gait
		elif path.ends_with("/kanto/5.glb"):
			# The heel and the ball share the ground at -0.30 radians.
			_short_gait = _motion.bind_short_legs(-0.040, 0.145, 0.305, 0.96, 0.23, 0.058, -0.30)
			_center_steps = _short_gait
		elif path.ends_with("/lets_go_pikachu.glb"):
			# The fitted paw rolls on a short rounded heel and elongated toes.
			_short_gait = _motion.bind_short_legs(-0.019, 0.136, 0.096, 0.99, 0.10)
			_center_steps = _short_gait
	_animation = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _animation:
		# Rigid node hierarchies cannot articulate through the procedural skeleton.
		# Reuse their existing strike when no more specific action exists.
		_native_strike = not _trainer_gait and _motion._joints.is_empty() and _animation.has_animation(&"Attack")
		if path == "res://assets/aipro_3d/kanto/149.glb":
			_native_strike = _animation.has_animation(&"Attack")
			_keep_clips_in_place(_animation, "pm0149_00_00_78", "origin_67")
		elif path == "res://assets/aipro_3d/kanto/150.glb":
			_raised_tail_clips = true
			_native_strike = _animation.has_animation(&"Attack")
			_keep_clips_in_place(_animation, "pm0150_00_00_86", "origin_75")
			_smooth_run_ankles(_animation)
			_animation.mixer_applied.connect(_settle_raised_heel)
		for clip in ["Idle", "Walk", "Run", "Fly", "Ride", "Swim"]:
			if _animation.has_animation(clip):
				var cycle := _animation.get_animation(clip)
				cycle.loop_mode = Animation.LOOP_LINEAR
				if path == "res://assets/aipro_3d/lets_go_red.glb":
					_restore_finger_tracks(cycle, model)
					if clip == "Idle":
						_relax_idle_hands(cycle)
				if _trainer_gait and clip in ["Walk", "Run"]:
					_shape_arm_swing(cycle, 1.38 if clip == "Run" else 1.24)
		# A gallery preview deliberately walks in place. Only field actors have
		# collision-resolved travel from which to drive the planted foot.
		if _trainer_gait and _sprite.get_parent() is CharacterBody3D:
			_field_gait = _motion.bind_trainer(_animation)
	var closer:=CloseMesh.new()
	if closer.bind(model):_close_mesh=closer
	_model_ready = true
	if _want_enabled:
		set_enabled(true)
	model_loaded.emit()


# Symmetric sampling preserves the strike time and wraps the loop boundary.
# Never filter the shared run a second time when another actor loads it.
static func _smooth_run_ankles(player: AnimationPlayer) -> void:
	if not player.has_animation(&"Run"):
		return
	var run := player.get_animation(&"Run")
	if run.has_meta(&"ankle_filter") or run.length <= 0.0:
		return
	run.set_meta(&"ankle_filter", true)
	for track in run.get_track_count():
		if run.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var bone := String(run.track_get_path(track).get_concatenated_subnames())
		if bone not in ["left_foot_51","right_foot_57"]:
			continue
		var filtered: Array[Quaternion] = []
		for i in run.track_get_key_count(track):
			var t := run.track_get_key_time(track,i)
			var prev := run.rotation_track_interpolate(track,fposmod(t-0.04,run.length))
			var next := run.rotation_track_interpolate(track,fposmod(t+0.04,run.length))
			var q: Quaternion = run.track_get_key_value(track,i)
			filtered.append(q.slerp(prev.slerp(next,0.5),0.55).normalized())
		for i in filtered.size():
			run.track_set_key_value(track,i,filtered[i])


static func _keep_clips_in_place(player: AnimationPlayer, root_bone: String, origin_bone: String) -> void:
	# These two Y-up rigs retain a -90° export rotation and forward travel
	# in their clips. The actor already owns both facing and displacement.
	for clip in player.get_animation_list():
		var animation := player.get_animation(clip)
		for track in animation.get_track_count():
			var bone := String(animation.track_get_path(track).get_concatenated_subnames())
			var type := animation.track_get_type(track)
			if (type == Animation.TYPE_ROTATION_3D and bone == root_bone) \
					or (type == Animation.TYPE_POSITION_3D and bone == origin_bone):
				animation.track_set_enabled(track, false)


# Import optimization can omit constant rotations. Restore them on each clip
# so idle finger curls blend back to the authored rest pose during locomotion.
func _restore_finger_tracks(cycle: Animation, model: Node3D) -> void:
	if cycle.has_meta(&"hand_tracks"):
		return
	var bones := model.find_children("*", "Skeleton3D", true, false)
	if bones.is_empty():
		return
	var skeleton := bones[0] as Skeleton3D
	var path := str(_animation.get_node(_animation.root_node).get_path_to(skeleton))
	for i in skeleton.get_bone_count():
		var bone := skeleton.get_bone_name(i)
		if not bone.substr(1).begins_with("Finger") or bone.substr(7, 1) == "A":
			continue
		var track_path := NodePath(path + ":" + bone)
		if cycle.find_track(track_path, Animation.TYPE_ROTATION_3D) >= 0:
			continue
		var t := cycle.add_track(Animation.TYPE_ROTATION_3D)
		cycle.track_set_path(t, track_path)
		cycle.rotation_track_insert_key(t, 0.0, skeleton.get_bone_rest(i).basis.get_rotation_quaternion())
	cycle.set_meta(&"hand_tracks", true)


# Corrections in the local axes of the existing Red idle tracks. Shared
# resources are corrected just once, keeping the authored breathing cycle.
func _relax_idle_hands(cycle: Animation) -> void:
	if cycle.has_meta(&"relaxed_hands"):
		return
	cycle.set_meta(&"relaxed_hands", true)
	for track in cycle.get_track_count():
		if cycle.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var name := String(cycle.track_get_path(track).get_concatenated_subnames())
		var side := 1.0 if name.begins_with("L") else -1.0
		var part := name.substr(1)
		var offset := Quaternion.IDENTITY
		if part == "Arm":
			offset = Quaternion(Vector3.BACK, 0.11 * side)
		elif part == "ForeArm":
			offset = Quaternion(Vector3.UP, -0.32) * Quaternion(Vector3.BACK, -0.09 * side)
		elif part == "Hand":
			offset = Quaternion(Vector3.RIGHT, -0.32 * side) * Quaternion(Vector3.BACK, -0.10 * side)
		elif part.begins_with("Finger") and part.length() == 8:
			var curl := 0.0 if part[6] == "A" else (0.44 if part[7] == "1" else 0.64)
			offset = Quaternion(Vector3.BACK, -side * curl)
		else:
			continue
		for k in cycle.track_get_key_count(track):
			var original: Quaternion = cycle.track_get_key_value(track, k)
			cycle.track_set_key_value(track, k, (original * offset).normalized())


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
	if edition not in ["ash","tea","burning_shadows","fossil","mew_v","prism"]:
		return
	if _motion.get_child_count() == 0:
		model_loaded.connect(dress_collection.bind(edition, token), CONNECT_ONE_SHOT)
		return
	if edition == "prism":
		var badge := preload("res://scripts/collection/prism.gd").new()
		add_child(badge)
		var species: String = get_meta("prism_species","")
		if species == "Mewtwo":
			badge.position.z = 0.55
			if _contact_shadow:
				_contact_shadow.position.z = 0.55
		badge.build(token,species)
		if species != "Pikachu": return
		var old := _motion.find_child("TokenCrown",true,false)
		if old: old.free()
	var ornament := preload("res://scripts/collection/edition_model.gd").new()
	if edition == "mew_v":
		_motion.add_child(ornament)
		ornament.position = Vector3(0,0.49,0.74)
		ornament.build(edition,token)
		return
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
			if edition == "prism": joint.name = "TokenCrown"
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
			# The baked bird has only body and wing bones. Its long tail
			# shifts the fitted center far behind the head.
			ornament.position = Vector3(0,0.937,0.323)
			ornament.scale *= 0.255
	ornament.build(edition, token)
	var variant := int(ornament.STYLES.get(token,-1))
	if edition == "fossil" and variant >= 0:
		var overlay := ShaderMaterial.new()
		overlay.shader=preload("res://shaders/collector_plumage.gdshader")
		overlay.set_shader_parameter("accent",Color(ornament.ACCENTS[variant]))
		overlay.set_shader_parameter("pattern",float(variant))
		for part in Props.meshes(_motion.get_child(0)):
			if part.mesh and part.mesh.get_surface_count()==3:
				part.material_overlay=overlay


func _attach_contact_shadow() -> void:
	if _contact_shadow != null:
		return
	if _sprite != null and _sprite.get_parent() != null and _sprite.get_parent().get_node_or_null("ContactShadow") != null:
		return
	if _contact_shadow_mat == null:
		var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var dx := (float(x) + 0.5) / 32.0 - 1.0
				var dy := (float(y) + 0.5) / 32.0 - 1.0
				var r := sqrt(dx * dx + dy * dy)
				# Grounded soft-core radial falloff: crisp dark core directly under paws/feet,
				# feathering smoothly out to transparent at the edge.
				var falloff := clampf(1.0 - smoothstep(0.16, 1.0, r), 0.0, 1.0)
				var a := pow(falloff, 1.45) * 0.58
				img.set_pixel(x, y, Color(0.06, 0.08, 0.05, a))
		var tex := ImageTexture.create_from_image(img)
		_contact_shadow_mat = StandardMaterial3D.new()
		_contact_shadow_mat.albedo_texture = tex
		_contact_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_contact_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_contact_shadow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_contact_shadow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_contact_shadow_mat.render_priority = 1
		_contact_shadow_mesh = PlaneMesh.new()
		_contact_shadow_mesh.size = Vector2(1.0, 1.0)
	var disc := MeshInstance3D.new()
	disc.name = "ContactShadow"
	disc.mesh = _contact_shadow_mesh
	disc.material_override = _contact_shadow_mat
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var radius := 0.94 if _trainer_gait else 1.12
	disc.scale = Vector3(radius, 1.0, radius)
	disc.position = Vector3(0.0, 0.03 / maxf(_rest_scale.y, 0.25), 0.0)
	add_child(disc)
	_contact_shadow = disc


func _fit_contact_shadow(model: Node3D) -> void:
	if _contact_shadow == null or not is_instance_valid(_contact_shadow):
		return
	var to_rig := global_transform.affine_inverse()
	var bounds := AABB()
	var first := true
	for mesh: MeshInstance3D in Props.meshes(model):
		if mesh.mesh == null:
			continue
		var mb := (to_rig * mesh.global_transform) * mesh.get_aabb()
		bounds = mb if first else bounds.merge(mb)
		first = false
	var y_lift := 0.03 / maxf(_rest_scale.y, 0.25)
	if first or bounds.size.length_squared() <= 0.0001:
		_contact_shadow.position = Vector3(0.0, y_lift, 0.0)
		return
	var sx := clampf(bounds.size.x * 1.12, 0.78, 2.20)
	var sz := clampf(bounds.size.z * 1.12, 0.78, 2.20)
	if _trainer_gait:
		var r := clampf(maxf(bounds.size.x, bounds.size.z) * 1.05, 0.85, 1.25)
		sx = r
		sz = r
	var center := bounds.get_center()
	_contact_shadow.scale = Vector3(sx, 1.0, sz)
	_contact_shadow.position = Vector3(clampf(center.x, -0.25, 0.25), y_lift, clampf(center.z, -0.25, 0.25))


# Bend the baked ribbon below the feet, leaving the bind pose, wings
# and shared imported mesh untouched.
static func _curve_collector_tail(model: Node3D) -> void:
	for mesh: MeshInstance3D in Props.meshes(model):
		var source := mesh.mesh as ArrayMesh
		if source == null or source.get_surface_count() != 3:
			continue
		var curved := ArrayMesh.new()
		for i in 3:
			var arrays := source.surface_get_arrays(i)
			if i != 1:
				var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				for j in vertices.size():
					var v := vertices[j]
					if v.z > 0.0 and v.y < 1.35:
						v.x += signf(v.x)*0.16*(1.0-smoothstep(0.65,1.35,v.y))
					var t := clampf((-v.z - 0.6) / 7.92,0,1)
					v.x = v.x * (1.0+0.48*sin(PI*t)) + 1.22*sin(TAU*t)*sin(PI*t)
					v.y += 0.55*t*t
					vertices[j] = v
				arrays[Mesh.ARRAY_VERTEX] = vertices
			curved.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			curved.surface_set_material(i,source.surface_get_material(i))
		mesh.mesh = curved


const Surfaces := preload("res://scripts/coast/surfaces.gd")

func _calibrate_materials(model: Node3D) -> void:
	var finish := Surfaces.profile(model)
	for mesh: MeshInstance3D in Props.meshes(model):
		if mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			var base := mesh.get_active_material(surface) as BaseMaterial3D
			if base == null:
				continue
			# A reversed black outline shell needs its original backface culling.
			if model.scene_file_path.ends_with("/kanto/95.glb") and mesh.name == &"Object_9_baked":
				continue
			if model.scene_file_path.ends_with("/kanto/41.glb") and base.resource_name == "outline":
				continue
			if (model.scene_file_path.ends_with("/kanto/126.glb") or model.scene_file_path.ends_with("/kanto/78.glb")) and base.resource_name.begins_with("Fire"):
				var fire := StandardMaterial3D.new()
				fire.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				fire.albedo_color = Color(1,0.78,0.16) if "Core" in base.resource_name else Color(1,0.29,0.035,0.38)
				if "Sten" in base.resource_name:
					fire.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mesh.set_surface_override_material(surface,fire)
				continue
			# "Skin" at the end of a skinned clothing node is not a skin material.
			var part:=String(base.resource_name).to_lower()
			var mat_name:=(part+" "+String(mesh.name).to_lower().trim_suffix("skin"))
			var cel := ShaderMaterial.new()
			cel.shader = CEL_SHADER
			if _trainer_gait and String(mesh.name).to_lower().get_slice("_", 2) in [
					"backclothskin", "coatinskin", "topsinskin", "skirtbackskin", "topsbackskin", "topsbackclothskin"]:
				cel.set_shader_parameter("lining", true)
			var tex := base.albedo_texture
			cel.set_shader_parameter("use_tex", tex != null)
			if tex != null:
				cel.set_shader_parameter("albedo_tex", tex)
			# The imported gas clouds are transparent volumes. Alpha clipping
			# their skin at .45 hides the actor inside the purple shell.
			var mist := (model.scene_file_path.ends_with("/kanto/92.glb") and part in ["palettematerial005","palettematerial006"]) or (model.scene_file_path.ends_with("/kanto/109.glb") and part=="palettematerial002")
			var ember := model.scene_file_path.ends_with("/kanto/146.glb") and part=="fire_01"
			if (mist or ember) and tex:
				var vapour := ShaderMaterial.new()
				vapour.shader=preload("res://shaders/coast_vapour.gdshader")
				vapour.set_shader_parameter("albedo_tex",tex)
				vapour.set_shader_parameter("ember",ember)
				vapour.set_shader_parameter("crowd_fade",_dissolve)
				mesh.set_surface_override_material(surface,vapour)
				mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mesh.mesh.get_surface_count()==1 else mesh.cast_shadow
				_cel_mats.append(vapour)
				continue
			var collector = get_meta("prism_species","")
			if collector == "Lapras":
				cel.set_shader_parameter("atlas_edges",true)
			cel.set_shader_parameter("base_color", base.albedo_color * (Color(0.96,0.89,0.86) if collector == "Flareon" else Color.WHITE))
			# This small, separate pupil mask is pure white plus alpha.
			if model.scene_file_path.ends_with("/kanto/46.glb") and part=="bodyb":
				cel.set_shader_parameter("base_color",Color("351b1f"))
			# Some rigs use numbered materials. Match only dedicated eye atlases,
			# never a species name or an entire folder in the texture path.
			var atlas := tex.resource_path.get_file().get_basename().to_lower() if tex != null else ""
			var face_role := expression.sheet_role(model,atlas)
			if face_role>=6:expression.bind(model,mat_name,cel,face_role)
			var eye_atlas := atlas.get_slice("_", atlas.count("_")) in ["eye1", "eyea1", "eyeb1"]
			var optical := face_role in [1,2,3,4,5] or eye_atlas or mat_name.contains("eye") or mat_name.contains("iris") or mat_name.contains("pupil") or mat_name.contains("cornea")
			if optical:
				cel.set_shader_parameter("is_eye", true)
				if _trainer_gait:
					# The eye sheet also covers the bridge and temples.
					cel.set_shader_parameter("flesh",true)
					cel.set_shader_parameter("shadow_tint",Color(.74,.52,.50))
				expression.bind(model,mat_name,cel,face_role)
				cel.set_shader_parameter("roughness_val", 0.16)
				cel.set_shader_parameter("metallic_val", 0.0)
				cel.set_shader_parameter("spec_strength", 0.74)
				cel.set_shader_parameter("rim_strength", 0.18)
			elif mat_name.contains("metal") or mat_name.contains("steel") or mat_name.contains("iron") \
					or mat_name.contains("gold") or mat_name.contains("silver") or mat_name.contains("buckle") \
					or mat_name.contains("badge") or mat_name.contains("glasses") or mat_name.contains("ring"):
				cel.set_shader_parameter("roughness_val", 0.28)
				cel.set_shader_parameter("metallic_val", 0.65)
				cel.set_shader_parameter("spec_strength", 0.95)
				cel.set_shader_parameter("rim_strength", 0.48)
			elif mat_name.contains("hair"):
				cel.set_shader_parameter("finish_kind", Surfaces.Finish.HAIR)
				cel.set_shader_parameter("roughness_val", 0.56)
				cel.set_shader_parameter("spec_strength", 0.26)
				cel.set_shader_parameter("rim_strength", 0.30)
			elif mat_name.contains("skin") or mat_name.contains("face") or mat_name.contains("mouth") \
					or mat_name.contains("forearm") or mat_name.contains("hand") or mat_name.contains("neck"):
				cel.set_shader_parameter("roughness_val", 0.78)
				cel.set_shader_parameter("spec_strength", 0.08)
				cel.set_shader_parameter("rim_strength", 0.14)
				cel.set_shader_parameter("shadow_tint", Color(0.74, 0.52, 0.50))
				if _trainer_gait:cel.set_shader_parameter("flesh", true)
			elif _trainer_gait:
				var leather:=part in ["bag","shoes","obj","boots"]
				cel.set_shader_parameter("textile", 2. if leather else 1.)
				cel.set_shader_parameter("roughness_val", .573 if leather else .842)
				cel.set_shader_parameter("spec_strength", 0.14)
				cel.set_shader_parameter("rim_strength", 0.20)
			else:
				# Vibrant Pokemon anime-PBR shading with restrained rim so bright creatures never blow out.
				cel.set_shader_parameter("roughness_val", 0.66)
				cel.set_shader_parameter("spec_strength", 0.20)
				cel.set_shader_parameter("rim_strength", 0.20)
			if not _trainer_gait:
				Surfaces.finish(cel,finish,optical or face_role>0,part)
			cel.set_shader_parameter("crowd_fade",_dissolve)
			_cel_mats.append(cel)
			mesh.set_surface_override_material(surface, cel)


func _process(delta: float) -> void:
	if is_visible_in_tree():
		expression.tick(delta)
		if not _trainer_gait and not _listening and _model_ready and _sprite and not Battle.in_battle:
			var subject := _sprite.get_parent() as CharacterBody3D
			if subject and subject.is_in_group("companion") and not subject.is_in_group("combatant"):
				_listening = true
				var gaze := preload("res://scripts/coast/companion_gaze.gd").new()
				if gaze.bind(subject,self):
					_motion.follows_trainer = true
				else:
					gaze.free()
		if _close_mesh:_close_mesh.tick(self,display_height*_cast_multiplier,delta)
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
	var lut := load("res://assets/aipro_3d/shiny_palette.png") as Texture2D
	for cel: ShaderMaterial in _cel_mats:
		cel.set_shader_parameter("shiny_lut", lut)
		cel.set_shader_parameter("shiny_dex", dex)
		cel.set_meta("shiny_variant", true)
	# A few special effects intentionally keep their original standard material.
	for mesh: MeshInstance3D in Props.meshes(model):
		for surface in mesh.mesh.get_surface_count():
			var original := mesh.get_active_material(surface) as BaseMaterial3D
			if not original:
				continue
			var material := ShaderMaterial.new()
			material.shader = preload("res://shaders/aipro_shiny.gdshader")
			material.set_shader_parameter("palette", lut)
			material.set_shader_parameter("dex", dex)
			material.set_shader_parameter("body", original.albedo_texture)
			material.set_shader_parameter("base", original.albedo_color)
			mesh.set_surface_override_material(surface, material)


func _fit_imported_model(model: Node3D) -> void:
	var to_motion := _motion.global_transform.affine_inverse()
	var bounds := AABB()
	var first := true
	for mesh: MeshInstance3D in Props.meshes(model):
		if mesh.mesh == null:
			continue
		var frame := to_motion * mesh.global_transform
		# Skin vertices live in bind space. These imports share one rest-space
		# transform across all joints, so a single resolved bind is sufficient.
		var skeleton := mesh.get_node_or_null(mesh.skeleton) as Skeleton3D
		if mesh.skin != null and skeleton != null:
			for i in mesh.skin.get_bind_count():
				var bone := mesh.skin.get_bind_bone(i)
				if bone < 0:
					bone = skeleton.find_bone(mesh.skin.get_bind_name(i))
				if bone >= 0:
					frame = frame * skeleton.get_bone_global_rest(bone) * mesh.skin.get_bind_pose(i)
					break
		var mesh_bounds := _rest_bounds(mesh.mesh, frame)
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
	# Preserve the wide models' footprint without shrinking their height.
	# Scale both horizontal axes equally to retain their top-down silhouette.
	if model.scene_file_path.get_file().get_basename().to_int() in [74, 102] and model.scene_file_path.contains("/kanto/"):
		var horizontal := minf(1.0, 2.05 / maxf(bounds.size.x * normalization, 0.001))
		model.position.x *= horizontal
		model.position.z *= horizontal
		model.scale.x *= horizontal
		model.scale.z *= horizontal
	# A long tail can put the actual feet well beyond the collision body.
	# Correct the field origin in fitted metres. Studio rigs intentionally
	# rotate around the complete silhouette, including the tail.
	if _sprite.get_parent() is CharacterBody3D and model.scene_file_path.contains("/kanto/"):
		var anchor:float={8:.11175,38:.584,149:.339,150:.536}.get(model.scene_file_path.get_file().get_basename().to_int(),.0)
		model.position.z-=anchor
	model.scale *= normalization
	if _contact_shadow != null:
		var footprint := bounds.size * normalization
		_contact_shadow.scale = Vector3(clampf(footprint.x, 0.42, 1.12), 1.0,
			clampf(footprint.z, 0.55, 1.35))


func _center_raichu_stance(model: Node3D) -> void:
	# The long tail moves the full mesh center behind both feet. Recenter
	# the standing pose once, keeping the fitted ground plane and height.
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var skeleton := skeletons[0] as Skeleton3D
	var left := skeleton.find_bone("LFoot")
	var right := skeleton.find_bone("RFoot")
	if left < 0 or right < 0:
		return
	var feet := (skeleton.get_bone_global_rest(left).origin + skeleton.get_bone_global_rest(right).origin) * 0.5
	var offset := _motion.to_local(skeleton.to_global(feet))
	model.position -= Vector3(offset.x, 0.0, offset.z)


static func _rest_bounds(mesh: Mesh, frame: Transform3D) -> AABB:
	# A rotated box can add empty space below the feet. Only oblique parts
	# need vertex measurements. Axis swaps and uniform scales stay cheap.
	for axis: Vector3 in [frame.basis.x, frame.basis.y, frame.basis.z]:
		var unit := axis.normalized().abs()
		if unit[unit.max_axis_index()] >= 0.9999999:
			continue
		var bounds := AABB()
		var first := true
		for surface in mesh.get_surface_count():
			var points: PackedVector3Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for point in frame * points:
				bounds = AABB(point, Vector3.ZERO) if first else bounds.expand(point)
				first = false
		return bounds
	return frame * mesh.get_aabb()


func set_enabled(enabled: bool) -> void:
	_want_enabled = enabled
	if enabled and not _model_ready:
		return
	if _enabled == enabled:
		return
	_enabled = enabled
	visible = enabled and _subject_visible
	# Godot 4.7 can keep stale light pairs when an indexed mesh switches
	# layers (godotengine/godot#121989). Unindex only the sprite's RID.
	# Hiding its Node3D would also hide this rig and all its children.
	var indexed := _sprite.is_visible_in_tree()
	var instance := _sprite.get_instance()
	if indexed:
		RenderingServer.instance_set_visible(instance, false)
	_sprite.layers = 0 if enabled else _layers
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if enabled else _shadow
	if indexed:
		RenderingServer.instance_set_visible(instance, true)


# Battle size and send-out fades change independently, including on cached rigs.
func set_cast_multiplier(amount: float) -> void:
	_cast_multiplier = amount
	scale = _rest_scale * _cast_multiplier * _appearance_multiplier


func set_appearance_scale(amount: float) -> void:
	_appearance_multiplier = maxf(amount, 0.01)
	scale = _rest_scale * _cast_multiplier * _appearance_multiplier


static func set_subject_opacity(amount: float, sprite: Sprite3D) -> void:
	sprite.modulate.a = amount
	var visual := sprite.get_node_or_null("AIPROModel")
	if visual != null:
		visual._subject_visible = amount > 0.001
		visual.visible = visual._enabled and visual._subject_visible
		visual.set_appearance_scale(amount)


func set_idle_phase(phase: float) -> void:
	_idle_phase = phase
	_idle_breath_t = phase * TAU / 0.85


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
	if _rider_active:
		_rider_active = false
		_clip = &""
	var distance := -1.0
	var center_steps := false
	if _short_gait or (_motion._field_dex in [111,128,134,136] and _sprite.get_parent() is CharacterBody3D):
		var actor := _sprite.get_parent() as CharacterBody3D
		var following := actor.is_in_group("companion") and not actor.is_in_group("combatant")
		center_steps = _center_steps and following and clip in [&"Idle", &"Walk", &"Run"] and progress < 0.0
		if following and _has_prev_world_pos and clip in [&"Walk", &"Run"] and progress < 0.0 and delta > 0.0001:
			var disp := actor.global_position - _prev_world_pos
			disp.y = 0.0
			var travel := disp.length()
			if travel < 0.06 * delta or travel > 16.0 * delta or delta > 0.25:
				clip = &"Idle"
			else:
				distance = travel / global_basis.get_scale().y
				# Face actual travel through passing turns, including lateral corrections.
				if _motion.compact_pivot() or _motion._field_dex in [111,128,134,136]:
					direction = disp / travel
		_prev_world_pos = actor.global_position
		_has_prev_world_pos = true
	if _trainer_gait:
		var world_pos := global_position
		var inst_speed := 0.0
		if _has_prev_world_pos and delta > 0.0001:
			var disp := world_pos - _prev_world_pos
			disp.y = 0.0
			inst_speed = disp.length() / delta
			if _field_gait and clip in [&"Walk", &"Run"] and progress < 0.0:
				if inst_speed < 0.06 or inst_speed > 16.0:
					clip = &"Idle"
				else:
					direction = disp.normalized()
		_prev_world_pos = world_pos
		_has_prev_world_pos = true
		_face(direction, delta)
		if _field_gait:
			if inst_speed > 16.0 or delta > 0.25:
				inst_speed = 0.0
				_move_speed = 0.0
				_accel_pitch = 0.0
			_motion.trainer_cadence(clip if inst_speed >= 0.06 and progress < 0.0 else &"Idle", inst_speed, delta)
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
			if not _field_gait:
				_animation.speed_scale = lerpf(_animation.speed_scale, speed_ratio, 1.0 - exp(-8.0 * delta))
		elif _animation:
			_idle_breath_t = fposmod(_idle_breath_t + delta, TAU * 100.0)
			# Alive subtle idle breathing & gentle weight shift (safe whole-body motion).
			roll = sin(_idle_breath_t * 0.85) * 0.012
			breath_scale_y = 1.0 + sin(_idle_breath_t * 2.1) * 0.0085
			if not _field_gait:
				_animation.speed_scale = lerpf(_animation.speed_scale, 1.0, 1.0 - exp(-10.0 * delta))
		var blend := 1.0 - exp(-12.0 * delta)
		rotation.z = lerpf(rotation.z, roll, blend)
		rotation.x = lerpf(rotation.x, lean, blend)
		_motion.position.y = lerpf(_motion.position.y, _base_pose_height + stride_bounce, blend)
		var inv_xz := 1.0 / sqrt(clampf(breath_scale_y, 0.96, 1.04))
		_motion.scale = _motion.scale.lerp(Vector3(inv_xz, breath_scale_y, inv_xz), blend)
	else:
		var compact: bool = distance > 0.0 and _motion.compact_pivot()
		_face(direction, delta, 32.0 if compact else 18.0, compact and center_steps)
	# 150's rest box reaches the tail tip. In the supplied clips the tail
	# lifts and both feet start 29.5% above that anchor. Keep combat on the
	# authored skeleton so a change of action never swaps its ground plane.
	if _native_strike and clip in [&"Swipe", &"Lunge", &"Cast"] and not _animation.has_animation(clip):
		clip = &"Attack"
	elif _raised_tail_clips and not _animation.has_animation(clip):
		clip = &"Idle"
	if _animation == null or not _animation.has_animation(clip):
		if _animation != null:
			_animation.stop()
		_clip = &""
		_motion.update_pose(clip, delta, progress, distance, center_steps)
		if _center_steps and _flame_light:
			_flame_light.position.z = -0.42 + _motion.position.z
		return
	_motion.clear_pose()
	if _raised_tail_clips:
		_motion.scale = Vector3.ONE * STANCE_SCALE
		_motion.position.y = TOE_PLANE + (_motion._support.shift if _motion._support else .0)
	var changed := _clip != clip
	var first_pose := _clip == &"" and _trainer_gait and progress < 0.
	var phase := -1.0
	var blend_time := 0.0
	if changed:
		blend_time = _clip_blend_time(_clip, clip)
		if clip == &"Idle" and progress < 0.0 and _trainer_gait:
			phase = _idle_phase
		if _field_gait and clip in [&"Walk", &"Run"] and _clip in [&"Walk", &"Run"] and _animation.is_playing():
			phase = _animation.current_animation_position / maxf(_animation.current_animation_length, 0.00001)
		_clip = clip
	if _secondary_dex > 0 and not _raised_tail_clips:
		# Preserve the native bone tracks and ground plane.
		var hit := sin(PI * clampf(progress,0.0,1.0)) if progress >= 0.0 else 0.0
		var bank := 0.55 * _bank_roll if clip in [&"Run",&"Walk"] else 0.0
		_motion.rotation.z = lerpf(_motion.rotation.z,bank+hit*0.065,1.0-exp(-16.0*delta))
	preload("res://scripts/clip_clock.gd").apply(_animation, clip, changed, blend_time, phase, progress)
	# Play starts on the next idle tick. A freshly instantiated actor can be
	# drawn this frame (dialogue, party preview and streamed NPCs).
	if first_pose:
		_animation.advance(0.)


const STANCE_SCALE := 1.396
const TOE_PLANE := -0.295 * STANCE_SCALE

# This rig plays its supplied walk and run directly. Read the new bone
# transforms after the animation mixer, avoiding one-frame ankle lag.
func _settle_raised_heel() -> void:
	if not _enabled or not _motion._support or not _raised_tail_clips:
		return
	_motion.position.y = TOE_PLANE
	var moving := _clip in [&"Idle", &"Walk", &"Run"]
	_motion.position.y += _motion._support.solve(_motion._skeleton, _motion.transform, moving, get_process_delta_time())


func _face(direction: Vector3, delta: float, response := 18.0, pivot := false) -> void:
	var target_bank := 0.0
	if Vector2(direction.x, direction.z).length_squared() > 0.001:
		var desired := atan2(direction.x, direction.z)
		var prev_heading := _heading
		_heading = lerp_angle(_heading, desired, 1.0 - exp(-response * delta))
		if pivot and _motion.turning_step(angle_difference(prev_heading, desired)):
			_heading = rotate_toward(prev_heading, _heading, 32.0 * delta)
		var turn_rate := angle_difference(prev_heading, _heading) / maxf(delta, 0.001)
		target_bank = clampf(-turn_rate * 0.022, -0.11, 0.11)
		rotation.y = _heading
	_bank_roll = lerpf(_bank_roll, target_bank, 1.0 - exp(-10.0 * delta))


func pose_rider(direction: Vector3, flying: bool, delta: float, ride: Node3D = null) -> void:
	# The mount has already filtered the turn. A second lag here makes the
	# rider overshoot both stirrups on switchbacks.
	if ride and ride.gear:
		_heading = atan2(direction.x, direction.z)
		rotation.y = _heading
	else:
		_face(direction, delta)
	if _motion.get_child_count() == 0:
		return
	if _rider == null:
		_rider = preload("res://scripts/aipro_rider_pose.gd").new(self)
	if not _rider_active:
		rotation.x = 0.0
		rotation.z = 0.0
		if _animation != null:
			_animation.stop()
		_motion.clear_pose()
		_rider_active = true
		# This is the saddle-specific Ride pose, built on the rider skeleton.
		_clip = &"Ride"
	_rider.apply(self, flying)
	if ride and ride.species == "Arcanine":
		_rider.gallop(self, ride)
	elif flying:
		_idle_breath_t = fposmod(_idle_breath_t + delta, TAU * 100.0)
		var flex := 0.064 * sin(_idle_breath_t * 6.4 - 0.94)
		_rider._tilt("Spine2", global_basis.x.normalized(), flex)
		_rider._tilt("Head", global_basis.x.normalized(), -0.7 * flex)
		_rider._tilt("Head", global_basis.y.normalized(), 0.19 * sin(_idle_breath_t * 1.44))

	if ride and ride.gear:
		_rider.brace(ride)

static var _tail_shader: Shader


# The imported tail has two skinned layers. Preserve rest-space flame height
# once per instance and share the material setup with transparent UI previews.
static func apply_tail_flame(mesh: MeshInstance3D) -> void:
	if mesh.has_meta("tail_fire") or mesh.mesh == null:
		return
	if _tail_shader == null:
		_tail_shader = Shader.new()
		_tail_shader.code = preload("res://shaders/charizard_flame.gdshader").code.replace("blend_add", "blend_mix")
	mesh.set_meta("tail_fire", true)
	var mname := mesh.name.to_lower()
	var aabb := mesh.get_aabb()
	var flame_mat := ShaderMaterial.new()
	flame_mat.shader = _tail_shader
	flame_mat.set_shader_parameter("flame_y_min", aabb.position.y)
	flame_mat.set_shader_parameter("flame_y_max", aabb.end.y)
	var is_outer := mname in ["object_11", "object_4"] or aabb.size.x > 0.155
	if aabb.size.y > 0.001 and mesh.mesh.get_surface_count() == 1:
		flame_mat.set_shader_parameter("title_flame", true)
		# Preserve the original height across bone deformation; the shader
		# receives skinned positions, not the coordinates in the rest AABB.
		var surface_data := mesh.mesh.surface_get_arrays(0)
		var heights := PackedVector2Array()
		for point: Vector3 in surface_data[Mesh.ARRAY_VERTEX]:
			heights.append(Vector2(inverse_lerp(aabb.position.y, aabb.end.y, point.y), 0.0))
		surface_data[Mesh.ARRAY_TEX_UV2] = heights
		var flame_mesh := ArrayMesh.new()
		flame_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface_data, [], {},
			mesh.mesh.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		mesh.mesh = flame_mesh
	flame_mat.set_shader_parameter("is_outer", 1.0 if is_outer else 0.0)
	flame_mat.set_shader_parameter("intensity", 1.15)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for surface in mesh.mesh.get_surface_count():
		mesh.set_surface_override_material(surface, flame_mat)
