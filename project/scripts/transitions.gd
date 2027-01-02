extends Node



const CreatureDef: = preload("res://scripts/creature.gd")
const PkLoadingScript: = preload("res://scripts/ui/kit/pk_loading.gd")
const AsyncAssets: = preload("res://scripts/async_assets.gd")
const PokemonSprites: = preload("res://scripts/pokemon_sprites.gd")


const GROUND_LAYER: = 4


var pending_spawn: = ""

var pending_point: = Vector3.INF
var pending_facing: = 0

var _transitioning: = false
# Render the arrival with the actual field camera while the fade still
# covers it. Controls, encounters and story triggers stay locked as usual.
var preview_field := false
var terrain_focus := Vector3.INF
# Keep the shared shader resources alive across doors, without retaining
# textures, cameras or a reference to any particular map.
var _field_shaders: Array[Shader] = []
var _field_normal: StandardMaterial3D
var _field_wind: Material

var _fader: ColorRect
var _loading: Control


func _ready() -> void :
	P1Prof.boot()
	P1Prof.maybe_autodrive(self)
	_build_fader()



func busy() -> bool:
	return _transitioning


# Stream far-away scenery under the black fade. Rendering the whole town
# for the first time after placement compiles every new material in one frame.
func preview_terrain(at: Vector3) -> void:
	if OS.has_feature("web") and _transitioning and _fader.modulate.a >= 0.99:
		terrain_focus = at


func _build_fader() -> void :
	var layer: = CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	_fader = ColorRect.new()
	_fader.color = Color.BLACK
	_fader.modulate.a = 0.0
	_fader.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fader.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_fader)

	_loading = PkLoadingScript.new()
	_loading.name = "Loading"
	_fader.add_child(_loading)



func fade(to: float, secs: float) -> void :
	var tw: = create_tween()
	tw.tween_property(_fader, "modulate:a", to, secs)
	await tw.finished



func go_to(scene_path: String, spawn: String, force: = false, fade_time: = 0.3, reload_player := false) -> void :
	if (Game.is_busy() and not force) or not ResourceLoader.exists(scene_path):
		return

	var _p1_tag: String = scene_path.get_file().get_basename()
	var _p1_all: = Time.get_ticks_usec()
	P1Prof.note("go_to %s spawn=%s BEGIN" % [_p1_tag, spawn])
	_transitioning = true
	preview_field = false
	terrain_focus = Vector3.INF
	var browser := JavaScriptBridge.get_interface("window") if OS.has_feature("web") else null
	if browser and browser.aiproArrival != null:
		browser.aiproArrival(true)
	Game.moments_playing(false)
	if OS.has_feature("web") and not pending_point.is_finite():
		if scene_path == "res://scenes/world/overworld.tscn" and FileAccess.file_exists("res://data/world.json"):
			var atlas = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
			if atlas is Dictionary:
				for zone in atlas.zones:
					if zone.spawns.has(spawn):
						WebRegion.request_destination("zone-" + str(zone.id))
						break
		elif scene_path.begins_with("res://scenes/interiors/"):
			WebRegion.request_destination("town-" + scene_path.trim_prefix("res://scenes/interiors/").get_slice("/", 0))
	var p: = Game.get_player()
	if p:
		p.controls_enabled = false
	var ride_slot: int = p.riding_slot() if p != null and p.has_method("riding_slot") else -1
	while not Game._sending.is_empty():
		await get_tree().process_frame
	var out_idx: Array = []
	var out_nodes: Array = []
	for i in Game.companions.keys():
		if Game.is_out(i):
			out_idx.append(i)
			out_nodes.append(Game.companions[i])
	var entering_world := OS.has_feature("web") and scene_path == "res://scenes/world/overworld.tscn" and not _same_scene(scene_path) and fade_time > 0.0
	if entering_world:
		# Draw together with the fade, before the single-threaded web scene load.
		_loading.begin()
		_loading.visible = true
	if fade_time > 0.0:
		var _p1_fade: = Time.get_ticks_usec()
		await fade(1.0, fade_time)
		P1Prof.span("go_to %s fade-out" % _p1_tag, Time.get_ticks_usec() - _p1_fade)
		if entering_world:
			await RenderingServer.frame_post_draw
		else:
			_loading.begin()


	if ride_slot >= 0 and p != null and p.has_method("stow_mount"):
		p.stow_mount()
	Game.companions.clear()
	Game._sending.clear()
	pending_spawn = spawn





	if not reload_player and _same_scene(scene_path) and (not pending_point.is_finite() or (Settings.mobile_web and get_tree().current_scene.has_method("prepare_arrival_async"))):
		P1Prof.note("go_to %s same scene: keep instance" % _p1_tag)
		for c in out_nodes:
			if is_instance_valid(c):
				c.queue_free()
	else:
		if Settings.mobile_web and get_tree().current_scene != null:
			# Free the outgoing map before loading and prewarming the next one.
			get_tree().unload_current_scene()
			await get_tree().process_frame
			preload("res://scripts/world/props.gd").release_scene_cache()
			preload("res://scripts/pokemon_sprites.gd").release_scene_cache()
			preload("res://scripts/interiors/interior_rooms.gd").release_scene_cache()
		var _p1_load: = Time.get_ticks_usec()
		if _fader.modulate.a >= 0.99:
			await _unload_current()
		await _change_scene(scene_path)
		Prewarm.release()
		P1Prof.span("go_to %s change_scene" % _p1_tag, Time.get_ticks_usec() - _p1_load)
		var _p1_prev: = Time.get_ticks_usec()
		await get_tree().process_frame
		P1Prof.span("go_to %s frame1 after change (scene swap + _ready)" % _p1_tag, Time.get_ticks_usec() - _p1_prev)
		for _i in 30:
			if get_tree().current_scene and get_tree().current_scene.scene_file_path == scene_path:
				break
			_p1_prev = Time.get_ticks_usec()
			await get_tree().process_frame
			var _p1_dt: = Time.get_ticks_usec() - _p1_prev
			if _p1_dt > 4000:
				P1Prof.span("go_to %s frame after change" % _p1_tag, _p1_dt)
		P1Prof.span("go_to %s scene-in-tree" % _p1_tag, Time.get_ticks_usec() - _p1_load)
	P1Prof.flush_acc(_p1_tag)
	await get_tree().process_frame

	var _p1_prep: = Time.get_ticks_usec()
	var streamer: = get_tree().get_first_node_in_group("zone_streamer")
	# Coordinate arrivals also skip the streamer's deferred boot while busy.
	# Let it load the zone at pending_point before placing the trainer.
	if streamer:
		_loading.stage(0.5)
		pending_spawn = await streamer.prepare(pending_spawn, _loading.stage)
		terrain_focus = Vector3.INF
	P1Prof.span("go_to %s streamer.prepare" % _p1_tag, Time.get_ticks_usec() - _p1_prep)
	var warm_field := entering_world and streamer != null and _field_shaders.is_empty()
	if not warm_field:
		_loading.stage(1.0)


	var cs: = get_tree().current_scene
	if cs and cs.has_method("prepare_arrival"):
		await cs.prepare_arrival_async(pending_spawn, pending_point)
	var _p1_place: = Time.get_ticks_usec()
	p = Game.get_player()
	if p:
		p.controls_enabled = false
		preview_field = OS.has_feature("web") and streamer != null and fade_time > 0.0
		place_player(p)
		snap_arrival_hooks()
		for i in out_idx:
			respawn_companion(i, p)


		if ride_slot >= 0 and is_instance_valid(Game.companions.get(ride_slot)):
			var at: Vector3 = p.global_position
			var row: int = p.row
			if p.mount_up(ride_slot):
				p.global_position = at
				p.row = row
				p.reset_physics_interpolation()
		Game.respawn_friends(p)
		Game.clear_route_event()
		Game.maybe_spawn_route_event(p)
	P1Prof.span("go_to %s place_player+companions" % _p1_tag, Time.get_ticks_usec() - _p1_place)


	await _warm_black(fade_time > 0.0)
	if warm_field:
		await _warm_field_shaders()
		_loading.stage(1.0)
	await _loading_hold()
	if fade_time > 0.0:
		var _p1_fin: = Time.get_ticks_usec()
		await fade(0.0, fade_time)
		P1Prof.span("go_to %s fade-in" % _p1_tag, Time.get_ticks_usec() - _p1_fin)
	_loading.end()
	if is_instance_valid(p):
		Game.moments_playing(true)
	if browser and browser.aiproArrival != null:
		browser.aiproArrival(false)
	if p and not Game.cutscene:
		p.controls_enabled = true
	preview_field = false
	_transitioning = false
	P1Prof.span("go_to %s TOTAL (fades included)" % _p1_tag, Time.get_ticks_usec() - _p1_all)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		P1Prof.span("go_to %s first frame DRAWN" % _p1_tag, Time.get_ticks_usec() - _p1_all)
	P1Prof.snapshot("go_to %s end" % _p1_tag)
	SaveGame.autosave()




func _same_scene(scene_path: String) -> bool:
	var cs: = get_tree().current_scene
	return cs != null and cs.scene_file_path == scene_path






func _unload_current() -> void :
	var old: = get_tree().current_scene
	if old != null:
		old.queue_free()
		while is_instance_valid(old):
			await get_tree().process_frame
	await AsyncAssets.release_abandoned()
	for _i in 2:
		await get_tree().process_frame
	var sprites: = PokemonSprites.trim(PokemonSprites.party_keys(Game.party))
	print("[transitions] freed %d cached models/materials, %d species sprites" % [preload("res://scripts/world/props.gd").trim_unused(), sprites])





func _change_scene(scene_path: String) -> void :
	# Direct interior entries bypass the room streamer's dependency loading.
	if scene_path.begins_with("res://scenes/interiors/"):
		var town := "town-" + scene_path.trim_prefix("res://scenes/interiors/").get_slice("/", 0)
		if WebRegion.available(town):
			await WebRegion.ensure(town)
	var _code := await AsyncAssets.prime_scene_scripts(scene_path)
	if ResourceLoader.load_threaded_request(scene_path) != OK:
		get_tree().change_scene_to_file(scene_path)
		return
	var prog: Array = []
	while true:
		var st: = ResourceLoader.load_threaded_get_status(scene_path, prog)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			break
		if st != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			get_tree().change_scene_to_file(scene_path)
			return
		if not prog.is_empty():
			_loading.stage(float(prog[0]) * 0.5)
		await get_tree().process_frame
	var packed: PackedScene = ResourceLoader.load_threaded_get(scene_path)
	if packed == null:
		get_tree().change_scene_to_file(scene_path)
		return
	await preload("res://scripts/interiors/interior_rooms.gd").prepare_scene(packed, pending_spawn, pending_point)
	await Encounters.prepare_scene(packed)
	get_tree().change_scene_to_packed(packed)









func _warm_black(hold: bool) -> void :
	if not hold or DisplayServer.get_name() == "headless":
		return
	var _p1: = Time.get_ticks_usec()
	await RenderingServer.frame_post_draw
	P1Prof.span("go_to warm 1 frame", Time.get_ticks_usec() - _p1)


# The nearest-filtered wild mark, the linear-filtered condition badge and
# its text each need a separate WebGL program, even with the same texture.
# One tiny draw per frame primes Godot's billboard variants before play.
func _warm_field_marks(camera: Camera3D) -> void:
	var texture := ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RGBA8))
	for filter in [BaseMaterial3D.TEXTURE_FILTER_NEAREST, BaseMaterial3D.TEXTURE_FILTER_LINEAR]:
		if not is_instance_valid(camera) or _fader.modulate.a < 0.99:
			return
		var sprite := Sprite3D.new()
		sprite.texture = texture
		sprite.texture_filter = filter
		sprite.pixel_size = 0.0001
		sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sprite.no_depth_test = true
		sprite.position.z = -0.5
		camera.add_child(sprite)
		await RenderingServer.frame_post_draw
		if is_instance_valid(sprite):
			sprite.free()
	if not is_instance_valid(camera) or _fader.modulate.a < 0.99:
		return
	var label := Label3D.new()
	label.text = "!"
	label.pixel_size = 0.0001
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position.z = -0.5
	camera.add_child(label)
	await RenderingServer.frame_post_draw
	if is_instance_valid(label):
		label.free()


# WebGL compiles these programs synchronously the first time a town comes
# into view. A tiny surface in the actual field camera uses the same fog,
# lighting and 3D scaling as play. Draw it only under a fully opaque fade.
func _warm_field_shaders() -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera or _fader.modulate.a < 0.99:
		return
	var started := Time.get_ticks_usec()
	var surface := MeshInstance3D.new()
	surface.mesh = QuadMesh.new()
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	surface.position.z = -1.0
	surface.scale = Vector3.ONE * 0.01
	camera.add_child(surface)
	# Normal-mapped town props otherwise compile a new WebGL program in
	# the same frame that the adjoining town builds its first colliders.
	_field_normal = StandardMaterial3D.new()
	_field_normal.cull_mode = BaseMaterial3D.CULL_DISABLED
	_field_normal.normal_enabled = true
	surface.material_override = _field_normal
	await RenderingServer.frame_post_draw
	await _warm_field_marks(camera)
	var scene := get_tree().current_scene
	var wind := scene.get_node_or_null("WindStreaks") if scene else null
	if wind and wind.has_method("streak_material") and is_instance_valid(surface) and _fader.modulate.a >= 0.99:
		_field_wind = wind.streak_material()
		surface.material_override = _field_wind
		await RenderingServer.frame_post_draw
	var names := ["cliff_earth", "garden_stone", "paving", "water",
			"prop_stylize", "garden_water", "sprite_water_foam", "hgss_foliage"]
	for i in names.size():
		if not is_instance_valid(surface) or _fader.modulate.a < 0.99:
			break
		var shader := load("res://shaders/%s.gdshader" % names[i]) as Shader
		if not shader:
			continue
		_field_shaders.append(shader)
		var material := ShaderMaterial.new()
		material.shader = shader
		surface.material_override = material
		_loading.stage(0.98 + 0.02 * i / names.size())
		await RenderingServer.frame_post_draw
	if is_instance_valid(surface):
		surface.free()
	P1Prof.span("go_to first field shaders", Time.get_ticks_usec() - started)




func _loading_hold() -> float:
	if not _loading.active():
		return 0.0
	var need: float = PkLoadingScript.SHOW_AFTER + PkLoadingScript.MIN_VISIBLE
	while _loading.active() and _loading.visible and _loading.held() < need:
		await get_tree().process_frame
	return _loading.held()








func snap_arrival_hooks() -> void :
	var scene: = get_tree().current_scene
	if scene:


		if scene.has_method("sync_rooms"):
			scene.sync_rooms()
		for n in scene.find_children("*", "WorldEnvironment", true, false):
			if n.has_method("snap"):
				n.snap()
	var cues: = get_node_or_null("/root/Audio/AudioCues")
	if cues and cues.has_method("snap_interior"):
		cues.snap_interior()






func go_to_at(scene_path: String, pos: Vector3, facing: = 0) -> void :
	if not ResourceLoader.exists(scene_path):
		return
	pending_point = pos
	pending_facing = facing
	await go_to(scene_path, "", true, 0.0)




func ground_y(pos: Vector3, fallback: = 0.0) -> float:
	var vp: = get_viewport()
	if vp == null or vp.world_3d == null:
		return fallback
	var q: = PhysicsRayQueryParameters3D.create(Vector3(pos.x, pos.y + 30.0, pos.z), Vector3(pos.x, pos.y - 30.0, pos.z), GROUND_LAYER)
	q.collide_with_areas = false
	var hit: = vp.world_3d.direct_space_state.intersect_ray(q)
	return hit.position.y if not hit.is_empty() else fallback



func ground_xz(x: float, z: float) -> float:
	return ground_y(Vector3(x, 0.0, z), 0.0)





var _water_cache: Array = []
var _water_frame: = -1


func invalidate_water_sources() -> void :
	_water_frame = -1
	_bank_frame = -1
	_level_frame = -1

func water_rects() -> Array:
	var frame: = Engine.get_physics_frames()
	if frame == _water_frame:
		return _water_cache
	_water_frame = frame
	var out: Array = []



	for src in get_tree().get_nodes_in_group("water_source"):
		if src.has_method("water_rects"):
			for r in src.water_rects():
				out.append(r)
	var streamer: = get_tree().get_first_node_in_group("zone_streamer")
	if streamer == null:
		_water_cache = out
		return out
	for id in streamer.loaded:
		var zn: Node = streamer.loaded[id]
		var w: Node = zn.get_node_or_null("World") if is_instance_valid(zn) else null
		if w == null or not w.data:
			continue
		for wt in w.data.get("water", []):
			var r: Array = wt.rect
			out.append(Rect2(r[0], r[1], r[2], r[3]))
	_water_cache = out
	return out





var _bank_cache: Array = []
var _bank_frame: = -1


var _zone_banks: = {}

func water_banks() -> Array:
	var frame: = Engine.get_physics_frames()
	if frame == _bank_frame:
		return _bank_cache
	_bank_frame = frame
	var out: Array = []
	for src in get_tree().get_nodes_in_group("water_source"):
		if src.has_method("water_banks"):
			for b in src.water_banks():
				out.append(b)

	var live: = {}
	var streamer: = get_tree().get_first_node_in_group("zone_streamer")
	if streamer != null:
		for id in streamer.loaded:
			var zn: Node = streamer.loaded[id]
			var w: Node = zn.get_node_or_null("World") if is_instance_valid(zn) else null
			if w == null or not w.data:
				continue
			var key: = w.get_instance_id()
			if not _zone_banks.has(key):
				var strips: Array = []
				for body in Water.bodies(w.data.get("water", []), str(w.data.get("id", ""))):
					strips.append_array(Water.body_strips(body))
				_zone_banks[key] = strips
			live[key] = _zone_banks[key]
			out.append_array(_zone_banks[key])
	_zone_banks = live
	_bank_cache = out
	return out




var _level_cache: Array = []
var _level_frame: = -1

func water_levels() -> Array:
	var frame: = Engine.get_physics_frames()
	if frame == _level_frame:
		return _level_cache
	_level_frame = frame
	var out: Array = []
	for src in get_tree().get_nodes_in_group("water_source"):
		if src.has_method("water_levels"):
			out.append_array(src.water_levels())
	var streamer: = get_tree().get_first_node_in_group("zone_streamer")
	if streamer != null:
		for id in streamer.loaded:
			var zn: Node = streamer.loaded[id]
			var w: Node = zn.get_node_or_null("World") if is_instance_valid(zn) else null
			if w == null or not w.data:
				continue
			for wt in w.data.get("water", []):
				if not wt.has("level"):
					continue
				var r: Array = wt.rect
				out.append({"rect": Rect2(r[0], r[1], r[2], r[3]), "level": float(wt.level)})
	_level_cache = out
	return out






func water_level_of(r: Rect2, fallback: = 0.04) -> float:
	var levels: = water_levels()
	var centre: = r.get_center()
	var best: = fallback
	var best_area: = 0.0
	for e in levels:
		var er: Rect2 = e.rect
		if er == r or (er.position.is_equal_approx(r.position) and er.size.is_equal_approx(r.size)):
			return float(e.level)
		var overlap: = er.intersection(r)
		var area: = maxf(overlap.size.x, 0.0) * maxf(overlap.size.y, 0.0)
		if area > best_area:
			best_area = area
			best = float(e.level)
		elif area == best_area and area == 0.0 and er.has_point(centre):
			best = float(e.level)
	return best



func in_levelled_water(x: float, z: float) -> bool:
	var p: = Vector2(x, z)
	for e in water_levels():
		if (e.rect as Rect2).has_point(p):
			return true
	return false



func has_levelled_water() -> bool:
	return not water_levels().is_empty()






const WATER_CELL: = 4.0
var _water_cells: = {}
var _cells_src: Array = []
var _cells_hash: = 0
var _cells_ready: = false


func _in_water_cell(rects: Array, x: float, z: float) -> bool:


	if not _cells_ready or not is_same(rects, _cells_src):
		_cells_src = rects
		var h: = hash(rects)
		if not _cells_ready or h != _cells_hash:
			_cells_ready = true
			_cells_hash = h
			_water_cells = {}
			for item in rects:
				var r: Rect2 = item
				for cx in range(floori(r.position.x / WATER_CELL), floori(r.end.x / WATER_CELL) + 1):
					for cz in range(floori(r.position.y / WATER_CELL), floori(r.end.y / WATER_CELL) + 1):
						_water_cells[Vector2i(cx, cz)] = true
	return _water_cells.has(Vector2i(floori(x / WATER_CELL), floori(z / WATER_CELL)))


func surface_at(x: float, z: float) -> int:
	if not _in_water_cell(water_rects(), x, z):
		return Water.Surface.GROUND

	for b in bridge_rects():
		if (b as Rect2).has_point(Vector2(x, z)):
			return Water.Surface.GROUND
	return Water.surface(water_rects(), x, z, water_banks())



var _bridge_cache: Array = []
var _bridge_frame: = -1

func bridge_rects() -> Array:
	var frame: = Engine.get_physics_frames()
	if frame == _bridge_frame:
		return _bridge_cache
	_bridge_frame = frame
	var out: Array = []
	for src in get_tree().get_nodes_in_group("water_source"):
		if src.has_method("bridge_rects"):
			out.append_array(src.bridge_rects())
	var streamer: = get_tree().get_first_node_in_group("zone_streamer")
	if streamer != null:
		for id in streamer.loaded:
			var zn: Node = streamer.loaded[id]
			var w: Node = zn.get_node_or_null("World") if is_instance_valid(zn) else null
			if w == null or not w.data:
				continue
			for b in w.data.get("bridges", []):
				var r: Array = b.get("rect", [])
				if r.size() >= 4:
					out.append(Rect2(r[0], r[1], r[2], r[3]))
	_bridge_cache = out
	return out


func place_player(p: Node3D) -> void :
	if pending_point.is_finite():
		p.global_position = pending_point
		p.row = pending_facing
		p.sprite.frame = p.row * 3
		pending_point = Vector3.INF
		pending_spawn = ""
		reset_interp(p)
		var cam0: = Game.get_camera_rig()
		if cam0:
			cam0.snap()
		return
	for sp in get_tree().get_nodes_in_group("spawn_point"):
		if sp.name == pending_spawn:
			p.global_position = sp.global_position
			p.row = sp.facing
			p.sprite.frame = p.row * 3
			break
	pending_spawn = ""
	reset_interp(p)
	var cam: = Game.get_camera_rig()
	if cam:
		cam.snap()




static func reset_interp(n) -> void :
	if n is Node3D:
		n.reset_physics_interpolation()


func respawn_companion(i: int, p: Node3D) -> void :
	if Game.party[i].hp <= 0:
		return
	var a: = randf() * TAU
	var c: = Encounters.spawn_mon(Game.party[i], p.get_parent(), p.global_position + Vector3(cos(a), 0, sin(a)) * 1.2, false)
	c.mode = CreatureDef.Mode.FOLLOW
	c.follow_slot = i
	Game.companions[i] = c
	c.add_to_group("companion")
	Game.party_changed.emit()
