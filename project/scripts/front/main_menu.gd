extends Control




signal chosen(id: String)



var list: PkMenuList
var card: PkInfoCard
var _win: PkWindow


func _init() -> void :
	theme = UiKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_win = PkWindow.new()
	_win.position = Vector2(400, 330) if OS.has_feature("android") else Vector2(90, 330)
	_win.custom_minimum_size = Vector2(320, 0)
	add_child(_win)
	list = PkMenuList.new()
	list.cancellable = false
	list.chosen.connect(func(id: String): chosen.emit(id))
	_win.add_child(list)
	card = PkInfoCard.new()
	card.title = "CONTINUE"
	card.position = Vector2(760, 155) if OS.has_feature("android") else Vector2(440, 330)
	card.custom_minimum_size = Vector2(380, 0)
	card.visible = false
	add_child(card)
	visible = false


func open(save: Dictionary, offer_continue := false) -> void :
	var items: = []
	if offer_continue or not save.is_empty():
		items.append({"id": "continue", "label": "CONTINUE"})
	items += [{"id": "new_game", "label": "NEW GAME"}, {"id": "options", "label": "OPTIONS"}, 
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
