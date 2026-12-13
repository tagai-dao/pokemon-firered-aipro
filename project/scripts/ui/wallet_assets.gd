extends RefCounted

static func show_assets(parent: Control) -> void:
	var dialog := PkDialogBox.new()
	dialog.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	dialog.offset_left = 120
	dialog.offset_right = -120
	dialog.offset_top = -190
	dialog.offset_bottom = -30
	parent.add_child(dialog)
	var panel := PkWindow.new()
	panel.title = "钱包资产 · BSC"
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.position -= Vector2(330, 190)
	panel.custom_minimum_size = Vector2(660, 200)
	var assets := Label.new()
	assets.add_theme_color_override("font_color", UiKit.INK)
	panel.add_child(assets)
	parent.add_child(panel)
	var page := -1
	var pages := -1
	while true:
		assets.text = "正在读取钱包资产…"
		_read_wallet(assets, page)
		var choices := [{"id":"back", "label":"返回"}]
		if page < 0:
			choices.append({"id":"cards", "label":"查看收藏卡"})
		else:
			if page > 0:
				choices.append({"id":"prev", "label":"上一页"})
			if pages < 0 or page + 1 < pages:
				choices.append({"id":"next", "label":"下一页"})
		choices.append({"id":"refresh", "label":"刷新"})
		var pick := await dialog.ask_choice("钱包", "当前 TagAI 账户绑定的钱包", choices)
		pages = int(assets.get_meta("pages", pages))
		match pick:
			"cards": page = 0
			"prev": page = maxi(0, int(assets.get_meta("page", page)) - 1)
			"next": page = int(assets.get_meta("page", page)) + 1
			"refresh": pass
			_:
				if page < 0:
					break
				page = -1
		var next := Label.new()
		next.add_theme_color_override("font_color", UiKit.INK)
		assets.queue_free()
		panel.add_child(next)
		assets = next
	panel.queue_free()
	dialog.queue_free()

static func _read_wallet(assets: Label, page: int) -> void:
	var path := "/api/wallet/assets"
	if page >= 0:
		path += "?page=%d" % page
	var reply: Dictionary = await Net.api.call(HTTPClient.METHOD_GET, path, {})
	if not is_instance_valid(assets) or assets.is_queued_for_deletion():
		return
	if reply.code != 200 or not reply.body.has("collection"):
		assets.text = "请登录已绑定钱包的 TagAI 账号。" if reply.code == 401 else "资产暂时无法读取，可刷新或返回。"
		return
	var data: Dictionary = reply.body
	var owner := str(data.get("owner", ""))
	if owner.is_empty():
		var session: Dictionary = await Net.api.call(HTTPClient.METHOD_GET, "/api/session", {})
		if not is_instance_valid(assets) or assets.is_queued_for_deletion(): return
		var address := str(session.body.get("address", ""))
		if address.length() == 42:
			owner = address.left(8) + "…" + address.right(6)
	var heading := "钱包　" + owner + "\n" if not owner.is_empty() else ""
	assets.set_meta("pages", ceili(float(data.collection) / 3))
	if page < 0:
		assets.text = heading + "BNB　%s\n$AIPRO　%s\nAIPRO NFT　%s 枚\nRenaiss 收藏卡（含宝可梦）　%s 张" % [
			data.bnb, data.aipro, data.nfts, data.collection]
		return
	assets.set_meta("page", data.page)
	if data.cards.is_empty():
		assets.text = heading + "这个钱包暂无收藏卡。"
		return
	var labels := PackedStringArray(["收藏卡　第 %d / %d 页" % [int(data.page) + 1, ceili(float(data.collection) / 3)]])
	for token in data.cards:
		labels.append("Token　%s…%s" % [str(token).left(9), str(token).right(6)] if str(token).length() > 18 else "Token　" + str(token))
	assets.text = heading + "\n".join(labels)
	for i in data.cards.size():
		var metadata: Dictionary = await Net.api.call(HTTPClient.METHOD_GET, "/api/gacha/card?id=" + str(data.cards[i]), {})
		if not is_instance_valid(assets) or assets.is_queued_for_deletion():
			return
		var display_name := str(metadata.body.get("name", "")).strip_edges()
		if metadata.code == 200 and display_name != "" and display_name != "<null>":
			labels[i + 1] = display_name.left(42) + "　" + str(data.cards[i]).right(6)
			assets.text = heading + "\n".join(labels)
