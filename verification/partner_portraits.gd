extends SceneTree
## Exercise actual assets, HUD, party selection and a full treatment cycle.
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("PORTRAIT FAIL ",detail)

func shot(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	check(frame.save_png("user://proof/"+tag+".png") == OK, tag)

func _run() -> void:
	var sprites = load("res://scripts/pokemon_sprites.gd")
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/species.json"))
	var seen := {}
	for key in catalog:
		if not catalog[key] is Dictionary: continue
		var number := int(catalog[key].get("dex_no",0))
		if number < 1 or number > 151: continue
		var normal := ""
		for shiny in [false,true]:
			var portrait: Texture2D = sprites.model_portrait(key, shiny)
			if portrait == null:
				check(false,key)
				continue
			var image := portrait.get_image()
			var area := image.get_used_rect()
			check(image.get_size() == Vector2i(224,224) and area.has_area() and Rect2i(0,0,224,224).encloses(area), key)
			check(sprites.icon(key,shiny) == portrait and sprites.front(key,shiny) == portrait and sprites.party_icon(key,shiny) == portrait,key+" shared portrait")
			check(sprites.front_frames(key,shiny).texture == portrait and sprites.party_icon_frames(key,shiny).texture == portrait,key+" frames")
			var digest := Marshalls.raw_to_base64(image.get_data()).sha256_text()
			if shiny:
				check(normal != digest, key+" shiny")
			else:
				normal = digest
			seen[digest] = key
		if number % 8 == 0: await process_frame
	check(seen.size() == 302, "unique model renders")
	print("PORTRAIT_ASSETS ",seen.size()," unique; failures=",failures)
	var game := root.get_node("Game")
	var debug := root.get_node("Debug")
	debug.auto_test_party = false
	debug.auto_dialog = true
	debug.no_encounters = true
	load("res://scripts/state/save_game.gd").enabled = false
	TranslationServer.set_locale("zh_CN")
	game.state.reset_new_game()
	game.state.add_starter("Charmander",9)
	var mon = load("res://scripts/stats/mon.gd")
	game.party.append(mon.create("Pikachu",7))
	await root.get_node("Transitions").go_to("res://scenes/world/overworld.tscn","start",true)
	for f in 20: await process_frame
	var hud = game.get_hud()
	var ring = hud.party_ring
	var bar = hud.party_orbs
	check(bar.visible, "right HUD")
	await shot("01-hud")
	ring.open("overworld")
	for slot in [0,1,0]:
		ring.highlight = slot
		for frame in 240:
			await process_frame
			if DisplayServer.get_name() == "headless" or (ring._focus_slot == slot and ring._focus_texture != null):
				break
		if DisplayServer.get_name() != "headless":
			check(ring._focus_slot == slot and ring._focus_texture is ViewportTexture, "wheel live "+str(slot))
			for f in 4: await process_frame
			if slot == 1: await shot("02-ring")
		check(ring.slot_at(ring._slot_center(slot)) == slot,"wheel hit area")
		for card in get_nodes_in_group("place_name_card"):
			check(not card.visible, "place name overlaps wheel")
	ring.close()
	await process_frame
	check(not is_instance_valid(ring._focus_view),"wheel released")
	game.party[1].hp = 0
	for name in ["Bulbasaur","Squirtle","Eevee","Gengar"]:
		game.party.append(mon.create(name,12,null,name == "Eevee"))
	game.party_changed.emit()
	await root.get_node("Transitions").go_to("res://scenes/interiors/viridian/PokemonCenter.tscn","vc_center_in",true)
	var machine = current_scene.get_node("HealingMachine")
	var camera := Camera3D.new()
	current_scene.add_child(camera)
	camera.make_current()
	camera.fov = 34
	var focus: Vector3 = machine.global_position + Vector3.UP*0.86
	camera.look_at_from_position(focus + Vector3(0,0.55,2.10),focus)
	machine.play()
	for i in 400:
		if machine.portraits[5].visible:break
		await process_frame
	check(machine.portraits[5].visible, "sixth slot")
	for i in 12: await process_frame
	await shot("03-center")
	var live := 0
	for screen in machine.portraits:
		check(screen.visible and screen.texture != null and screen.texture.get_width()==192,"screen resolution")
		if screen.texture is ViewportTexture: live += 1
	print("PORTRAIT_SCREENS ",live)
	if DisplayServer.get_name() != "headless": check(live >= 2, "live machine")
	for frame in 300:
		if not machine.playing:break
		await process_frame
	check(not machine.playing and machine._screens.is_empty(),"machine released")
	for member in game.party:
		check(member.hp == member.max_hp,"restored HP")
	for screen in machine.portraits:
		check(not screen.visible and screen.texture == null, "cleared display")
	if "--extended" in OS.get_cmdline_user_args():
		await _check_cameos()
	print("PORTRAIT_DONE failures=",failures)
	if DisplayServer.get_name()=="headless":
		await preload("audio_shutdown.gd").drain(self)
	quit(int(failures>0))


func _check_cameos() -> void:
	# Exercise the two formerly hard-coded sprite paths independently of a
	# network match or a particular story flag. Never queue for a match.
	var duel = load("res://scripts/net/reward_duel.gd").new()
	current_scene.add_child(duel)
	duel.set_process(false)
	duel.waiting = false
	check(duel.battlers.size() == 2, "duel pair")
	for pivot in duel.battlers:
		var sprite: Sprite3D = pivot.get_child(0)
		check(sprite.texture.get_width() == 192, "duel loading portrait")
		var rig = sprite.get_node_or_null("AIPROModel")
		for frame in 180:
			if rig == null or rig._enabled: break
			await process_frame
		check(rig != null and rig._enabled and sprite.layers == 0, "duel rig")
	duel.queue_free()
	await process_frame
	await root.get_node("Transitions").go_to("res://scenes/interiors/lavender/PokemonTower6F.tscn","lv_tower_6f_1",true)
	var tower = current_scene.get_node("TowerAmbience")
	await tower.condense()
	var spirit: Sprite3D = tower._marowak
	var rig = spirit.get_node_or_null("AIPROModel")
	for frame in 180:
		if rig == null or rig._enabled: break
		await process_frame
	check(spirit.texture.get_width() == 192 and spirit.layers == 0 and rig != null and rig.is_visible_in_tree(), "tower rig")
	tower.hide_marowak()
	check(not spirit.visible, "hide spirit")
	tower.show_marowak()
	check(spirit.visible and spirit.modulate.a == 1.0, "show spirit")
	await tower.disperse()
	await process_frame
	check(tower._marowak == null and not is_instance_valid(spirit), "release spirit")
	print("PORTRAIT_CAMEOS failures=",failures)
