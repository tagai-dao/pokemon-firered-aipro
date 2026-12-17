extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = root.get_node("Game")
	load("res://scripts/state/save_game.gd").enabled = false
	game.state.reset_new_game()
	var mon = game.state.add_starter("Pikachu", 5)
	var row = load("res://scripts/ui/party_row.gd").new()
	root.add_child(row)
	row.size = Vector2(480, 178)
	row.mon = mon
	row.card = true
	row.selected = true
	var studio = load("res://scripts/ui/portrait_studio.gd").new()
	root.add_child(studio)
	var passed := true
	var previous := {}
	for edition in ["", "tea", "ash", ""]:
		mon.collection = {"edition":edition} if edition != "" else {}
		row._sync_portrait(0.0)
		studio.show_mon(mon)
		await process_frame
		for panel in [row._portrait, studio.preview]:
			var id: int = panel._model.get_instance_id()
			var ornaments := 0
			for node in panel._model.find_children("*", "Node3D", true, false):
				if node.get_script() == load("res://scripts/collection/edition_model.gd"):
					ornaments += 1
			print("SWITCH ", edition," studio=",panel.studio_portrait," ornaments=",ornaments," changed=",id != previous.get(panel))
			passed = passed and panel.portrait_ready() and id != previous.get(panel) and ornaments == int(edition != "")
			previous[panel] = id
			panel.show_model("Pikachu", mon.shiny, edition)
			passed = passed and panel._model.get_instance_id() == id
	studio.free()
	row.free()
	print("SWITCH ", "PASS" if passed else "FAIL")
	quit(0 if passed else 1)
