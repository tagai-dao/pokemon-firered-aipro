@tool
extends Node3D





const TEXTURES: = [
	"res://assets/textures/interior/tower_seal_1.png", 
	"res://assets/textures/interior/tower_seal_2.png", 
	"res://assets/textures/interior/tower_seal_3.png", 
]

const HOLD: = 3.5
const FADE: = 2.0
const IDLE_ALPHA: = 0.6
const COLOR: = Color(0.72, 0.52, 1.0)


@export var size: = 2.7

var _decals: Array[MeshInstance3D] = []
var _t: = 0.0
var _flare: = 0.0
var _light: OmniLight3D


func _ready() -> void :
	add_to_group("tower_seal")
	for i in TEXTURES.size():
		var mi: = MeshInstance3D.new()
		mi.name = "Seal%d" % (i + 1)
		var q: = PlaneMesh.new()
		q.size = Vector2(size, size)
		mi.mesh = q
		mi.position.y = 0.012 + 0.002 * i
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.material_override = _seal_mat(load(TEXTURES[i]))
		add_child(mi)
		_decals.append(mi)
	_light = OmniLight3D.new()
	_light.name = "SealLight"
	_light.light_color = COLOR
	_light.light_energy = 0.35
	_light.omni_range = 3.2
	_light.position.y = 0.6
	add_child(_light)
	_apply()


func _seal_mat(tex: Texture2D) -> StandardMaterial3D:
	var m: = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return m


func _process(delta: float) -> void :
	_t += delta
	_apply()



func weight(i: int, t: float) -> float:
	var n: = _decals.size() if _decals.size() > 0 else TEXTURES.size()
	var step: = HOLD + FADE
	var cycle: = fposmod(t, step * n)
	var cur: = int(cycle / step)
	var local: = cycle - cur * step
	var nxt: = (cur + 1) % n
	var k: = clampf((local - HOLD) / FADE, 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	if i == cur:
		return 1.0 - k
	if i == nxt:
		return k
	return 0.0


func _apply() -> void :
	var pulse: = 0.08 * sin(_t * 1.6)
	var a: = clampf(IDLE_ALPHA + pulse + _flare * 0.6, 0.0, 1.0)
	for i in _decals.size():
		var m: = _decals[i].material_override as StandardMaterial3D
		m.albedo_color = Color(1, 1, 1, a * weight(i, _t))
	if _light:
		_light.light_energy = 0.35 + 2.2 * _flare



func purify(heal: Callable = Callable()) -> void :
	var tw: = create_tween()
	tw.tween_property(self, "_flare", 1.0, 0.45).set_trans(Tween.TRANS_SINE)
	_veil()
	_motes()
	for k in 3:
		_ring_in(k * 0.35)
	await get_tree().create_timer(0.9).timeout
	if heal.is_valid():
		heal.call()
	await get_tree().create_timer(1.1).timeout
	var out: = create_tween()
	out.tween_property(self, "_flare", 0.0, 0.6).set_trans(Tween.TRANS_SINE)
	await out.finished



func _veil() -> void :
	var grad: = Gradient.new()
	grad.set_color(0, Color(COLOR.r, COLOR.g, COLOR.b, 0.75))
	grad.set_color(1, Color(COLOR.r, COLOR.g, COLOR.b, 0.0))
	var gt: = GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0, 1)
	gt.fill_to = Vector2(0, 0)
	var m: = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = gt
	m.albedo_color = Color(1, 1, 1, 0)
	var h: = 1.8
	var half: = size * 0.5
	var veil: = Node3D.new()
	veil.name = "Veil"
	add_child(veil)
	for side in 4:
		var mi: = MeshInstance3D.new()
		var q: = QuadMesh.new()
		q.size = Vector2(size, h)
		mi.mesh = q
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.rotation.y = side * PI * 0.5
		mi.position = Vector3(0, h * 0.5, half).rotated(Vector3.UP, side * PI * 0.5)
		veil.add_child(mi)
	veil.scale.y = 0.05
	var tw: = create_tween().set_parallel()
	tw.tween_property(veil, "scale:y", 1.0, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 1.0, 0.4)
	tw.chain().tween_interval(1.0)
	tw.chain().tween_property(m, "albedo_color:a", 0.0, 0.8)
	tw.chain().tween_callback(veil.queue_free)



func _ring_in(delay: float) -> void :
	var best: = 0
	for i in _decals.size():
		if weight(i, _t) > weight(best, _t):
			best = i
	var mi: = MeshInstance3D.new()
	var q: = PlaneMesh.new()
	q.size = Vector2(size, size)
	mi.mesh = q
	var m: = _seal_mat(load(TEXTURES[best]))
	m.albedo_color = Color(1, 1, 1, 0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.y = 0.03
	mi.scale = Vector3.ONE * 1.15
	add_child(mi)
	var tw: = create_tween().set_parallel()
	tw.tween_interval(delay)
	tw.chain().tween_property(m, "albedo_color:a", 0.9, 0.15)
	tw.parallel().tween_property(mi, "scale", Vector3.ONE * 0.15, 1.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(mi, "position:y", 0.5, 1.0)
	tw.chain().tween_property(m, "albedo_color:a", 0.0, 0.2)
	tw.chain().tween_callback(mi.queue_free)



func _motes() -> void :
	var p: = GPUParticles3D.new()
	p.name = "PurifyMotes"
	p.one_shot = true
	p.amount = 90
	p.lifetime = 1.8
	p.explosiveness = 0.55
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm: = ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(size * 0.5, 0.05, size * 0.5)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 12.0
	pm.gravity = Vector3(0, 0.6, 0)
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 1.4
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	var fade: = Curve.new()
	fade.add_point(Vector2(0.0, 0.0))
	fade.add_point(Vector2(0.15, 1.0))
	fade.add_point(Vector2(1.0, 0.0))
	var ct: = CurveTexture.new()
	ct.curve = fade
	pm.alpha_curve = ct
	p.process_material = pm
	var q: = QuadMesh.new()
	q.size = Vector2(0.12, 0.12)
	var m: = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _dot()
	m.albedo_color = Color(0.85, 0.7, 1.0)
	q.material = m
	p.draw_pass_1 = q
	add_child(p)
	p.emitting = true
	get_tree().create_timer(p.lifetime + 0.5).timeout.connect(p.queue_free)


func _dot() -> ImageTexture:
	var n: = 16
	var img: = Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c: = (n - 1) * 0.5
	for y in n:
		for x in n:
			var v: = pow(1.0 - clampf(Vector2(x - c, y - c).length() / c, 0.0, 1.0), 1.6)
			img.set_pixel(x, y, Color(1, 1, 1, v))
	return ImageTexture.create_from_image(img)
