extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var game = root.get_node("Game")
	var _world = load("res://scenes/world/overworld.tscn")
	var _door = load("res://scenes/door.tscn")
	var _gym = load("res://scenes/interiors/cerulean/CeruleanGym.tscn")
	var scene := load("res://scenes/interiors/cerulean_interiors.tscn")
	await game.start_checkpoint("vid_misty")
	await create_timer(1.5).timeout
	var pad = get_first_node_in_group("trampoline")
	if not pad or not scene:
		quit(1)
		return
	var props = pad.get_parent().get_node("Props")
	var coral = props.find_children("EntryCoral*", "Node3D", false, false)
	if coral.size() != 6:
		printerr("Corals ", coral.size())
		quit(1)
		return
	for piece in coral:
		if not piece.find_children("*", "CollisionShape3D", true, false).is_empty():
			printerr("Collision on ",piece.name)
			quit(1)
			return
	var buddy = await game.send_out(0)
	await create_timer(0.6).timeout
	pad.bounce(buddy)
	if buddy.combat.air_t <= 0.0:
		printerr("No launch")
		quit(1)
		return
	print("GYM DECK PASS")
	await preload("compact.gd").settle(self)
	quit()
