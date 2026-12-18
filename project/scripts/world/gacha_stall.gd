extends Node3D

const CARDS := [
	"res://assets/gacha/mew.jpg",
	"res://assets/gacha/raichu.jpg",
	"res://assets/gacha/pikachu.jpg"
]
var npc_name := "Pokemon NFT Gacha"

func _ready() -> void:
	position.z = 0.25
	add_to_group("npc")
	var label := Label3D.new()
	label.text = npc_name
	label.font_size = 32
	label.pixel_size = 0.002
	label.position.y = 0.86
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(label)
	for i in CARDS.size():
		var card := Sprite3D.new()
		card.texture = load(CARDS[i])
		card.pixel_size = 0.19 / card.texture.get_height()
		card.position = Vector3((i - 1) * 0.21, 0.55, 0)
		card.rotation.x = deg_to_rad(-12)
		add_child(card)

func prompt_anchor() -> Vector3:
	return global_position + Vector3.UP * 1.7

func prompt_verb() -> String:
	return "Talk"

func interact(_player: Node3D) -> void:
	var hud := Game.get_hud()
	var window := PkWindow.new()
	window.title = "我的钱包"
	window.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	window.offset_left = -420
	window.offset_right = -24
	window.offset_top = 28
	window.offset_bottom = 130
	var funds := Label.new()
	funds.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	funds.add_theme_color_override("font_color", UiKit.INK)
	funds.text = "正在读取 BNB…"
	window.add_child(funds)
	hud.add_child(window)
	_load_counter(window, funds)
	var pick: String = await hud.ask_choice(npc_name, "抽取一件收藏卡或 bStocks 代币包。网络费另计。", [
		{"id":"draw", "label":"抽取"}, {"id":"back", "label":"离开"}])
	window.queue_free()
	if pick != "draw":
		return
	if OS.has_feature("web") and (JavaScriptBridge.get_interface("window").aiproOpenDrawPanel != null):
		Input.action_release("pk_ok")
		JavaScriptBridge.get_interface("window").aiproOpenDrawPanel()
		while JavaScriptBridge.get_interface("window").aiproDrawPanelOpen():
			await get_tree().create_timer(0.12).timeout
		Input.action_release("pk_ok")
	else:
		hud.open_dialog(npc_name, PackedStringArray(["签名柜台暂不可用。请从已登录的游戏网页进入。"]))
		await hud.dialog_closed

func _load_counter(window: PkWindow, funds: Label) -> void:
	var reply: Dictionary = await Net.api.call(HTTPClient.METHOD_GET, "/api/gacha/counter", {})
	if not is_instance_valid(window) or window.is_queued_for_deletion():
		return
	if reply.code == 200:
		funds.text = "%s BNB\n每抽 %s BNB" % [reply.body.balance, reply.body.price]
	else:
		funds.text = "请先登录 TagAI" if reply.code == 401 else "BNB 余额暂不可用"
