extends PkWindow

var description := Label.new()
var list := PkMenuList.new()

func _init() -> void:
	position = Vector2(96, 45)
	custom_minimum_size.x = 1050
	var box := VBoxContainer.new()
	add_child(box)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_color_override("font_color", UiKit.INK)
	description.add_theme_font_size_override("font_size", UiKit.SIZE_BODY - 2)
	description.add_theme_font_override("font", UiKit.body_font())
	box.add_child(description)
	box.add_child(list)
	list.cancelled.connect(func(): list.chosen.emit("cancel"))

func options(rows: Array, index: int) -> void:
	list.set_items(rows)
	list.index = clampi(index, 0, rows.size() - 1)
	list.active = true
	reset_size()

func _input(event: InputEvent) -> void:
	if not list.active or not is_visible_in_tree():
		return
	if event is InputEventScreenTouch and event.pressed or event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var index := list.index_at(get_canvas_transform().affine_inverse() * event.position)
		if index >= 0:
			get_viewport().set_input_as_handled()
			list.index = index
			list.confirm()
