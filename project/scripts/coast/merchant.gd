extends RefCounted
## Signage is kept as text so it remains sharp in either game language.
static func place(stall: Node3D, model: String) -> void:
	var sign := Label3D.new()
	var names := {"orchard":["时 令 鲜 果","FRUIT STALL"],"grocer":["山 野 食 材","PANTRY"],"guild":["旅 人 集 市","TRADING POST"]}
	sign.text = names[model][0 if TranslationServer.get_locale().begins_with("zh") else 1]
	sign.modulate = Color("fff0c2")
	sign.font_size = 56
	sign.outline_size = 0
	sign.position = Vector3(0,1.995,.597)
	sign.pixel_size = .00195
	sign.double_sided = false
	stall.add_child(sign)
	if model == "guild":
		# Keep the existing vendor and its interactable range in front of the counter.
		var holder := Node3D.new()
		stall.add_child(holder)
		holder.position = Vector3(0,.084,.012)
		holder.scale = Vector3(2.62,2.16,2.49)
		var vendor := preload("res://scripts/world/gacha_stall.gd").new()
		holder.add_child(vendor)
		for title in vendor.get_children():
			if title is Label3D:
				title.pixel_size = .00096
				title.position.y = .735
				title.modulate = Color("ffe7ae")
