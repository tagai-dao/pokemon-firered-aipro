extends Control

const Portrait := preload("res://scripts/ui/pokemon_model_preview.gd")
const CHARACTERS := [
	"Red", "Elaine", "Chase", "Blue", "Green", "Trace", "Oak", "Mother",
	"Brock", "Misty", "Lt Surge", "Erika", "Koga", "Sabrina", "Blaine", "Giovanni",
	"Archer", "Jessie", "James", "Agatha", "Bruno", "Lance", "Lorelei", "Mina",
	"Bill", "Mr Fuji", "Nurse Joy", "Officer Jenny", "Gym Guide", "Captain",
	"Warden", "President", "Clerk Male", "Clerk Female", "Cook", "Fat", "Guard",
	"Muscle", "Scientist", "Pikachu", "Partner Eevee",
	"Ace Trainer Female", "Ace Trainer Male", "Beauty", "Bird Keeper", "Black Belt",
	"Bug Catcher", "Burglar", "Camper", "Channeler", "Engineer", "Fisherman", "Gamer",
	"Gentleman", "Hiker", "Juggler", "Lass", "Picnicker", "Poke Maniac", "Psychic",
	"Punk Guy", "Rocker", "Roughneck", "Sailor", "Scientist Trainer", "Super Nerd",
	"Swimmer Female", "Swimmer Male", "Tamer", "Team Rocket Grunt Female",
	"Team Rocket Grunt Male", "Youngster",
]

var _portrait: Control
var _name: Label
var _moves: OptionButton
var _facing := Vector3.BACK


func _ready() -> void:
	theme = UiKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = Color("#131c2b")
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_portrait = Portrait.new()
	_portrait.full_body = true
	_portrait.studio_portrait = true
	var backdrop := ColorRect.new()
	var studio := ShaderMaterial.new()
	studio.shader = preload("res://shaders/portrait_studio.gdshader")
	studio.set_shader_parameter("accent", Color("879cbe"))
	backdrop.material = studio
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.resized.connect(func(): studio.set_shader_parameter("extent", backdrop.size))
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.offset_top = 90
	backdrop.offset_bottom = -78
	add_child(_portrait)
	_portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_portrait.offset_top = 90
	_portrait.offset_bottom = -78

	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 16)
	add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_top = 24
	_name = Label.new()
	_name.text = "角色模型" if TranslationServer.get_locale() == "zh_CN" else "Character models"
	_name.add_theme_color_override("font_color", Color("#edf3ff"))
	_name.add_theme_font_size_override("font_size", 24)
	bar.add_child(_name)
	var roster := OptionButton.new()
	roster.custom_minimum_size.x = 220
	roster.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	for character in CHARACTERS:
		roster.add_item(character)
	bar.add_child(roster)
	roster.item_selected.connect(_select)
	_moves = OptionButton.new()
	_moves.item_selected.connect(_pose)
	bar.add_child(_moves)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(footer)
	footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	footer.offset_top = -66
	footer.offset_bottom = -10
	footer.add_theme_constant_override("separation", 14)
	for direction in [-1.0, 1.0]:
		var turn := Button.new()
		turn.text = ("左转" if direction < 0 else "右转") if TranslationServer.get_locale() == "zh_CN" else ("Left" if direction < 0 else "Right")
		turn.custom_minimum_size = Vector2(98, 42)
		turn.pressed.connect(_rotate.bind(direction))
		footer.add_child(turn)
	_select(0)


func _select(index: int) -> void:
	var character: String = CHARACTERS[index]
	var key := "lets_go_" + character.to_lower().replace(" ", "_")
	if character == "Pikachu" or character == "Partner Eevee":
		key = "Pikachu" if character == "Pikachu" else "Eevee"
	_moves.clear()
	for action in ["Idle", "Walk", "Run", "Ride"]:
		_moves.add_item(action)
	if character.begins_with("Swimmer "):
		_moves.add_item("Swim")
	_moves.disabled = character in ["Pikachu", "Partner Eevee"]
	_moves.select(0)
	_portrait.show_model(key)
	_pose(0)


func _pose(index: int) -> void:
	_portrait.pose_facing = _facing
	_portrait.pose_clip = StringName(_moves.get_item_text(index))


func _rotate(direction: float) -> void:
	_facing = _facing.rotated(Vector3.UP, direction * PI / 6.0)
	_pose(_moves.selected)
