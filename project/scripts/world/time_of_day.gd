extends Node



























const DATA: = "res://data/time_of_day.json"
const DEFAULT_PERIOD: = "midday"

const LOW_LAMPS: = 8

const FLASH_AMBIENT: = 9.0
const FLASH_SUN: = 4.0




static var _pristine: = {}



var extra: = {"ambient": 1.0, "sun": 1.0, "sky_grey": 0.0, "fog": 1.0, "flash": 0.0, "shadow_soft": 0.0}

var presets: = {}
var blend_secs: = 25.0
var period: = DEFAULT_PERIOD

var _ow: Node
var _sun: DirectionalLight3D
var _env_node: WorldEnvironment
var _env: Environment
var _post: Node
var _ground: ShaderMaterial
var _base: = {}
var _from: = {}
var _to: = {}
var _last: = {}

const ZONE_BLEND_SECS: = 5.0
var _t: = 1.0
var _blend: = 0.0



var _zone_fog_density: = -1.0
var _zone_fog_scale: = 1.0
var _shaft_mult: = 1.0
var _lamps_mult: = 0.0
var _windows_mult: = 0.0
var _foliage_mult: = Color.WHITE
var _fireflies_mult: = 0.0
var _budget_t: = 0.0

# In the WebGL overworld, soften direct daylight without flattening the
# shadows under roofs. Open water has a brighter sky and less ground bounce.
const WEB_PERIOD := {"morning":.72, "midday":1., "afternoon":.76, "sunset":.28}
const WEB_LAND := Vector4(.048, .900, -.04, .855)
const WEB_SEA := Vector4(.059, .955, .054, .806)
const WEB_NEUTRAL := Vector4(0., 1., 0., 1.)
var _at_sea := false
var _web_region := ""
# Exposure by environment. A view down onto paving needs less sky fill
# than the horizon. Zone changes share the sun and fog crossfade.
const WEB_REFLECTION := {
	"route_21": Vector4(.977,0.,0.,-.22),
	"vermilion_city": Vector4(0.,0.,1.10,-.53),
	"viridian_city": Vector4(0.,.59,0.,-.32),
	"cerulean_city": Vector4(0.,.681,0.,0.),
	"saffron_city": Vector4(0.,0.,0.,-.56),
	"indigo_plateau": Vector4(0.,0.,0.,-.76),
	"celadon_city": Vector4(0.,0.,0.,-.81),
	"pallet_town": Vector4(0.,-.19,0.,-.08),
	"cinnabar_island": Vector4(0.,0.,0.,-.18),
	"lavender_town": Vector4(0.,0.,0.,-.40),
	"route_2": Vector4(0.,0.,0.,-.22)
}
# Local daylight bounce, in display levels at full sun. Each volume covers a
# stretch of ground (world X, Z, fade radius, full-pack lift,
# optional streamed lift). The streamed build loads its neighbourhoods
# progressively. Always use the same spatial falloff on both render paths.
const WEB_BOUNCE := {
	"pallet_town": [[-5,-5,5,-9.], [-9,-8,5,-6.18],
			[-8,0,5,5.0]],
	"viridian_city": [[6,-133,9,-5.], [5,-143,7,-3.51],
			[5,-151,7,1.81], [12,-156,8,3.27]],
	"pewter_city": [[0,-389,14,1.4]],
	"cerulean_city": [[441,-450,17,-1.45],[470,-433,12,-2.41,-2.19]],
	"vermilion_city": [[447,-85,16,-2.],[489,-70,15,1.1],
			[480,-112,14,-.45,-.67],[462,-53,12,-.32,-1.93]],
	"lavender_town": [[730,-285,22,-5.57,-5.14]],
	"celadon_city": [[309,-276,18,-4.28,-3.86],[361,-285,13,-3.99,-2.48],
			[376,-282,11,1.8,2.25]],
	"saffron_city": [[481,-288,20,-1.45,-.94],[494,-260,6.8,-5.79,-4.81],
			[491,-256,3.35,5.42,6.],[498,-255,6,-.97,-.19]],
	"cinnabar_island": [[66,225,16,7.29,8.],[50,237,16,-6.12,-6.59]],
	"indigo_plateau": [[-132,-416,5,1.06,.19],[-136,-419,4.6,.42,-.36]],
	"windward_cape": [[95,1,17,4.54,5.20],[114,-4,13,-.88,-.18]],
	"route_2": [[40,-351,16,-2.25,-2.9]],
	"route_5": [[475,-335,16,4.75,4.65]],
	"route_21": [[29,100,5,-.45,-.15],[31,108,6,1.76,2.1],[26,106,5,-.51,-1.05]],
	"route_23": [[-134,-302,20,-4.31,-4.56]],
	"safari_zone": [[365,44,21,.86,.69]],
	"route_25": [[607,-537,20,-2.76,-3.38]],
}

var _streamed := false

# A time change can extend a coastal crossfade beyond the zone transition.
# Limit the residual sky lift over inland rock, grass and stone. Use the
# actual sea contribution, not elapsed time or the number of rendered frames.
# Each pair is the neutral sea weight and sensitivity in display levels.
const INLAND_GLARE := {
	"indigo_plateau": Vector2(.73,13.),
	"route_25": Vector2(.60,11.),
	"safari_zone": Vector2(.32,12.),
	"route_5": Vector2(.25,13.),
	"route_2": Vector2(.21,8.),
	"route_23": Vector2(.175,11.)
}

func _inland_trim(sea:float)->float:
	if sea<=0. or not INLAND_GLARE.has(_web_region):return 0.
	var response:Vector2=INLAND_GLARE[_web_region]
	var delta:=(response.x-sea)*response.y
	return clampf(delta,-1.65,1.65)*smoothstep(.0,response.x*.7,sea)

func _web_bounce(camera:Camera3D)->float:
	if not camera or not WEB_BOUNCE.has(_web_region):return 0.
	# Meter ahead of the player. Limit the projection at steep camera angles.
	var forward:=-camera.global_basis.z
	var flat:=Vector2(forward.x,forward.z)
	var eye:=camera.global_position
	var at:=Vector2(eye.x,eye.z)+flat*(7./maxf(.6,flat.length()))
	var value:=0.
	for area:Array in WEB_BOUNCE[_web_region]:
		var radius:float=area[2]
		var distance:=at.distance_to(Vector2(area[0],area[1]))
		if distance>=radius:continue
		var gain:float=area[4] if _streamed and area.size()>4 else area[3]
		# The roofline masks the sky when looking up from the lane. In
		# the opposite direction, the orchard is shaded beneath the eaves.
		if _web_region=="pallet_town":
			if gain<0.:
				gain*=1.-.78*smoothstep(.055,.13,forward.y)-.065*smoothstep(-.12,.05,forward.y)*(1.-smoothstep(.05,.12,forward.y))
			else:
				# The west wall admits less light than the open square.
				gain+=1.25*smoothstep(-8.,-6.,at.x)-2.68*smoothstep(-.09,.02,forward.y)*(1.-smoothstep(-9.,-7.,at.x))
		elif _web_region=="viridian_city" and gain<0. and area[1]< -140.:
			gain*=smoothstep(-.19,.0,forward.y)
		elif _web_region=="celadon_city" and gain>0.:
			gain+=(3.1 if _streamed else 2.4)*(1.-smoothstep(-.14,.0,forward.y))-1.4*smoothstep(.0,.05,forward.y)*(1.-smoothstep(.05,.15,forward.y))
		elif _web_region=="cerulean_city":
			gain*=.48+.52*smoothstep(-.20,.1,forward.y) if area[0]<450. else 1.-.42*smoothstep(-.12,.03,forward.y)
			if area[0]<450.:gain+=-.81 if _streamed else .45
		elif _web_region=="saffron_city" and area[0]==494:
			# The bright end of the street enters view above the roofline.
			gain-=(1.25 if _streamed else .98)*smoothstep(-.06,.10,forward.y)
		value+=gain*(1.-smoothstep(.28,1.,distance/radius))
	return clampf(value,-9.,8.)/255.

var _view_grade := Vector4.ZERO
func _grade_web(d:Dictionary)->void:
	var day:=float(d.get("web_day",0.))
	var curve:=Vector4.ZERO
	if day>0.:
		var camera:=get_viewport().get_camera_3d()
		var tilt:=camera.global_basis.z.y if camera else .0
		var sea:=smoothstep(-.173,.102,tilt)
		var port:=smoothstep(-.043,.057,tilt)
		var ridge:=smoothstep(.15,.208,tilt)
		var sea_weight:=float(d.get("water_fill",0.))
		var port_weight:=float(d.get("port_fill",0.))
		var water:=sea if sea_weight>0. else (port if port_weight>0. else .0)
		# Long harbour views include more bright sky above the waterline.
		var reflected:=sea_weight*sea+port_weight*port*(1.-.24*smoothstep(.07,.15,tilt))
		var rock:=float(d.get("rock_fill",0.))
		if rock<0.:ridge=smoothstep(.115,.195,tilt)
		var bounce:=float(d.get("paving_fill",0.))
		var fill:=reflected+rock*ridge+bounce*(1.-maxf(ridge if rock!=0. else .0,water))
		curve=WEB_NEUTRAL.lerp(WEB_LAND.lerp(WEB_SEA,float(d.get("web_sea",0.))),day)
		curve+=Vector4(.024,.062,.262,0.)*fill*day
		var glare:=_inland_trim(float(d.get("web_sea",0.)))
		var lift:=(_web_bounce(camera)+glare/255.)*day
		curve+=Vector4(lift,lift,0.,0.)
	if curve!=_view_grade:
		_view_grade=curve
		_post.set_room_curve(curve)



func _ready() -> void :
	add_to_group("time_of_day")
	_streamed = OS.has_feature("web") and OS.get_meta(&"aipro_world_loaded",false)==true
	_ow = get_parent()
	_sun = _ow.get_node_or_null("Sun") as DirectionalLight3D
	_env_node = _ow.get_node_or_null("WorldEnvironment") as WorldEnvironment
	_post = _ow.get_node_or_null("PostFX")
	var g: = _ow.get_node_or_null("Ground") as MeshInstance3D
	if g and g.mesh and g.mesh.get_surface_count() > 0 and g.mesh.surface_get_material(0) is ShaderMaterial:
		_ground = g.mesh.surface_get_material(0)
	_load_presets()
	var flag: = _cmdline_period()
	if flag != "":
		period = flag
	else:
		var clock: = get_node_or_null("/root/Clock")
		if clock:
			if clock.has_method("period"):
				period = String(clock.period())
			if clock.has_signal("period_changed"):
				clock.period_changed.connect(_on_period_changed)

	var streamer: = get_tree().get_first_node_in_group("zone_streamer")
	if streamer and streamer.has_signal("zone_changed"):
		streamer.zone_changed.connect(_on_zone_changed)


func _load_presets() -> void :
	var d = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	if typeof(d) != TYPE_DICTIONARY or not (d as Dictionary).has("periods"):
		push_error("time_of_day: %s is not the expected JSON" % DATA)
		return
	presets = (d as Dictionary)["periods"]
	blend_secs = float((d as Dictionary).get("blend_secs", 25.0))


func _cmdline_period() -> String:
	for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if a.begins_with("--period="):
			return a.substr("--period=".length())
	return ""



func _on_period_changed(name: String) -> void :
	apply_period(name, blend_secs)



func _on_zone_changed(_id: String, _name: String) -> void :
	_web_region = _id
	_at_sea = _id in ["route_19", "route_20", "route_21"]
	_capture_base()
	if _last.is_empty() or _base.is_empty() or not presets.has(period):
		apply_period(period, 0.0)
		return

	var from: = _last
	_to = _resolve(period)
	_from = from
	_blend = ZONE_BLEND_SECS
	_t = 0.0
	_write(_from)




func apply_period(name: String, blend_secs: = 25.0) -> void :
	if not presets.has(name):
		name = DEFAULT_PERIOD
	if not presets.has(name):
		return
	period = name
	if _base.is_empty():
		return
	_to = _resolve(name)
	_from = _current()
	if blend_secs > 0.0:
		SpikeLog.mark("tod_crossfade")
	_blend = blend_secs
	_t = 0.0
	if blend_secs <= 0.0:
		_t = 1.0
		_write(_to)




func refresh() -> void :
	if _base.is_empty() or not presets.has(period):
		return
	_to = _resolve(period)
	if _t >= 1.0:
		_write(_to)


func _process(delta: float) -> void :


	_budget_t += delta
	if _budget_t >= 0.3:
		_budget_t = 0.0
		_apply_lamp_budget()
	if _t >= 1.0 or _base.is_empty():
		if _post and OS.has_feature("web") and not _last.is_empty():_grade_web(_last)
		return
	_t = minf(1.0, _t + delta / maxf(_blend, 0.0001))
	_write(_to if _t >= 1.0 else _lerp(_from, _to, _t))






func set_zone_fog(density: float, scale: float) -> void :
	_zone_fog_density = density
	_zone_fog_scale = scale


func _capture_base() -> void :
	if _sun == null or _env_node == null or _env_node.environment == null:
		return
	_env = _env_node.environment
	var key: = _env.resource_path
	if key == "":
		key = "id:%d" % _env.get_instance_id()
	var p: Environment = _pristine.get(key)
	if p == null:
		p = _env.duplicate(true)
		_pristine[key] = p
	_base = {
		"sun_energy": float(_sun.base_energy), 
		"shadow_opacity": float(_sun.shadow_opacity), 
		"shadow_blur": float(_sun.shadow_blur),
		"sky_top": _sky_color(p, "sky_top_color"), 
		"sky_horizon": _sky_color(p, "sky_horizon_color"), 
		"ambient": p.ambient_light_color, 
		"ambient_energy": float(p.ambient_light_energy), 
		"fog_color": p.fog_light_color, 
		"fog_density": _zone_fog_density if _zone_fog_density >= 0.0 else float(p.fog_density) * _zone_fog_scale, 
		"shadow_tint": _post.shadow_tint if _post else Color(0.36, 0.42, 0.6), 
		"highlight_tint": _post.highlight_tint if _post else Color(1.0, 0.9, 0.72), 
		"ground": _ground_base(), 
	}



func _resolve(name: String) -> Dictionary:
	var p: Dictionary = presets[name]
	var b: = _base
	var flash: = clampf(float(extra.get("flash", 0.0)), 0.0, 1.5)
	var soft: = clampf(float(extra.get("shadow_soft", 0.0)), 0.0, 1.0)
	var el: = float(p["sun_elevation"])
	var base_sun: Color = _sun.sun_color(el)

	var oc: = float(p.get("overcast_mult", 1.0))
	var x_sun: = lerpf(1.0, float(extra["sun"]), oc)
	var x_amb: = lerpf(1.0, float(extra["ambient"]), oc)
	var day := 0.0
	if OS.has_feature("web"):
		day = float(WEB_PERIOD.get(name, 0.0))
		x_sun *= lerpf(1., .92 if _at_sea else .69, day)
	var d: = {
		"sun_elevation": el, 
		"sun_azimuth": float(p["sun_azimuth"]), 
		"sun_color": base_sun.lerp(Color(String(p["sun_color"])), float(p["sun_color_weight"])), 
		"sun_energy": float(b["sun_energy"]) * float(p["sun_energy_mult"]) * x_sun * (1.0 + FLASH_SUN * flash), 
		"sky_top": (b["sky_top"] as Color).lerp(Color(String(p["sky_top"])), float(p["sky_top_weight"])), 
		"sky_horizon": (b["sky_horizon"] as Color).lerp(Color(String(p["sky_horizon"])), float(p["sky_horizon_weight"])), 
		"ambient": (b["ambient"] as Color).lerp(Color(String(p["ambient_color"])), float(p["ambient_weight"])), 
		"ambient_energy": float(b["ambient_energy"]) * float(p["ambient_energy_mult"]) * x_amb * (1.0 + FLASH_AMBIENT * flash), 
		"fog_color": (b["fog_color"] as Color).lerp(Color(String(p["fog_color"])), float(p["fog_weight"])), 
		"fog_density": float(b["fog_density"]) * float(p["fog_density_mult"]) * float(extra.get("fog", 1.0)), 
		"shadow_tint": (b["shadow_tint"] as Color).lerp(Color(String(p["shadow_tint"])), float(p["post_weight"])), 
		"highlight_tint": (b["highlight_tint"] as Color).lerp(Color(String(p["highlight_tint"])), float(p["post_weight"])), 
		"shadow_blur": maxf(float(b.get("shadow_blur", 1.25)), float(p["shadow_blur"])) + 6.0 * soft,
		"shadow_opacity": float(b.get("shadow_opacity", 0.66)) * (1.0 - 0.75 * soft),
		"shafts": float(p["shafts"]), 
		"lamps": float(p.get("lamps", 0.0)), 
		"windows": float(p.get("windows", 0.0)), 
		"fireflies": float(p.get("fireflies", 0.0)), 
	}

	if OS.has_feature("web"):
		var reflect:Vector4=WEB_REFLECTION.get(_web_region,Vector4.ZERO)
		d["water_fill"]=reflect.x
		d["rock_fill"]=reflect.y
		d["port_fill"]=reflect.z
		d["paving_fill"]=reflect.w
		d["web_day"] = day
		d["web_sea"] = 1.0 if _at_sea else 0.0
	var grey: = float(extra["sky_grey"])
	if grey > 0.0:
		d["sky_top"] = _grey(d["sky_top"], grey)
		d["sky_horizon"] = _grey(d["sky_horizon"], grey)


	if flash > 0.0:
		d["ambient"] = (d["ambient"] as Color).lerp(Color(0.8, 0.86, 1.0), minf(flash, 1.0))
		d["sky_top"] = (d["sky_top"] as Color).lerp(Color(1.0, 1.0, 1.0), minf(0.7 * flash, 0.9))
		d["sky_horizon"] = (d["sky_horizon"] as Color).lerp(Color(1.0, 1.0, 1.0), minf(0.8 * flash, 0.95))
	var gm: = Color(String(p["ground_mult"]))


	d["foliage_mult"] = Color(gm.r * gm.r, gm.g * gm.g, gm.b * gm.b)
	var gb: Dictionary = b.get("ground", {})
	for key in ["tint_a", "tint_b", "tint_c"]:
		if gb.has(key):
			d["ground_" + key] = (gb[key] as Color) * gm
	if gb.has("desaturate"):
		d["ground_desaturate"] = float(gb["desaturate"]) + float(p["ground_desaturate"])
	return d



func _current() -> Dictionary:
	var d: = {
		"sun_elevation": float(_sun.elevation_deg), 
		"sun_azimuth": float(_sun.azimuth_deg), 
		"sun_color": _sun.light_color, 
		"sun_energy": float(_sun.base_energy), 
		"shadow_blur": float(_sun.shadow_blur), 
		"shadow_opacity": float(_sun.shadow_opacity), 
		"shafts": _shaft_mult, 
		"lamps": _lamps_mult, 
		"windows": _windows_mult, 
		"fireflies": _fireflies_mult, 
		"foliage_mult": _foliage_mult, 
	}
	if OS.has_feature("web"):
		# Zone transitions already interpolate from _last. A clock reset
		# can interrupt that transition. Only interpolate the solar grade
		# here, letting _lerp start local reflections at the new region.
		d["web_day"] = _last.get("web_day", 0.0)
		d["web_sea"] = _last.get("web_sea", 0.0)
	if _env:
		d["sky_top"] = _sky_color(_env, "sky_top_color")
		d["sky_horizon"] = _sky_color(_env, "sky_horizon_color")
		d["ambient"] = _env.ambient_light_color
		d["ambient_energy"] = float(_env.ambient_light_energy)
		d["fog_color"] = _env.fog_light_color
		d["fog_density"] = float(_env.fog_density)
	if _post:
		d["shadow_tint"] = _post.shadow_tint
		d["highlight_tint"] = _post.highlight_tint
	if _ground:
		for key in ["tint_a", "tint_b", "tint_c"]:
			d["ground_" + key] = _ground.get_shader_parameter(key)
		d["ground_desaturate"] = float(_ground.get_shader_parameter("desaturate"))
	return d


func _lerp(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var d: = {}
	for k in b:
		var bv = b[k]
		var av = a.get(k, bv)
		d[k] = (av as Color).lerp(bv, t) if bv is Color else lerpf(float(av), float(bv), t)
	return d


func _write(d: Dictionary) -> void :
	_last = d
	get_tree().call_group("coast_vista", "set_light", d, float(extra.get("sky_grey", 0.)))
	if _sun:
		_sun.override_angles = true
		_sun.elevation_override = float(d["sun_elevation"])
		_sun.azimuth_override = float(d["sun_azimuth"])
		_sun.base_energy = float(d["sun_energy"])
		_sun.light_color = d["sun_color"]
		_sun.shadow_blur = float(d["shadow_blur"])
		_sun.shadow_opacity = float(d.get("shadow_opacity", 1.0))
	if _env:
		_sky_set(_env, "sky_top_color", d["sky_top"])
		_sky_set(_env, "sky_horizon_color", d["sky_horizon"])
		_env.ambient_light_color = d["ambient"]
		_env.ambient_light_energy = float(d["ambient_energy"])
		_env.fog_light_color = d["fog_color"]
		_env.fog_density = float(d["fog_density"])
	if _post:
		_post.shadow_tint = d["shadow_tint"]
		_post.highlight_tint = d["highlight_tint"]
		if OS.has_feature("web"):
			_grade_web(d)
	if _ground:
		for key in ["tint_a", "tint_b", "tint_c"]:
			if d.has("ground_" + key):
				_ground.set_shader_parameter(key, d["ground_" + key])
		if d.has("ground_desaturate"):
			_ground.set_shader_parameter("desaturate", d["ground_desaturate"])


	var bt: Color = d.get("ambient", Color.WHITE)
	for n in get_tree().get_nodes_in_group("backdrops"):
		var mi: = n as MeshInstance3D
		var bm: = mi.material_override as StandardMaterial3D if mi != null else null
		if bm != null:
			bm.albedo_color = Color(bt.r, bt.g, bt.b, bm.albedo_color.a)
	_foliage_mult = d.get("foliage_mult", _foliage_mult)
	RenderingServer.global_shader_parameter_set(&"foliage_mult", Vector3(_foliage_mult.r, _foliage_mult.g, _foliage_mult.b))
	_shaft_mult = float(d.get("shafts", _shaft_mult))
	_apply_shafts()
	_lamps_mult = float(d.get("lamps", _lamps_mult))
	_windows_mult = float(d.get("windows", _windows_mult))
	_apply_night_lights()
	_fireflies_mult = float(d.get("fireflies", _fireflies_mult))
	_apply_ambient()




func _apply_shafts() -> void :
	for n in get_tree().get_nodes_in_group("sun_shafts"):
		if n.has_method("set_period_mult"):
			n.set_period_mult(_shaft_mult)



func shafts_mult() -> float:
	return _shaft_mult



func backdrop_tint() -> Color:
	return _to.get("ambient", Color.WHITE)




func _apply_night_lights() -> void :
	for n in get_tree().get_nodes_in_group("night_lights"):
		if n.has_method("set_period_mult"):
			n.set_period_mult(_lamps_mult, _windows_mult)



func night_mult() -> Dictionary:
	return {"lamps": _lamps_mult, "windows": _windows_mult}



func _apply_ambient() -> void :
	for n in get_tree().get_nodes_in_group("fireflies"):
		if n.has_method("set_period_mult"):
			n.set_period_mult(_fireflies_mult)
	var day: = 1.0 - _fireflies_mult
	for n in get_tree().get_nodes_in_group("day_ambient"):
		if n.has_method("set_period_mult"):
			n.set_period_mult(day)



func fireflies_mult() -> float:
	return _fireflies_mult





func _apply_lamp_budget() -> void :
	var lamps: Array = []
	for n in get_tree().get_nodes_in_group("night_lights"):
		if n.light != null:
			lamps.append(n)
	var cam: = get_viewport().get_camera_3d()
	var limit := Settings.web_light_limit
	if (Settings.is_high() and limit == 0) or _lamps_mult <= 0.001 or cam == null:
		for n in lamps:
			n.set_budget(true)
		return
	var eye: = cam.global_position
	if limit > 0:
		var player := Game.get_player()
		if is_instance_valid(player):
			eye = player.global_position
	else:
		limit = LOW_LAMPS
	lamps.sort_custom( func(a, b):
		return a.global_position.distance_squared_to(eye) < b.global_position.distance_squared_to(eye))
	for i in lamps.size():
		lamps[i].set_budget(i < limit)




func _ground_base() -> Dictionary:
	if _ground == null:
		return {}
	var g: = {}
	for key in ["tint_a", "tint_b", "tint_c"]:
		g[key] = _ground.get_shader_parameter(key)
	g["desaturate"] = float(_ground.get_shader_parameter("desaturate"))
	return g


func _sky_color(env: Environment, prop: String) -> Color:
	if env and env.sky and env.sky.sky_material is ProceduralSkyMaterial:
		return env.sky.sky_material.get(prop)
	return Color(0.5, 0.5, 0.5)


func _sky_set(env: Environment, prop: String, c: Color) -> void :
	if env.sky and env.sky.sky_material is ProceduralSkyMaterial:
		env.sky.sky_material.set(prop, c)


func _grey(c: Color, w: float) -> Color:
	var l: = c.get_luminance()
	return c.lerp(Color(l, l, l), w)
