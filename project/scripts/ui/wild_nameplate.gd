extends Control






const BreederLevel: = preload("res://scripts/stats/breeder_level.gd")
const UI: = preload("res://scripts/ui/ui_draw.gd")
const Herd: = preload("res://scripts/world/herd.gd")

const HEIGHT: = 30.0
const MAX_DISTANCE: = 12.0
const FADE_START: = 8.5
const OVERLAP_PAD: = 8.0
const NUDGE_MAX_DIST: = 9.5
const GENDER_PAD: = 6.0
const ICON: = 16.0
const ICON_PAD: = 6.0
const GOLD: = Color("f8c838")

static var _plates: Array = []
static var _resolved_frame: = -1


const POTENTIAL_ICONS: = {
	"common": preload("res://assets/ui/breeder/potential_common.png"), 
	"good": preload("res://assets/ui/breeder/potential_good.png"), 
	"great": preload("res://assets/ui/breeder/potential_great.png"), 
	"excellent": preload("res://assets/ui/breeder/potential_excellent.png"), 
	"perfect": preload("res://assets/ui/breeder/potential_perfect.png"), 
}

var body: Node3D
var requested: = false
var _title: = ""
var _level: = 0
var _gender: = ""
var _show_sex: = false
var _band: = ""
var _shiny: = false
var _caught: = false
var _herd_pips: Array = []
var _breeder_lv: = -1
var _width: = 120.0
var _plate: = StyleBoxFlat.new()


func _enter_tree() -> void :
	if not _plates.has(self):
		_plates.append(self)


func _exit_tree() -> void :
	_plates.erase(self)


func _ready() -> void :
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_plate.bg_color = Color("0d1629", 0.90)
	_plate.border_color = Color("94a3b8", 0.72)
	_plate.set_border_width_all(2)
	_plate.set_corner_radius_all(12)
	_plate.shadow_color = Color(0, 0, 0, 0.34)
	_plate.shadow_size = 5
	_plate.shadow_offset = Vector2(0, 2)
	_plate.anti_aliasing = true


func update_mon(mon: RefCounted) -> void :
	var title: String = str(mon.species).to_upper()
	var level: int = mon.level

	var lv: int = Game.state.breeder_level()
	var sex: bool = BreederLevel.sex_visible(lv)
	var gender: String = str(mon.gender) if sex else ""
	var band: String = BreederLevel.icon_band(BreederLevel.total_ivs(mon.ivs), lv)
	var caught: bool = Game.state.dex_caught.has(mon.species)
	var shiny: bool = bool(mon.shiny)
	if title == _title and level == _level and gender == _gender and sex == _show_sex and band == _band and caught == _caught and shiny == _shiny:
		return
	_shiny = shiny
	_plate.border_color = GOLD if shiny else Color("94a3b8", 0.72)
	_plate.bg_color = Color("2a1f05", 0.94) if shiny else Color("0d1629", 0.90)
	_caught = caught
	_title = title
	_level = level
	_gender = gender
	_show_sex = sex
	_band = band
	_relayout()


func _relayout() -> void :
	var name_width: = UiKit.header_font().get_string_size(LocalLanguage.text(_title), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var level_width: = UiKit.body_font().get_string_size(LocalLanguage.text("Lv. %d" % _level), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	_width = name_width + level_width + 32.0
	if _gender != "":
		_width += UiKit.body_font().get_string_size("♀", HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + GENDER_PAD
	if _band != "":
		_width += ICON + ICON_PAD
	if _caught:
		_width += ICON + ICON_PAD
	size = Vector2(_width, HEIGHT + 8.0)
	queue_redraw()


static func _is_dialogue_active() -> bool:
	if Game.talking:
		return true
	var h := Dialogue.hud()
	return h != null and h.has_method("is_dialog_open") and bool(h.is_dialog_open())


func _evaluate(camera: Camera3D, vp_rect: Rect2, breeder_lv: int) -> Dictionary:
	if not requested or not is_instance_valid(body) or not body.is_visible_in_tree() or (Battle.in_battle and body == Battle.wild):
		return {}
	if not body.is_wild or body.trainer_owned or body.mode not in [body.Mode.WANDER, body.Mode.IDLE]:
		return {}
	# Most plates belong to distant groups on adjacent maps. Check the
	# actual head position before querying the herd, Pokédex or layout.
	var anchor: Vector3 = body.model_nameplate_anchor()
	var d2 := camera.global_position.distance_squared_to(anchor)
	if d2 > MAX_DISTANCE * MAX_DISTANCE or camera.is_position_behind(anchor):
		return {}
	if body.mon != null and (breeder_lv != _breeder_lv or Game.state.dex_caught.has(body.mon.species) != _caught):
		update_mon(body.mon)
	_breeder_lv = breeder_lv
	var pips: = Herd.pips(body)
	if pips != _herd_pips:
		_herd_pips = pips
		queue_redraw()
	var dist := sqrt(d2)
	var pos: = camera.unproject_position(anchor) - Vector2(_width * 0.5, HEIGHT + 8.0)
	var rect: = Rect2(pos, size)
	if not vp_rect.grow(-6.0).encloses(rect):
		return {}
	var alpha: = 1.0
	if dist > FADE_START:
		alpha = clampf(1.0 - (dist - FADE_START) / (MAX_DISTANCE - FADE_START), 0.0, 1.0)
	if alpha < 0.08:
		return {}
	return {"plate": self, "dist": dist, "rect": rect, "alpha": alpha}


static func _intersects_any(r: Rect2, placed: Array) -> bool:
	var padded: = r.grow(OVERLAP_PAD)
	for other in placed:
		if padded.intersects(other):
			return true
	return false


static func _resolve_all(vp: Viewport) -> void :
	if vp == null:
		return
	var hide_all := _is_dialogue_active() or Game.night_prologue_active()
	var camera: = vp.get_camera_3d()
	var breeder_lv := Game.state.breeder_level() if not hide_all and camera != null else 0
	var vp_rect: = vp.get_visible_rect()
	var candidates: Array = []
	var i: = _plates.size() - 1
	while i >= 0:
		var p = _plates[i]
		if not is_instance_valid(p) or not p.is_inside_tree():
			_plates.remove_at(i)
		else:
			if is_instance_valid(p.body) and p.body.label != null and p.body.label.visible:
				p.body.label.visible = false
			if hide_all or camera == null:
				p.visible = false
			else:
				var info: Dictionary = p._evaluate(camera, vp_rect, breeder_lv)
				if info.is_empty():
					p.visible = false
				else:
					candidates.append(info)
		i -= 1
	if candidates.is_empty():
		return
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.dist) < float(b.dist))
	var placed: Array = []
	for c in candidates:
		var plate = c.plate
		var r: Rect2 = c.rect
		if _intersects_any(r, placed):
			if float(c.dist) <= NUDGE_MAX_DIST:
				var nudged: = Rect2(r.position - Vector2(0.0, HEIGHT + 12.0), r.size)
				if vp_rect.grow(-6.0).encloses(nudged) and not _intersects_any(nudged, placed):
					r = nudged
				else:
					plate.visible = false
					continue
			else:
				plate.visible = false
				continue
		plate.position = r.position
		plate.modulate.a = float(c.alpha)
		plate.visible = true
		placed.append(r)


func _process(_delta: float) -> void :
	var frame: = Engine.get_process_frames()
	if frame != _resolved_frame:
		_resolved_frame = frame
		_resolve_all(get_viewport())


func _draw() -> void :
	draw_style_box(_plate, Rect2(0, 0, _width, HEIGHT))
	draw_line(Vector2(12.0, 2.0), Vector2(_width - 12.0, 2.0), Color(1.0, 1.0, 1.0, 0.16), 1.0, true)
	UI.herd_pips(self, Vector2(_width * 0.5 - (_herd_pips.size() - 1) * 4.0, 0.0), _herd_pips)
	var f: = UiKit.header_font()
	var x: = 11.0
	if _caught:
		UI.ball_icon(self, Rect2(x - 1.0, (HEIGHT - ICON) * 0.5 - 1.0, ICON + 2.0, ICON + 2.0))
		x += ICON + ICON_PAD

	if _band != "" and POTENTIAL_ICONS.has(_band):
		draw_texture_rect(POTENTIAL_ICONS[_band], Rect2(x, (HEIGHT - ICON) * 0.5, ICON, ICON), false)
		x += ICON + ICON_PAD
	draw_string(f, Vector2(x, 20.5), LocalLanguage.text(_title), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UiKit.WHITE)
	var name_width: = f.get_string_size(LocalLanguage.text(_title), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x

	if _gender != "":
		var male: = _gender == "male"
		draw_string(UiKit.body_font(), Vector2(x + name_width + GENDER_PAD, 20.0), LocalLanguage.text("♂" if male else "♀"),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiKit.BLUE if male else Color("fb7185"))
	var level_text: = "Lv. %d" % _level
	var level_width: = UiKit.body_font().get_string_size(LocalLanguage.text(level_text), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	draw_string(UiKit.body_font(), Vector2(_width - level_width - 11.0, 20.5), LocalLanguage.text(level_text), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("cbd5e1"))
	draw_colored_polygon(PackedVector2Array([Vector2(_width * 0.5 - 5.0, HEIGHT + 2.0), Vector2(_width * 0.5 + 5.0, HEIGHT + 2.0), Vector2(_width * 0.5, HEIGHT + 7.5)]), Color("94a3b8", 0.9))
