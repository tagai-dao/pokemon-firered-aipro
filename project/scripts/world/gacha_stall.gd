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
	var window := ConfirmationDialog.new()
	window.title = npc_name
	window.theme = UiKit.theme()
	window.ok_button_text = "前往 TagAI 确认抽卡"
	window.cancel_button_text = "离开"
	window.get_ok_button().disabled = true
	var panels := HBoxContainer.new()
	panels.add_theme_constant_override("separation", 18)
	window.add_child(panels)
	var offer := Label.new()
	offer.text = "混合池抽卡\n加载报价…"
	panels.add_child(offer)
	var funds := Label.new()
	funds.text = "我的钱包\n读取 BNB 余额…"
	panels.add_child(funds)
	var hud := Game.get_hud()
	hud.add_child(window)
	window.canceled.connect(window.queue_free)
	window.confirmed.connect(func():
		OS.shell_open("https://pokemon.tagai.fun/gacha")
		window.queue_free())
	window.popup_centered_clamped(Vector2i(600, 200))
	_load_counter(window, offer, funds)
	await window.tree_exited

func _load_counter(window: ConfirmationDialog, offer: Label, funds: Label) -> void:
	var reply: Dictionary = await Net.api.call(HTTPClient.METHOD_GET, "/api/gacha/counter", {})
	if not is_instance_valid(window) or not window.visible:
		return
	if reply.code != 200:
		offer.text = "请登录 TagAI 后重试。" if reply.code == 401 else "报价暂不可用，请稍后重试。"
		funds.text = "我的钱包\n余额暂不可用"
		return
	offer.text = "抽取一件 · %s BNB\n可能抽到收藏卡或 bStock 代币包。\n默认领取资产，网络费另计。" % reply.body.price
	funds.text = "我的钱包\n%s BNB" % reply.body.balance
	window.get_ok_button().disabled = false
