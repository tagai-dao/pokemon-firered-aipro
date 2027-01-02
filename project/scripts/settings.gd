extends Node




signal changed(key: String)

const TEXT_SPEEDS: = ["Slow", "Mid", "Fast", "Instant"]
const TEXT_CPS: = [25.0, 45.0, 90.0, 0.0]
const WINDOW_MODES: = ["Windowed", "Fullscreen"]


const QUALITY_NAMES: = ["Low", "High"]

const LOW_RENDER_SCALE: = 0.75


const LOW_MAX_RENDER_HEIGHT: = 720.0
const SOFTWARE_RENDER_HEIGHT := 270.0



const HIGH_MAX_RENDER_HEIGHT: = 1080.0
# Crossing 1.0 switches the WebGL renderer between integrated and separate
# tone mapping. That recompiles every visible shader, including the sky.
# Keep Auto on the same path at every load level and window size.
const WEB_AUTO_SCALE := 15.0 / 16.0


const RESOLUTION_NAMES: = ["Auto", "720p", "1080p", "1440p", "Native"]
const RESOLUTION_HEIGHTS: = [0.0, 720.0, 1080.0, 1440.0, 100000.0]



const BATTLE_SPEED_NAMES: = ["Slow", "Fast"]
const BATTLE_SPEED_MULT: = [0.8, 1.0]


const AI_DIFFICULTY_NAMES: = ["Easy", "Medium", "Hard"]
const AI_DIFFICULTY_MULT: = [1.6, 1.25, 1.0]

const ANALYTICS_MAX: = 2


const LEGACY_PATH: = "user://settings.cfg"

var path: = LEGACY_PATH

var legacy_path: = ""
var text_speed: = 1
var window_mode: = 0
var battle_tips: = true
var discord: = true

var first_mon: = false

var zoom_battle: = true
var quality: = 1
var resolution: = 0
var battle_speed: = 0
var ai_difficulty: = 1
var analytics: = 1





const MOBILE_MAX_PHYSICS_STEPS: = 2



const MOBILE_PHYSICS_HZ: = 30


var mobile_web := false
# A desktop renderer with expensive WebGL shader linking. Keep the desktop
# UI, input scheme and asset packs, including the user's graphics presets.
var compact_web := false
var software_web := false
var web_light_limit := 0


func _ready() -> void :
	mobile_web = OS.has_feature("web_ios") or (OS.has_feature("web") and (JavaScriptBridge.get_interface("window").aiproMobileGraphics == true))
	if OS.has_feature("web") and not mobile_web:
		var browser := JavaScriptBridge.get_interface("window")
		software_web = browser.aiproSoftwareRendering != null and browser.aiproSoftwareRendering() == true
	compact_web = OS.has_feature("web") and ProjectSettings.get_setting("aipro/compact_web", false)
	if compact_web:
		web_light_limit = int(ProjectSettings.get_setting_with_override("rendering/limits/opengl/max_renderable_lights"))
	if mobile_web:
		Engine.max_fps = 30
	if mobile_web or compact_web or OS.has_feature("mobile") or "--mobile-physics-cap" in OS.get_cmdline_user_args():
		Engine.max_physics_steps_per_frame = MOBILE_MAX_PHYSICS_STEPS
	if mobile_physics():
		Engine.physics_ticks_per_second = MOBILE_PHYSICS_HZ




		get_tree().physics_interpolation = true
		get_tree().root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	load_cfg()
	if "--zoom-battle" in OS.get_cmdline_user_args():
		zoom_battle = true
	apply_window_mode()

	get_tree().node_added.connect(_on_node_added)
	apply_quality.call_deferred()
	get_window().size_changed.connect(apply_render_scale)



# Change only the scene buffer after sustained load. Menus and text keep
# their original raster size. Respect fixed desktop resolution presets.
var _scene_factor := 1.0
var _slow_time := 0.0
var _fast_time := 0.0

func _process(delta: float) -> void:
	if not mobile_web and (not OS.has_feature("web") or resolution != 0):
		return
	if software_web and not is_high():
		return
	# A single new area, returning from the background or a battle speed
	# change is not evidence that the GPU cannot sustain the current scale.
	if Transitions.busy() or Engine.time_scale <= 0.0:
		return
	_update_scene_budget(delta / Engine.time_scale)


func _update_scene_budget(seconds: float) -> void:
	if seconds <= 0.0 or seconds > 0.25:
		return
	var slow := 0.046 if mobile_web else 0.029
	var fast := 0.037 if mobile_web else 0.019
	_slow_time = maxf(0.0, _slow_time + (seconds if seconds > slow else -seconds))
	_fast_time = maxf(0.0, _fast_time + (seconds if seconds < fast else -seconds * 4.0))
	if _slow_time >= 2.5 or _fast_time >= 12.0:
		var next := clampf(_scene_factor + (-0.12 if _slow_time >= 2.5 else 0.12), 0.76, 1.0)
		_slow_time = 0.0
		_fast_time = 0.0
		if not is_equal_approx(next, _scene_factor):
			_scene_factor = next
			apply_render_scale()


func render_scale(short_edge: float) -> float:
	var edge: = maxf(short_edge, 1.0)
	if mobile_web:
		# Only the 3D viewport is downsampled. Preserve the old scene pixel
		# budget independently of the sharper HUD and the phone orientation.
		var compact: bool = OS.has_feature("web") and (JavaScriptBridge.get_interface("window").aiproCompactScene != null and JavaScriptBridge.get_interface("window").aiproCompactScene() == true)
		var pixels := maxf(1.0, float(get_window().size.x) * get_window().size.y)
		return _scene_factor * minf(LOW_RENDER_SCALE, LOW_RENDER_SCALE * sqrt((320000.0 if compact else 650000.0) / pixels))
	if resolution > 0 and not OS.has_feature("mobile"):
		return minf(1.0, RESOLUTION_HEIGHTS[resolution] / edge)
	if is_high():
		var ceiling := WEB_AUTO_SCALE if OS.has_feature("web") else 1.0
		return _scene_factor * minf(ceiling, HIGH_MAX_RENDER_HEIGHT / edge)
	# The ordinary automatic budget is still several seconds per frame
	# under SwiftShader. Keep the HUD sharp and allow manual overrides.
	if software_web:
		return minf(LOW_RENDER_SCALE, SOFTWARE_RENDER_HEIGHT / edge)
	return _scene_factor * minf(LOW_RENDER_SCALE, LOW_MAX_RENDER_HEIGHT / edge)



func apply_render_scale() -> void :
	var vp: = get_viewport()
	if vp == null:
		return
	# Portrait menus scale up inside an expanded 1280-unit canvas. Rasterize
	# glyphs above the subpixel default without changing 3D render resolution.
	var window := get_window()
	var portrait := window.size.y > window.size.x and window.size.x < 1280
	window.oversampling_override = 1.25 if portrait else 0.0
	vp.scaling_3d_scale = render_scale(float(mini(get_window().size.x, get_window().size.y)))

	var fsr: = not mobile_web and vp.scaling_3d_scale < 1.0 and RenderingServer.get_current_rendering_method() == "forward_plus"
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if fsr else Viewport.SCALING_3D_MODE_BILINEAR




func display_summary() -> String:
	var output: = get_window().size
	var scale: = get_viewport().scaling_3d_scale
	var rendered: = Vector2i(maxi(1, roundi(output.x * scale)), maxi(1, roundi(output.y * scale)))
	var mode: = DisplayServer.window_get_mode()
	var upscaler := "Native rendering"
	if scale < 1.0:
		upscaler = "FSR upscale" if get_viewport().scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR else "Bilinear upscale"
	var fullscreen: = mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	return "3D: %d × %d · Output/UI: %d × %d\n%s · %s" % [rendered.x, rendered.y, output.x, output.y, 
		"Fullscreen" if fullscreen else "Windowed", upscaler]




func mobile_physics() -> bool:
	return mobile_web or compact_web or OS.has_feature("mobile") or "--physics-30" in OS.get_cmdline_user_args()


func _on_node_added(n: Node) -> void :
	if n is WorldEnvironment:
		# A preview or streamed room can close again in this same frame.
		_apply_env_node.call_deferred(n.get_instance_id())




func _apply_env_node(id: int) -> void :
	var n := instance_from_id(id) as WorldEnvironment
	if n != null and n.is_inside_tree() and not n.is_queued_for_deletion() and n.environment:
		# Transparent model previews use their own light rig, and cannot use SSR.
		if n.get_viewport().transparent_bg or n.has_meta("independent_lighting"):
			return
		apply_quality_env(n.environment)




func apply_quality_env(env: Environment) -> void :
	if env == null or not is_inside_tree():
		return
	SpikeLog.mark("apply_quality_env")
	var sun: = get_tree().get_first_node_in_group("sun")
	apply_quality_to(env, sun if sun != null else _sun_under(get_tree().root), _camera_attrs())



func text_cps() -> float:
	return TEXT_CPS[clampi(text_speed, 0, TEXT_CPS.size() - 1)]



func text_instant() -> bool:
	return text_cps() <= 0.0


func set_value(key: String, v) -> void :
	match key:
		"text_speed":
			text_speed = clampi(int(v), 0, TEXT_SPEEDS.size() - 1)
		"window_mode":
			window_mode = clampi(int(v), 0, WINDOW_MODES.size() - 1)
			apply_window_mode()
		"battle_tips":
			battle_tips = bool(v)
		"discord":
			discord = bool(v)
		"first_mon":
			first_mon = bool(v)
		"zoom_battle":
			zoom_battle = bool(v)
		"quality":
			quality = clampi(int(v), 0, QUALITY_NAMES.size() - 1)
			apply_quality()
		"resolution":
			_scene_factor = 1.0
			_slow_time = 0.0
			_fast_time = 0.0
			resolution = clampi(int(v), 0, RESOLUTION_NAMES.size() - 1)
			apply_render_scale()
		"battle_speed":
			battle_speed = clampi(int(v), 0, BATTLE_SPEED_MULT.size() - 1)
		"ai_difficulty":
			ai_difficulty = clampi(int(v), 0, AI_DIFFICULTY_MULT.size() - 1)
			apply_ai_difficulty()
		"analytics":
			analytics = clampi(int(v), 0, ANALYTICS_MAX)
		_:
			push_warning("[settings] unknown key '%s'" % key)
			return
	save_cfg()
	changed.emit(key)




func default_quality(is_mobile: = OS.has_feature("mobile")) -> int:
	return 0 if is_mobile or compact_web or software_web else 1





func _resolve_path() -> void :
	if path != LEGACY_PATH:
		return
	var shared: = SharedPaths.for_user_path(LEGACY_PATH)
	if shared == "":
		return
	legacy_path = LEGACY_PATH
	path = shared




func read_path() -> String:
	if FileAccess.file_exists(path):
		return path
	if legacy_path != "" and FileAccess.file_exists(legacy_path):
		return legacy_path
	return path



func load_cfg() -> void :
	text_speed = 1
	window_mode = 0
	battle_tips = true
	discord = true
	first_mon = false
	zoom_battle = true


	quality = default_quality()
	resolution = 0
	battle_speed = 0
	ai_difficulty = 1
	analytics = 1
	_resolve_path()
	var cfg: = ConfigFile.new()
	if cfg.load(read_path()) != OK:
		apply_ai_difficulty()
		return
	text_speed = clampi(int(cfg.get_value("options", "text_speed", 1)), 0, TEXT_SPEEDS.size() - 1)
	window_mode = clampi(int(cfg.get_value("options", "window_mode", 0)), 0, WINDOW_MODES.size() - 1)
	battle_tips = bool(cfg.get_value("options", "battle_tips", true))
	discord = bool(cfg.get_value("options", "discord", true))
	first_mon = bool(cfg.get_value("options", "first_mon", false))
	zoom_battle = bool(cfg.get_value("options", "zoom_battle", true))
	quality = clampi(int(cfg.get_value("options", "quality", quality)), 0, QUALITY_NAMES.size() - 1)
	resolution = clampi(int(cfg.get_value("options", "resolution", 0)), 0, RESOLUTION_NAMES.size() - 1)
	battle_speed = clampi(int(cfg.get_value("options", "battle_speed", 0)), 0, BATTLE_SPEED_MULT.size() - 1)
	ai_difficulty = clampi(int(cfg.get_value("options", "ai_difficulty", 1)), 0, AI_DIFFICULTY_MULT.size() - 1)
	apply_ai_difficulty()
	analytics = clampi(int(cfg.get_value("options", "analytics", 1)), 0, ANALYTICS_MAX)


func save_cfg() -> void :
	var cfg: = ConfigFile.new()
	cfg.set_value("options", "text_speed", text_speed)
	cfg.set_value("options", "window_mode", window_mode)
	cfg.set_value("options", "battle_tips", battle_tips)
	cfg.set_value("options", "discord", discord)
	cfg.set_value("options", "first_mon", first_mon)
	cfg.set_value("options", "zoom_battle", zoom_battle)
	cfg.set_value("options", "quality", quality)
	cfg.set_value("options", "resolution", resolution)
	cfg.set_value("options", "battle_speed", battle_speed)
	cfg.set_value("options", "ai_difficulty", ai_difficulty)
	cfg.set_value("options", "analytics", analytics)
	cfg.save(path)



func battle_speed_value() -> float:
	return BATTLE_SPEED_MULT[clampi(battle_speed, 0, BATTLE_SPEED_MULT.size() - 1)]


func apply_ai_difficulty() -> void :
	Combatant.ai_difficulty_mult = AI_DIFFICULTY_MULT[ai_difficulty]


func apply_window_mode() -> void :
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if window_mode == 1 else DisplayServer.WINDOW_MODE_WINDOWED)




func is_high() -> bool:
	return quality >= 1 and not mobile_web




func apply_quality_to(env: Environment, sun: Node = null, attrs: CameraAttributes = null) -> void :
	if env == null:
		return
	var high: = is_high()








	var method: = RenderingServer.get_current_rendering_method()
	var forward_plus: = method == "forward_plus"
	var rd: = method != "gl_compatibility"
	# The outdoor sky already supplies a fill light and the clock drives aerial fog.
	# Stacking the default 0.05 volumetric medium over it obscured the far shore.
	var outside := env.resource_path == "res://resources/look/overworld_env.tres"
	var atrium := env.resource_path == "res://resources/look/coast_room.tres"
	env.ssao_enabled = high and forward_plus
	if outside:
		env.ssao_radius = 0.62
		env.ssao_intensity = 1.6
		env.ssao_detail = 0.35
	env.ssil_enabled = high and forward_plus and not outside and not atrium


	env.ssr_enabled = high and forward_plus and not outside and not atrium
	if env.ssr_enabled:
		env.ssr_max_steps = 96
		env.ssr_fade_in = 0.1
		env.ssr_fade_out = 8.0
		env.ssr_depth_tolerance = 0.3
	env.glow_enabled = high and rd
	env.volumetric_fog_enabled = high and forward_plus and not outside and not atrium
















	env.adjustment_enabled = rd

	if sun is Light3D:
		var l: = sun as Light3D


		if not l.has_meta("q_shadow"):
			l.set_meta("q_shadow", l.shadow_enabled)
		l.shadow_enabled = bool(l.get_meta("q_shadow")) and high
	if sun is DirectionalLight3D:
		var d: = sun as DirectionalLight3D






		# A single WebGL shadow pass keeps nearby actor shadows without
		# resubmitting dense scenery for every cascade.
		if OS.has_feature("web") and high:
			d.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			d.directional_shadow_max_distance = 19.0
		elif atrium:
			d.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			d.directional_shadow_max_distance = 22.0
		elif outside:
			d.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			d.directional_shadow_split_1 = 0.32
			d.directional_shadow_max_distance = 29.0
		else:
			d.directional_shadow_max_distance = 24.0
		d.shadow_blur = 0.25
		d.light_angular_distance = 0.05
	if attrs is CameraAttributesPractical:
		var a: = attrs as CameraAttributesPractical


		a.dof_blur_far_enabled = false
		a.dof_blur_near_enabled = false
	if sun is DirectionalLight3D and not high:


		(sun as DirectionalLight3D).directional_shadow_max_distance = 14.0



func apply_quality() -> void :
	SpikeLog.mark("apply_quality")
	if is_inside_tree():
		var vp: = get_viewport()
		if vp:
			apply_render_scale()
			vp.msaa_3d = Viewport.MSAA_2X if is_high() else Viewport.MSAA_DISABLED



			if is_high():
				vp.positional_shadow_atlas_size = int(ProjectSettings.get_setting_with_override(
					"rendering/lights_and_shadows/positional_shadow/atlas_size"))
			else:
				vp.positional_shadow_atlas_size = 1024
		_walk(get_tree().root)


func _walk(n: Node) -> void :
	if n is WorldEnvironment and n.environment and not n.get_viewport().transparent_bg and not n.has_meta("independent_lighting"):
		apply_quality_to(n.environment, _sun_under(get_tree().root), _camera_attrs())
	for c in n.get_children():
		_walk(c)


func _sun_under(root: Node) -> Node:
	for n in root.find_children("*", "DirectionalLight3D", true, false):
		return n
	return null


func _camera_attrs() -> CameraAttributes:
	var cam: = get_tree().root.get_viewport().get_camera_3d() if get_tree() else null
	return cam.attributes if cam else null
