extends SceneTree

var _passed := true


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, subject: String) -> void:
	if not condition:
		_passed = false
		printerr("ASSET CHECK FAILED ", subject)


func _run() -> void:
	var game := root.get_node("Game")
	var debug := root.get_node("Debug")
	debug.no_encounters = true
	debug.no_trainers = true
	debug.auto_test_party = false
	await game.start_checkpoint("pallet")
	await root.get_node("Transitions").go_to("res://scenes/interiors/pallet_town_interiors.tscn", "lab", true)
	for prop in ["StarterTable", "CompDesk", "ShelfW1"]:
		var node := current_scene.find_child(prop, true, false)
		_expect(node != null and node.find_child("RemasterFurniture", true, false) != null, prop)
	_expect(current_scene.find_child("Starter_Bulbasaur", true, false) != null, "original starter interaction")
	await game.start_checkpoint("pewter")
	var gym := current_scene.find_child("Gym", true, false)
	_expect(gym != null and gym.get_node_or_null("RemasterGeometry") != null, "Pewter Gym exterior")
	await root.get_node("Transitions").go_to("res://scenes/interiors/pewter_city_interiors.tscn", "pw_gym_in", true)
	var brock := current_scene.find_child("NPC_Brock", true, false)
	_expect(brock != null and brock.get_node_or_null("Sprite3D/AIPROModel") != null, "Brock model")
	var model := load("res://scripts/aipro_model_visual.gd")
	for key in ["field_bug_catcher", "field_rocket", "field_rocket_f", "field_nurse",
			"field_worker", "field_channeler", "field_bill"]:
		var actor := Sprite3D.new()
		root.add_child(actor)
		var rig: Node3D = model.attach(actor, key, 1.55)
		_expect(rig != null, key)
		actor.free()
	var panel := (load("res://scripts/ui/pokedex_panel.gd") as Script).new() as Control
	root.add_child(panel)
	await process_frame
	game.state.dex_caught["Bulbasaur"] = true
	game.state.dex_seen["Pidgey"] = true
	panel.open()
	panel.show_entry("Bulbasaur")
	_expect(is_instance_valid(panel._art._model), "Pokédex loads a caught Pokémon model")
	panel.show_entry("Pidgey")
	_expect(not is_instance_valid(panel._art._model), "Pokédex clears the preview for unknown entries")
	panel.free()
	var summary := (load("res://scripts/ui/summary_panel.gd") as Script).new() as Control
	root.add_child(summary)
	summary.show_mon(game.party[0])
	await process_frame
	_expect(is_instance_valid(summary._art_frame._portrait._model), "Party summary loads a 3D model")
	summary.free()
	var row := (load("res://scripts/ui/party_row.gd") as Script).new(game.party[0]) as Control
	root.add_child(row)
	row.card = true
	row.selected = true
	_expect(row._portrait != null and row._portrait.visible, "Selected party card shows a 3D portrait")
	row.selected = false
	_expect(not row._portrait.visible, "Inactive party card suspends the 3D portrait")
	row.free()
	var pc := (load("res://scripts/ui/pc_panel.gd") as Script).new() as Control
	root.add_child(pc)
	pc.demo()
	pc._select_party(0)
	_expect(pc._detail_model.visible and is_instance_valid(pc._detail_model._model), "PC storage detail uses a 3D model")
	pc._select_box(0)
	_expect(not pc._detail_model.visible, "Empty box slot clears the 3D preview")
	pc.close()
	pc.free()
	await game.start_checkpoint("celadon_city")
	var arcade := current_scene.find_child("GameCorner", true, false)
	_expect(arcade != null and arcade.get_node_or_null("RemasterGeometry") != null, "Celadon Game Corner exterior")
	await game.start_checkpoint("celadon_game_corner")
	var cabinet := current_scene.find_child("SlotA4", true, false)
	_expect(cabinet != null and cabinet.find_child("RemasterFurniture", true, false) != null, "Game Corner cabinet")
	await game.start_checkpoint("cape")
	var cottage := current_scene.find_child("SeaCottage", true, false)
	_expect(cottage != null and cottage.get_node_or_null("RemasterGeometry") != null, "Cape cottage exterior")
	await root.get_node("Transitions").go_to("res://scenes/interiors/route_25_interiors.tscn", "r25_cottage_in", true)
	var desk := current_scene.get_node_or_null("SeaCottage/Props/Desk")
	_expect(desk != null and desk.find_child("RemasterFurniture", true, false) != null, "Bill's desk")
	await game.start_checkpoint("vid_mtmoon_rocket")
	var cage := current_scene.find_child("CageTallClosed", true, false)
	_expect(cage != null and cage.find_child("RemasterFurniture", true, false) != null, "Moon rescue cage")
	await game.start_checkpoint("cinnabar_lab")
	var rack := current_scene.find_child("WallServer9", true, false)
	_expect(rack != null and rack.find_child("RemasterFurniture", true, false) != null, "Cinnabar server rack")
	await game.start_checkpoint("silph_finale")
	for bird in current_scene.birds:
		_expect(bird.layers == 0 and bird.get_node_or_null("AIPROModel") != null, "Silph legendary model")
	_expect(current_scene.giovanni.layers == 0, "Silph Giovanni model")
	var evo := (load("res://scripts/evolution_visual.gd") as Script).new() as Control
	evo.reference_mode = true
	evo.size = Vector2(1120, 630)
	root.add_child(evo)
	evo.seek(1.0)
	await process_frame
	await process_frame
	_expect(evo.assets_ready and evo._portraits.size() == 2 and evo._portraits[0].visible, "Evolution starts on a 3D model")
	evo.seek(7.0)
	await process_frame
	await process_frame
	_expect(evo._portraits.size() == 2 and evo._portraits[1].visible and not evo._portraits[0].visible, "Evolution ends on the second 3D model")
	evo.free()
	var starter := (load("res://scripts/ui/starter_card.gd") as Script).new() as Control
	root.add_child(starter)
	starter.show_species("Squirtle")
	_expect(starter._portrait.visible, "Starter card loads a 3D model")
	starter.free()
	var card := (load("res://scripts/ui/trainer_card.gd") as Script).new() as Control
	root.add_child(card)
	card.preview()
	_expect(card._model_portrait.visible, "Trainer card loads a 3D model")
	card.flip()
	_expect(not card._model_portrait.is_visible_in_tree(), "Trainer card suspends the model on the reverse")
	card.free()
	await game.start_checkpoint("route17")
	for actor in ["NPC_R17Cyclist", "Trainer_Isaiah", "Trainer_Virgil"]:
		var rider := current_scene.find_child(actor, true, false)
		_expect(rider != null and rider.has_node("Sprite3D/AIPROModel/Bicycle"), actor + " has 3D bicycle")
		if rider != null and is_instance_valid(rider._field_visual):
			var animation: AnimationPlayer = rider._field_visual._animation
			_expect(animation != null and animation.is_playing() and animation.current_animation == &"Ride", actor + " plays riding animation")
	await game.start_checkpoint("route19")
	var swimmer := current_scene.find_child("Trainer_richard", true, false)
	_expect(swimmer != null and swimmer.has_node("Sprite3D/AIPROModel"), "Route 19 swimmer model")
	if swimmer != null and is_instance_valid(swimmer._field_visual):
		_expect(swimmer._field_visual._animation.has_animation("Swim"), "Route 19 swimmer stroke clip")
	await game.start_checkpoint("aipro_league")
	var gate := current_scene.find_child("LeagueGate", true, false)
	var signpost := current_scene.find_child("Door_league_gate", true, false)
	_expect(gate != null and gate.has_node("RemasterGeometry"), "League gate custom exterior")
	_expect(signpost != null and signpost.target_spawn == "r22_gate_in" and ResourceLoader.exists(signpost.target_scene), "League gate opens into the Route 22 checkpoint")
	print("REMASTER ASSETS ", "passed" if _passed else "failed")
	quit(0 if _passed else 1)
