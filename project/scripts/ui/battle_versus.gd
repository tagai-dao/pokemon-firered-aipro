extends CanvasLayer











const AsyncAssets: = preload("res://scripts/async_assets.gd")
const UI: = preload("res://scripts/ui/ui_draw.gd")
const BattleHud: = preload("res://scripts/ui/battle_hud.gd")
const RED_WEDGE: = [Color("ff5a3c"), Color("c4261f"), Color("4a0c14"), Color("4a0c14")]
const BLUE_WEDGE: = [Color("4a82ff"), Color("2549bc"), Color("091238"), Color("091238")]

const CastNames := preload("res://scripts/coast/cast_names.gd")
const ModelPreview := preload("res://scripts/ui/pokemon_model_preview.gd")
const VS_LOGO: = "res://assets/ui/portraits/vs.png"
const GREEN_WEDGE: = [Color("5fe07a"), Color("2a9a44"), Color("0a3a1c"), Color("0a3a1c")]

const THEMES: = {
	"red": {"wedge": RED_WEDGE, "accent": Color("ff6a4a")}, 
	"green": {"wedge": GREEN_WEDGE, "accent": Color("6af08a")}, 
}
const FOE_ACCENT: = Color("6aa0ff")
const SLOTS: = 6

const DESIGN: = Vector2(1280, 720)
const BALL: = 50.0
const BALL_GAP: = 10.0

const HOLD: = 0.45
const FIGHTER_X := 0.21
const STAGE_WIDTH := 0.30


class VsBall extends Control:
	func _init(d: float) -> void :
		size = Vector2(d, d)
		pivot_offset = size * 0.5
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void :
		UI._ball(self, Rect2(Vector2.ZERO, size), UiKit.RED, Color(0, 0, 0, 0), Color.WHITE)



class VsSlot extends Control:
	func _init(d: float) -> void :
		size = Vector2(d, d)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void :
		var c: = size * 0.5
		for i in 18:
			var a: = TAU * i / 18.0
			draw_arc(c, size.x * 0.46, a, a + TAU / 36.0, 4, Color(1, 1, 1, 0.38), 2.0, true)


var _prepared: = {}

var _root: Control
var _k: = 1.0
var _wedges: Array[Node] = []
var _fx: Array[CanvasItem] = []
var _stages: Array[Control] = []
var _stage_foe: Array[bool] = []
var _imgs: Array[Control] = []
var _texs: Array[Texture2D] = []
var _balls: Array = [[], []]
var _slots: Array[Control] = []
var _bg: ColorRect
var _docked: = false
var _court := false
var _quick := false
var _dock_t: = 0.0
var _released: = false
var _faces:Array[Texture2D]=[null,null]


func _init() -> void :
	layer = 60






func play(vs: Dictionary, hero_n: int, foe_n: int) -> void :
	add_to_group("battle_versus")
	# Load the optional art in parallel. A slow portrait must not lock the
	# battle intro. Keep the existing sprite fallback when the budget expires.
	var packs: Array[String] = []
	if OS.has_feature("web"):
		for side in ["hero_cast", "foe_cast"]:
			var id := str(vs.get(side, ""))
			if not id.is_empty():
				packs.append("actor-" + id)
		for path: String in [String(vs.hero), String(vs.foe)]:
			if path.begins_with("res://assets/ui/portraits/trainers/"):
				packs.append("portrait-" + path.get_file().get_basename())
		var deadline := Time.get_ticks_msec() + 900
		for key in packs:
			WebRegion.request_destination(key, true)
		for key in packs:
			await WebRegion.ensure(key, true, deadline)
	for path in [String(vs.hero), String(vs.foe), VS_LOGO]:
		if not path.is_empty() and ResourceLoader.exists(path):
			_prepared[path] = await AsyncAssets.resource(path)
	for i in 2:
		var face:=str(vs.get("hero_face" if i==0 else "foe_face",""))
		if not face.is_empty() and ResourceLoader.exists(face):_faces[i]=load(face)
	var theme: Dictionary = THEMES.get(String(vs.get("hero_theme", "red")), THEMES["red"])
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	await get_tree().process_frame
	var sz: = _root.size
	_k = minf(sz.y / DESIGN.y, sz.x / 1140.0)
	_bg = ColorRect.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_bg)
	_quick = bool(vs.get("light",false))
	_court = vs.has("hero_model") and _faces[0]!=null
	if _court:
		await _play_court(vs,sz,hero_n,foe_n)
	elif _quick:
		await _play_light(vs, sz, theme, hero_n, foe_n)
	else:
		await _play_slash(vs, sz, theme, hero_n, foe_n)



func _play_court(vs: Dictionary, sz: Vector2, hero_n: int, foe_n: int) -> void:
	var silk:=ShaderMaterial.new()
	silk.shader=preload("res://shaders/duel_valley.gdshader")
	silk.set_shader_parameter("aspect",sz.aspect())
	var color:Color={"chase":Color("cd5929"),"green":Color("bd4758"),"lets_go_green":Color("b4523b")}.get(vs.hero_model,Color("c93f29"))
	silk.set_shader_parameter("west",color)
	var opp:=Color("137389")
	if vs.has("foe_tint"):
		opp=opp.lerp(Color(str(vs.foe_tint)),.48)
	silk.set_shader_parameter("east",opp)
	_bg.color=Color.WHITE
	_bg.material=silk
	Audio.play("sfx/battle/bars_slide",-5.)
	_fighter(str(vs.hero),str(vs.hero_model),sz,.244,-1.,.012)
	_fighter(str(vs.foe),str(vs.get("foe_model","")),sz,.756,1.,.048 if _quick else .106)
	var panel:=preload("res://scripts/coast/duel_court.gd").new()
	panel.quick=_quick
	panel.ink=silk
	var foe:=str(vs.get("foe_name",""))
	var rival:=CastNames.rival(vs,foe)
	var label:=str(vs.get("foe_class",""))
	var zh:=TranslationServer.get_locale().begins_with("zh")
	panel.labels.assign([str(vs.get("hero_name","")),CastNames.opponent(vs,foe)])
	if label.is_empty():label=("劲敌" if zh else "RIVAL") if rival else ("挑战者" if zh else "CHALLENGER")
	panel.captions.assign(["训练家" if zh else "TRAINER",CastNames.local(label)])
	_root.add_child(panel)
	_fx.append(panel)
	_tray(sz,false,hero_n,.135 if _quick else .293)
	_tray(sz,true,foe_n,.186 if _quick else .315)
	await get_tree().create_timer(.34 if _quick else .778).timeout
	if _quick:
		var seal:=_logo(sz,.434,.237)
		var tw:=create_tween().set_parallel(true)
		tw.tween_property(seal,"modulate:a",1.,.07)
		tw.tween_property(seal,"scale",Vector2.ONE,.17).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		await get_tree().create_timer(.51).timeout
	else:
		await _slam(sz)
		await get_tree().create_timer(.622).timeout
	panel.advance=false

func _play_slash(vs: Dictionary, sz: Vector2, theme: Dictionary, hero_n: int, foe_n: int) -> void :
	_bg.color = Color(0.01, 0.01, 0.02)
	var dots: = _dot_texture()

	var foe_wedge: Array = BLUE_WEDGE
	var foe_accent: = FOE_ACCENT
	if vs.has("foe_tint"):
		var t: = Color(String(vs.foe_tint))
		foe_wedge = [t.lightened(0.15), t, t.darkened(0.65), t.darkened(0.65)]
		foe_accent = t.lightened(0.35)
	_wedge(sz, true, dots, theme.wedge)
	_wedge(sz, false, dots, foe_wedge)
	var div_shadow: = Polygon2D.new()
	div_shadow.polygon = PackedVector2Array([Vector2(sz.x * 0.59 - 10, -10), Vector2(sz.x * 0.59 + 10, -10),
		Vector2(sz.x * 0.47 + 10, sz.y + 10), Vector2(sz.x * 0.47 - 10, sz.y + 10)])
	div_shadow.color = Color(0.02, 0.03, 0.06, 0.62)
	div_shadow.modulate.a = 0.0
	_root.add_child(div_shadow)
	_fx.append(div_shadow)
	var div: = Polygon2D.new()
	div.polygon = PackedVector2Array([Vector2(sz.x * 0.59 - 4, -10), Vector2(sz.x * 0.59 + 4, -10), 
		Vector2(sz.x * 0.47 + 4, sz.y + 10), Vector2(sz.x * 0.47 - 4, sz.y + 10)])
	div.color = Color(1, 1, 1, 0.96)
	div.modulate.a = 0.0
	_root.add_child(div)
	_fx.append(div)
	Audio.play("sfx/battle/bars_slide", -4.0)
	for i in 2:
		var w: Node2D = _wedges[i]
		create_tween().tween_property(w, "position:x", 0.0, 0.28).from((-1.0 if i == 0 else 1.0) * sz.x * 0.6)\
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	create_tween().tween_property(div_shadow, "modulate:a", 1.0, 0.15).set_delay(0.18)
	create_tween().tween_property(div, "modulate:a", 1.0, 0.15).set_delay(0.18)
	_streaks(sz)

	_fighter(String(vs.hero), String(vs.get("hero_model", vs.get("hero_theme", "red"))), sz, FIGHTER_X, -1.0, 0.04)
	_fighter(String(vs.foe), String(vs.get("foe_model", "")), sz, 1.0 - FIGHTER_X, 1.0, 0.14)
	_plate(sz, false, String(vs.get("hero_name", "")), theme.accent, 0.36)
	_plate(sz, true, String(vs.get("foe_name", "")), foe_accent, 0.42, -1.0, -1.0, String(vs.get("foe_class", "")))
	_rail(sz, hero_n, foe_n, 0.38)
	await get_tree().create_timer(0.95).timeout
	await _slam(sz)
	await get_tree().create_timer(HOLD).timeout




func _play_light(vs: Dictionary, sz: Vector2, theme: Dictionary, hero_n: int, foe_n: int) -> void :
	_bg.color = Color(0.0, 0.0, 0.03, 0.5)
	_bg.modulate.a = 0.0
	create_tween().tween_property(_bg, "modulate:a", 1.0, 0.18)
	var top: = sz.y * 0.5
	var bottom: = sz.y * 0.86
	var tint: = Color(String(vs.get("foe_tint", "#5a7a9a")))
	var dots: = _dot_texture()
	var hw: Array = theme.wedge
	_band(PackedVector2Array([Vector2(0, top), Vector2(sz.x * 0.44, top), Vector2(sz.x * 0.4, bottom), Vector2(0, bottom)]), 
		PackedColorArray([hw[0], hw[1], hw[2], hw[2]]), dots, -1.0, sz)
	_band(PackedVector2Array([Vector2(sz.x * 0.6, top), Vector2(sz.x, top), Vector2(sz.x, bottom), Vector2(sz.x * 0.56, bottom)]), 
		PackedColorArray([tint.lightened(0.15), tint, tint.darkened(0.55), tint.darkened(0.55)]), dots, 1.0, sz)
	Audio.play("sfx/battle/bars_slide", -8.0)
	_fighter(String(vs.hero), String(vs.get("hero_model", vs.get("hero_theme", "red"))), sz, 0.2, -1.0, 0.03, 0.8, bottom)
	_fighter(String(vs.foe), String(vs.get("foe_model", "")), sz, 0.8, 1.0, 0.09, 0.8, bottom)
	_plate(sz, false, String(vs.get("hero_name", "")), theme.accent, 0.24, 0.2, bottom - 76.0 * _k, "TRAINER", 0.7)
	_plate(sz, true, String(vs.get("foe_name", "")), tint.lightened(0.35), 0.28, 0.8, bottom - 76.0 * _k, 
		String(vs.get("foe_class", "")), 0.7)
	_rail(sz, hero_n, foe_n, 0.2)
	await get_tree().create_timer(0.5).timeout
	_small_vs(sz)
	await get_tree().create_timer(0.35).timeout


func _band(pts: PackedVector2Array, cols: PackedColorArray, dots: Texture2D, dir: float, sz: Vector2) -> void :
	var p: = Polygon2D.new()
	p.polygon = pts
	p.vertex_colors = cols
	_root.add_child(p)
	_wedges.append(p)
	var d: = Polygon2D.new()
	d.polygon = pts
	d.uv = pts
	d.texture = dots
	d.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	d.modulate = Color(1, 1, 1, 0.45)
	p.add_child(d)
	create_tween().tween_property(p, "position:x", 0.0, 0.22).from(dir * sz.x * 0.5)\
	.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)



func _logo(sz: Vector2, center_y: float, height: float) -> TextureRect:
	var tex: Texture2D = _prepared.get(VS_LOGO)
	# Leave the portrait stages clear even at the peak of the impact tween.
	var aspect := float(tex.get_width()) / tex.get_height()
	var h := minf(sz.y * height, sz.x * 0.23 / aspect)
	var vs: = TextureRect.new()
	vs.texture = tex
	vs.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	vs.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vs.stretch_mode = TextureRect.STRETCH_SCALE
	vs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vs.size = Vector2(h * aspect, h)
	vs.position = sz * Vector2(0.5, center_y) - vs.size * 0.5
	vs.pivot_offset = vs.size * 0.5
	vs.scale = Vector2.ONE * 0.55
	vs.modulate.a = 0.0
	_root.add_child(vs)
	_fx.append(vs)
	return vs


func _small_vs(sz: Vector2) -> void :
	var vs := _logo(sz, 0.55, 0.26)
	var tw: = create_tween().set_parallel(true)
	tw.tween_property(vs, "modulate:a", 1.0, 0.08)
	tw.tween_property(vs, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)



func _rail(sz: Vector2, hero_n: int, foe_n: int, delay: float) -> void :
	var rail: = ColorRect.new()
	rail.color = Color(0.02, 0.02, 0.04, 0.85)
	rail.position = Vector2(0, sz.y - 52.0 * _k)
	rail.size = Vector2(sz.x, 52.0 * _k)
	rail.modulate.a = 0.0
	_root.add_child(rail)
	_fx.append(rail)
	var edge: = ColorRect.new()
	edge.color = Color(1, 1, 1, 0.4)
	edge.size = Vector2(sz.x, 3.0 * _k)
	rail.add_child(edge)
	create_tween().tween_property(rail, "modulate:a", 1.0, 0.2).set_delay(delay)
	_tray(sz, false, hero_n, delay + 0.04)
	_tray(sz, true, foe_n, delay + 0.12)


func _wedge(sz: Vector2, hero: bool, dots: Texture2D, colors: Array) -> void :
	var pts: = PackedVector2Array([Vector2(0, 0), Vector2(sz.x * 0.59, 0), Vector2(sz.x * 0.47, sz.y), Vector2(0, sz.y)])\
	if hero else PackedVector2Array([Vector2(sz.x * 0.59, 0), Vector2(sz.x, 0), Vector2(sz.x, sz.y), Vector2(sz.x * 0.47, sz.y)])
	var p: = Polygon2D.new()
	p.polygon = pts
	p.vertex_colors = PackedColorArray(colors)
	_root.add_child(p)
	_wedges.append(p)

	var d: = Polygon2D.new()
	d.polygon = pts
	d.uv = pts
	d.texture = dots
	d.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	d.modulate = Color(1, 1, 1, 0.55)
	p.add_child(d)



func _dot_texture() -> Texture2D:
	var img: = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var dist: = Vector2(x + 0.5, y + 0.5).distance_to(Vector2(8, 8))
			img.set_pixel(x, y, Color(1, 1, 1, 0.14 if dist < 2.6 else 0.0))
	return ImageTexture.create_from_image(img)



func _streaks(sz: Vector2) -> void :
	for i in 12:
		var w: = (180.0 + (i * 37) % 320) * _k
		var h: = (3.0 + (i % 3) * 2.0) * _k
		var s: = Polygon2D.new()
		s.polygon = PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w - h * 2.5, h), Vector2( - h * 2.5, h)])
		s.color = Color(1, 1, 1, 0.5 if i % 2 == 0 else 0.35)
		s.position = Vector2( - w, float((i * 53) % int(DESIGN.y)) * _k)
		_root.add_child(s)
		_fx.append(s)
		var tw: = create_tween()
		tw.tween_interval(0.05 + i * 0.04)
		tw.tween_property(s, "position:x", sz.x + w, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(s.queue_free)


func _fighter(path: String, model: String, sz: Vector2, cx: float, dir: float, delay: float, tall: = 1.0, bottom: = -1.0) -> void :
	var tex: Texture2D = _prepared.get(path)
	var aspect := float(tex.get_width()) / tex.get_height() if tex else 0.58
	var ih := minf(sz.y * tall, sz.x * STAGE_WIDTH / aspect)
	var iw := ih * aspect
	if _court and not model.is_empty():
		ih=minf(sz.y,sz.x*1.02)
		iw=minf(sz.x*.47,ih*.91)
	var center_y := sz.y * 0.46 if bottom < 0.0 else bottom - sz.y * tall * 0.5
	var stage: = Control.new()
	stage.clip_contents = true
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.size = Vector2(iw, ih)
	var home := Vector2(sz.x * cx - iw * 0.5, maxf(0.0, center_y - ih * 0.5))
	if _court:
		home.y=sz.y*.5-ih*.5 if sz.y>sz.x else .0
	stage.position = home + Vector2(dir * sz.x * (.37 if _court else .6), 0)
	var img: = TextureRect.new()
	img.texture = tex
	img.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_SCALE
	img.size = stage.size
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(img)
	_root.add_child(stage)
	var art: Control = img
	if not model.is_empty():
		var portrait:ModelPreview=preload("res://scripts/coast/duel_portrait.gd").new() if _court else ModelPreview.new()
		if _court:
			portrait.set("opponent",dir>0.)
			portrait.set("short_intro",_quick)
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		portrait.size = stage.size
		# Turn each trainer toward the divider. The rival's portrait has
		# extra space around the imported hair and shoes.
		portrait.pose_facing = Vector3(0.94 if dir < 0.0 else -0.24, 0, 1)
		if model == "field_blue" and not _court:
			portrait.size *= 1.27
			portrait.position = (stage.size - portrait.size) * 0.5
		portrait.full_body = dir > 0.0 and model.begins_with("lets_go_")
		stage.add_child(portrait)
		if portrait.show_model(model):
			# Keep the face readable when turned away from the key on the VS stage.
			if not _court:
				portrait._stage.msaa_3d = Viewport.MSAA_2X
				portrait._fill_light.rotation_degrees = Vector3(-12, 25, 0)
				portrait._fill_light.light_energy = 0.80
				portrait._rim_light.light_energy = 1.24
			img.hide()
			art = portrait
		else:
			portrait.queue_free()
	_stages.append(stage)
	_stage_foe.append(dir > 0.0)
	_imgs.append(art)
	_texs.append(tex)
	create_tween().tween_property(stage, "position", home, 0.4).set_delay(delay)\
	.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)



func _plate(sz: Vector2, foe: bool, text: String, col: Color, delay: float, cx: = -1.0, py: = -1.0, 
		sub: = "", scale: = 1.0) -> void :
	var w: = 360.0 * _k * scale
	var h: = 88.0 * _k * scale
	var c := (1.0 - FIGHTER_X if foe else FIGHTER_X) if cx < 0.0 else cx
	var x := sz.x * c - w * 0.5
	var y := sz.y - (DESIGN.y - 538.0) * _k if py < 0.0 else py
	var sk: = h * tan(deg_to_rad(14.0))
	var holder: = Node2D.new()
	holder.position = Vector2(x, y)
	holder.modulate.a = 0.0
	_root.add_child(holder)
	_fx.append(holder)
	var shadow: = Polygon2D.new()
	shadow.polygon = PackedVector2Array([Vector2(sk + 4.0 * _k, 5.0 * _k), Vector2(w + sk + 4.0 * _k, 5.0 * _k), Vector2(w + 4.0 * _k, h + 5.0 * _k), Vector2(4.0 * _k, h + 5.0 * _k)])
	shadow.color = Color(0.01, 0.02, 0.05, 0.52)
	holder.add_child(shadow)
	var body: = Polygon2D.new()
	body.polygon = PackedVector2Array([Vector2(sk, 0), Vector2(w + sk, 0), Vector2(w, h), Vector2(0, h)])
	body.color = Color(0.043, 0.055, 0.094, 0.95)
	holder.add_child(body)
	var bar: = Polygon2D.new()
	var bx: = 0.0 if not foe else w
	bar.polygon = PackedVector2Array([Vector2(bx + sk, 0), Vector2(bx + sk + 12.0 * _k, 0), Vector2(bx + 12.0 * _k, h), Vector2(bx, h)])\
	if not foe else PackedVector2Array([Vector2(bx + sk - 12.0 * _k, 0), Vector2(bx + sk, 0), Vector2(bx, h), Vector2(bx - 12.0 * _k, h)])
	bar.color = col
	holder.add_child(bar)
	var top: = Polygon2D.new()
	top.polygon = PackedVector2Array([Vector2(sk + 14.0 * _k, 5.0 * _k), Vector2(w + sk - 14.0 * _k, 5.0 * _k), 
		Vector2(w + sk - 14.0 * _k - 2.0, 9.0 * _k), Vector2(sk + 14.0 * _k - 2.0, 9.0 * _k)])
	top.color = col
	holder.add_child(top)
	var l: = Label.new()
	var s: = LabelSettings.new()
	s.font = UiKit.title_font()
	s.font_size = int((58.0 if sub == "" else 44.0) * _k * scale)
	s.font_color = Color.WHITE
	s.outline_size = int(12.0 * _k)
	s.outline_color = Color(0.02, 0.02, 0.05, 0.95)
	l.label_settings = s
	l.auto_translate_mode=Node.AUTO_TRANSLATE_MODE_DISABLED
	l.text = text if not foe or Battle.online or Battle.online_guest else CastNames.local(text)
	while s.font_size>maxi(12,roundi(18.*_k)) and s.font.get_string_size(l.text,HORIZONTAL_ALIGNMENT_LEFT,-1,s.font_size).x>w-50.*_k:
		s.font_size-=1
	l.clip_text=true
	l.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if foe else HORIZONTAL_ALIGNMENT_LEFT
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.size = Vector2(w - 50.0 * _k, h)
	l.position = Vector2(sk * 0.5 + 24.0 * _k, 10.0 * _k if sub != "" else 0.0)
	holder.add_child(l)
	if sub != "":
		var cl: = Label.new()
		var cs: = LabelSettings.new()
		cs.font = UiKit.title_font()
		cs.font_size = int(20.0 * _k * scale)
		cs.font_color = col
		cs.outline_size = int(6.0 * _k)
		cs.outline_color = Color(0.02, 0.02, 0.05, 0.95)
		cl.label_settings = cs
		cl.auto_translate_mode=Node.AUTO_TRANSLATE_MODE_DISABLED
		cl.text = CastNames.local(sub)
		cl.horizontal_alignment = l.horizontal_alignment
		cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cl.size = Vector2(w - 50.0 * _k, 24.0 * _k)
		cl.position = Vector2(sk * 0.5 + 24.0 * _k, 6.0 * _k)
		holder.add_child(cl)
	var tw: = create_tween().set_parallel(true)
	tw.tween_property(holder, "modulate:a", 1.0, 0.2).set_delay(delay)
	tw.tween_property(holder, "position:y", y, 0.25).from(y + 30.0 * _k).set_delay(delay)\
	.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)




func _tray(sz: Vector2, foe: bool, n: int, delay: float) -> void :
	var d: = BALL * _k
	var y: = sz.y - 88.0 * _k
	for i in SLOTS:
		var x: = (sz.x - 46.0 * _k - d - i * (d + BALL_GAP * _k)) if foe else (46.0 * _k + i * (d + BALL_GAP * _k))
		var slot: = VsSlot.new(d)
		slot.position = Vector2(x, y)
		slot.modulate.a = 0.0
		_root.add_child(slot)
		_slots.append(slot)
		create_tween().tween_property(slot, "modulate:a", 1.0, 0.25).set_delay(delay)
		if i >= n:
			continue
		var b: = VsBall.new(d)
		b.position = Vector2(x, y)
		b.scale = Vector2.ZERO
		_root.add_child(b)
		(_balls[1 if foe else 0] as Array).append(b)
		b.rotation = PI if foe else -PI
		var tw: = create_tween().set_parallel(true)
		tw.tween_property(b, "scale", Vector2.ONE, 0.24).set_delay(delay + i * 0.05)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(b, "rotation", 0.0, 0.27).set_delay(delay + i * 0.05)\
		.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)



func _slam(sz: Vector2) -> void :
	var vs := _logo(sz, .434 if _court else .45, .245 if _court else .39)
	var flash: = ColorRect.new()
	flash.color = Color.WHITE
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.modulate.a = 0.0
	_root.add_child(flash)
	var tw: = create_tween().set_parallel(true)
	tw.tween_property(vs, "modulate:a", 1.0, 0.06)
	tw.tween_property(vs, "scale", Vector2.ONE * 1.10, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await tw.finished
	Audio.play("sfx/battle/fight")
	create_tween().tween_property(vs, "scale", Vector2.ONE, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	flash.modulate.a = .14 if _court else .32
	create_tween().tween_property(flash, "modulate:a", 0.0, 0.18)
	var shake: = create_tween()
	for i in 5:
		shake.tween_property(_root, "position", Vector2(randf_range(-12, 12), randf_range(-8, 8)) * _k * (1.0 - i / 5.0), 0.04)
	shake.tween_property(_root, "position", Vector2.ZERO, 0.04)




func dock() -> void :
	if _root == null or _docked:
		return
	_docked = true
	var sz: = _root.size
	var tw: = create_tween().set_parallel(true)
	for n in _wedges + _fx + _slots:
		if is_instance_valid(n):
			tw.tween_property(n, "modulate:a", 0.0, 0.3)
	tw.tween_property(_bg, "modulate:a", 0.0, 0.3)
	for i in _stages.size():
		var foe: bool = _stage_foe[i]
		var r: = BattleHud.chip_rect(foe, sz.x).grow(-3.0)
		var tex:Texture2D = _faces[i] if _faces[i] else _texs[i]
		var frame: = Panel.new()
		var sb: = StyleBoxFlat.new()
		sb.bg_color = Color(UiKit.SLATE_900, 0.9)
		sb.set_corner_radius_all(7)
		sb.set_border_width_all(2)
		sb.border_color = UiKit.SLATE_700
		frame.add_theme_stylebox_override("panel", sb)
		frame.position = r.position - Vector2(3, 3)
		frame.size = r.size + Vector2(6, 6)
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.modulate.a = 0.0
		_root.add_child(frame)
		_root.move_child(frame, _stages[i].get_index())
		tw.tween_property(frame, "modulate:a", 1.0, 0.35)
		var cut := Vector2(r.size.x, r.size.x * float(tex.get_height()) / tex.get_width()) if tex else r.size
		tw.tween_property(_stages[i], "position", r.position, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(_stages[i], "size", r.size, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(_imgs[i], "size", cut if _imgs[i] is TextureRect else r.size, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(_imgs[i], "position", Vector2.ZERO, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		if tex != null and _imgs[i] is ModelPreview:
			# Match the live HUD head crop by the time the stage reaches its slot.
			var icon := TextureRect.new()
			icon.texture = tex
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.size = cut
			icon.modulate.a = 0.0
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_stages[i].add_child(icon)
			tw.tween_property(_imgs[i], "modulate:a", 0.0, 0.12).set_delay(0.38)
			tw.tween_property(icon, "modulate:a", 1.0, 0.12).set_delay(0.38)

		var side_balls: Array = _balls[1 if foe else 0]
		for j in side_balls.size():
			var b: Control = side_balls[j]
			var sr: = BattleHud.slot_rect(foe, j, sz.x)
			var delay: = j * 0.04
			var turn: = roundf(b.rotation / TAU) * TAU
			tw.tween_property(b, "position", sr.position - (Vector2(BALL, BALL) * _k - sr.size) * 0.5, 0.5)\
			.set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			tw.tween_property(b, "scale", Vector2.ONE * (sr.size.x / (BALL * _k)), 0.5)\
			.set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			tw.tween_property(b, "rotation", turn, 0.5).set_delay(delay)


func _process(delta: float) -> void :
	if not _docked or _released:
		return
	_dock_t += delta


	var hud_up: bool = Battle.in_battle and not Battle._intro and _dock_t > 0.6
	var gone: bool = Battle.trainer_battle.is_empty() and _dock_t > 0.5
	if hud_up or gone or _dock_t > 20.0:
		_released = true
		var tw: = create_tween()
		tw.tween_interval(0.3)
		tw.tween_property(_root, "modulate:a", 0.0, 0.25)
		tw.tween_callback(queue_free)
