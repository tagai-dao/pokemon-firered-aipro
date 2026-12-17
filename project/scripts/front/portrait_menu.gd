extends Control

var _portrait_layout := false
var _original_positions: Array[Vector2] = []

func _fit_panels(primary: Control, secondary: Control) -> void:
	if not visible:
		return
	var panels := [primary, secondary]
	if size.y <= size.x:
		if _portrait_layout:
			for i in panels.size():
				panels[i].scale = Vector2.ONE
				panels[i].position = _original_positions[i]
			_portrait_layout = false
		return
	if not _portrait_layout:
		_original_positions = [primary.position, secondary.position]
		_portrait_layout = true
	# Keep the title above the menus and leave the bottom shortcuts clear.
	var height := primary.size.y + (secondary.size.y if secondary.visible else 0.0)
	var width := maxf(primary.size.x, secondary.size.x if secondary.visible else 0.0)
	var factor := minf(size.x * 0.86 / width, (size.y - 440.0) / height)
	var y := 260.0 + (size.y - 440.0 - height * factor) * 0.5
	for panel in panels:
		if panel.oversampling_with_scale != Control.OVERSAMPLING_WITH_SCALE_ENABLED:
			panel.oversampling_with_scale = Control.OVERSAMPLING_WITH_SCALE_ENABLED
		panel.pivot_offset = Vector2.ZERO
		panel.scale = Vector2.ONE * factor
		panel.position = Vector2((size.x - panel.size.x * factor) * 0.5, y)
		y += panel.size.y * factor + 80.0
