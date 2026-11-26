extends SceneTree

var status := "eligible"
var epoch := 1
var revision := 1
var snapshot = null
var offline := false

func _initialize() -> void:
	call_deferred("_run")

func api(_method, _path, args):
	if offline:
		return {"code":503,"body":{}}
	if args.op == "claim":
		status = "claimed"
		snapshot = {"species":"Mew","level":5,"moves":["pound"]}
	var accepted: bool = args.op == "save" and args.epoch == epoch and args.revision == revision
	if accepted:
		snapshot = args.mon.duplicate(true)
		revision += 1
	return {"code":200,"body":{"status":status,"epoch":epoch,"revision":revision,"mon":snapshot,"accepted":accepted}}

func _run() -> void:
	var game = root.get_node("Game")
	var card = root.get_node("MewCard")
	var saves = load("res://scripts/state/save_game.gd")
	root.get_node("Debug").auto_test_party = false
	root.get_node("Debug").no_encounters = true
	game.state.reset_new_game()
	game.state.add_starter("Charmander",5)
	await root.get_node("Transitions").go_to("res://scenes/world/overworld.tscn","start",true)
	saves.path = "user://mew-test-" + str(Time.get_ticks_usec()) + ".json"
	saves.enabled = true
	root.get_node("Net").api = api
	await card.refresh(true)
	if game.party.size() != 2 or game.party[1].level != 5:
		printerr("Claim failed")
		quit(1)
		return
	game.party[1].level = 12
	await card.refresh(false)
	if snapshot == null or snapshot.level != 12:
		printerr("Progress sync failed")
		quit(1)
		return
	var old: Dictionary = game.state.to_dict()
	offline = true
	await card.refresh(false)
	if game.party.size() != 1 or game.state.pending_card.mon.level != 12:
		printerr("Offline quarantine failed")
		quit(1)
		return
	offline = false
	await card.refresh(false)
	if game.party.size() != 2 or game.party[1].level != 12:
		printerr("Resume failed")
		quit(1)
		return
	status = "eligible"
	epoch = 3
	revision = 1
	snapshot = null
	game.state.from_dict(old)
	await card.refresh(false)
	if game.party.size() != 1 or not game.state.pending_card.is_empty():
		printerr("Stale save restored revoked Mew")
		quit(1)
		return
	await card.refresh(true)
	if game.party.size() != 2 or game.party[1].level != 5 or game.party[1].card_epoch != epoch:
		printerr("Reclaim failed")
		quit(1)
		return
	print("Mew claim, growth, offline recovery, revocation and fresh reclaim passed")
	quit()
