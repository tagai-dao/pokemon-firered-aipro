extends "res://scripts/front/portrait_menu.gd"




signal chosen(id: String)



var list: PkMenuList
var card: PkInfoCard
var _win: PkWindow


static func _dark_glass_panel() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.06, 0.13, 0.84)
	sb.border_color = Color(0.92, 0.72, 0.42, 0.55)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(16)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb.shadow_size = 18
	sb.shadow_offset = Vector2(0, 8)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 14.0
	sb.content_margin_bottom = 14.0
	return sb


func _init() -> void :
	theme = UiKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_win = PkWindow.new()
	_win.position = Vector2(400, 238) if OS.has_feature("android") else Vector2(48, 238)
	_win.custom_minimum_size = Vector2(310, 252)
	_win.add_theme_stylebox_override("panel", _dark_glass_panel())
	add_child(_win)
	list = PkMenuList.new()
	list.cancellable = false
	list.dark_glass = true
	list.chosen.connect(func(id: String): chosen.emit(id))
	_win.add_child(list)
	card = PkInfoCard.new()
	card.title = "CONTINUE"
	card.position = Vector2(760, 155) if OS.has_feature("android") else Vector2(386, 238)
	card.custom_minimum_size = Vector2(380, 252)
	card.visible = false
	add_child(card)
	visible = false


func open(save: Dictionary, offer_continue := false) -> void :
	var items: = []
	if offer_continue or not save.is_empty():
		items.append({"id": "continue", "label": "CONTINUE"})
	items += [{"id": "new_game", "label": "NEW GAME"}, {"id": "options", "label": "OPTIONS"},
		{"id": "nft_shop", "label": "NFT SHOP"},
		{"id": "language", "label": "English" if TranslationServer.get_locale() == "zh_CN" else "简体中文"}]
	if not OS.has_feature("web"):
		items.append({"id": "quit", "label": "QUIT"})
	list.set_items(items)
	card.visible = not save.is_empty()
	if card.visible:
		card.set_rows(SaveGame.summary_rows(save))
	visible = true
	UiKit.pop_in(_win)
	if card.visible:
		UiKit.pop_in(card)
	list.active = true


func _process(_delta: float) -> void:
	_fit_panels(_win, card)
