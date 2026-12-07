extends Node3D

const ModelVisual: = preload("res://scripts/aipro_model_visual.gd")
const LABELS: = ["←", "→", "↑", "↓", "电击"]
const CONTROLS: = ["move_left", "move_right", "move_up", "move_down", "move_1"]
var battlers: Array[Node3D] = []
var own_marker: = Label3D.new()
var status: = Label.new()
var controls: = HBoxContainer.new()
var actions: = HBoxContainer.new()
var match_id: = ""
var synchronizing: = false
var sequence: = 0
var active: = false
var waiting: = false
var busy: = false
var elapsed: = 0.0
var attack_pressed: = false
var reward_match := false
var queued: = false
var touch: = [false, false, false, false, false]

func _ready() -> void :
	var camera: = Camera3D.new()
	add_child(camera)
	camera.position = Vector3(0, 12, 9)
	camera.look_at(Vector3.ZERO)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 17
	var light: = DirectionalLight3D.new()
	add_child(light)
	light.rotation_degrees = Vector3(-55, -30, 0)
	var ground: = MeshInstance3D.new()
	var mesh: = BoxMesh.new()
	mesh.size = Vector3(13, 0.2, 9)
	ground.mesh = mesh
	var material: = StandardMaterial3D.new()
	material.albedo_color = Color("#448368")
	ground.material_override = material
	add_child(ground)
	for i in 2:
		var pivot: = Node3D.new()
		add_child(pivot)
		var sprite: = Sprite3D.new()
		sprite.texture = preload("res://assets/pokemon/pikachu/front_still.png")
		sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sprite.pixel_size = 1.25 / sprite.texture.get_height()
		sprite.offset.y = sprite.texture.get_height() * 0.5
		pivot.add_child(sprite)
		ModelVisual.attach(sprite, "Pikachu", 1.25, false, true)
		pivot.visible = false
		battlers.append(pivot)
	add_child(own_marker)
	own_marker.text = "▼"
	own_marker.modulate = Color("#ffdf70")
	own_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	own_marker.hide()
	var hud: = CanvasLayer.new()
	add_child(hud)
	var panel: = VBoxContainer.new()
	hud.add_child(panel)
	panel.position = Vector2(12, 12)
	panel.add_child(status)
	panel.add_child(actions)
	panel.add_child(controls)
	for mode in ["free", "reward"]:
		var join := Button.new()
		join.text = "免费匹配" if mode == "free" else "验证 NFT 并参加有奖匹配"
		actions.add_child(join)
		join.pressed.connect(_join.bind(mode))
	var buy: = Button.new()
	buy.text = "购买 AIPRO NFT"
	actions.add_child(buy)
	buy.pressed.connect(preload("res://scripts/front/nft_purchase.gd").open)
	var back: = Button.new()
	back.text = "返回首页"
	panel.add_child(back)
	back.pressed.connect( func(): get_tree().change_scene_to_file("res://scenes/front/boot.tscn"))
	for i in LABELS.size():
		var button: = Button.new()
		button.text = LABELS[i]
		button.custom_minimum_size = Vector2(48, 44)
		button.focus_mode = Control.FOCUS_NONE
		controls.add_child(button)
		button.button_down.connect( func():
			touch[i] = true
			if i == 4:
				attack_pressed = true)
		button.button_up.connect( func(): touch[i] = false)
	controls.hide()
	if OS.has_feature("web"):
		var saved = JavaScriptBridge.eval("sessionStorage.getItem('pvpMatch:' + window.aiproPlayer)")
		if saved is String and saved.length() == 32:
			_seat({"match": saved})
	waiting = not active
	status.text = "正在检查未结束的对战…"
	if OS.has_feature("web") and not active:
		var mode := str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('division') || ''"))
		if mode in ["free", "reward"]:
			_join(mode)

func _join(mode: String) -> void :
	if busy or active:
		return
	busy = true
	var reply: Dictionary = await Net.api.call(HTTPClient.METHOD_POST, "/api/pvp", {"action": "join", "mode": mode})
	busy = false
	if reply.code != 200:
		status.text = "需要已验证的钱包及 AIPRO NFT。" if reply.code in [401, 403] else "匹配服务暂不可用，请重试。"
		return
	_seat(reply.body)

func _seat(data: Dictionary) -> void :
	waiting = data.get("waiting", false)
	if data.has("rewarded"):
		reward_match = bool(data.rewarded)
	if data.get("match"):
		match_id = str(data.match)
		active = true
		synchronizing = true
		if OS.has_feature("web"):
			JavaScriptBridge.eval("sessionStorage.setItem('pvpMatch:' + window.aiproPlayer," + JSON.stringify(match_id) + ")")
		waiting = false
		actions.hide()
		controls.show()
		status.text = "正在同步对战…"
	elif waiting:
		queued = true
		status.text = "等待另一名参赛者…"
	else:
		status.text = "匹配超时，请重新匹配。" if queued else "真人奖励赛 · 方向键移动，Q 键电击"
		queued = false

func _input(event: InputEvent) -> void :
	if active and event.is_action_pressed("move_1"):
		attack_pressed = true

func _process(delta: float) -> void :
	elapsed += delta
	if busy or not (active or waiting) or elapsed < (0.12 if active else 1.0):
		return
	elapsed = 0
	busy = true
	var op: = {"action": "seat"}
	if active:
		var dx: = int(touch[1] or Input.is_action_pressed(CONTROLS[1])) - int(touch[0] or Input.is_action_pressed(CONTROLS[0]))
		var dy: = int(touch[3] or Input.is_action_pressed(CONTROLS[3])) - int(touch[2] or Input.is_action_pressed(CONTROLS[2]))
		op = {"action": "input", "match": match_id, "seq": sequence + 1, "dx": dx, "dy": dy, "attack": attack_pressed or touch[4] or Input.is_action_pressed("move_1")}
	if active and synchronizing:
		op = {"action": "snapshot", "match": match_id}
	if op.action == "input":
		attack_pressed = false
	var reply: Dictionary = await Net.api.call(HTTPClient.METHOD_POST, "/api/pvp", op)
	busy = false
	if reply.code != 200:
		status.text = "正在重新连接…"
		if reply.code in [401, 403, 404]:
			_forget_match()
			waiting = false
			actions.show()
			controls.hide()
			status.text = "会话或比赛已结束，请重新进入。"
		return
	if not active:
		_seat(reply.body)
		return
	var view: Dictionary = reply.body
	reward_match = bool(view.get("rewarded", false))
	if view.phase != "active":
		_forget_match()
		controls.hide()
		actions.show()
		status.text = ("胜利" if view.won else "战败") if view.phase == "ko" else ("平局" if view.phase == "draw" else "对战超时，未计分")
		status.text += " · 有奖场，份额以服务器记录为准" if reward_match else " · 免费场，无代币奖励"
		return
	synchronizing = false
	var fighters: Array = view.game.fighters
	var side: = int(view.side)
	sequence = int(fighters[side].seq)
	for i in 2:
		battlers[i].show()
		battlers[i].position = Vector3(float(fighters[i].x) - 6, 0.12, float(fighters[i].y) - 4)
	for i in 2:
		if battlers[i].position.distance_to(battlers[1 - i].position) > 0.01:
			battlers[i].look_at(battlers[1 - i].position, Vector3.UP, true)
	own_marker.position = battlers[side].position + Vector3.UP * 2.2
	own_marker.show()
	status.text = "你：%d HP　 对手：%d HP" % [fighters[side].hp, fighters[1 - side].hp]

func _forget_match() -> void :
	active = false
	if OS.has_feature("web"):
		JavaScriptBridge.eval("sessionStorage.removeItem('pvpMatch:' + window.aiproPlayer)")
