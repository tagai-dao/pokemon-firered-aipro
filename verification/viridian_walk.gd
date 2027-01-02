extends SceneTree
var failures:=0
func _initialize():
	call_deferred("run")
func keycode(key:Key,pressed:bool):
	var ev:=InputEventKey.new()
	ev.physical_keycode=key
	ev.keycode=key
	ev.pressed=pressed
	Input.parse_input_event(ev)
func check(ok:bool,msg:String):
	print("OK " if ok else "FAILED ",msg)
	if not ok: failures+=1
func move(k:Key, count:int, door:bool=false):
	var t=root.get_node("Transitions")
	keycode(k,true)
	# Walking durations are specified in 60 Hz ticks. On a 30 Hz phone
	# 22 unscaled ticks take us past the sign and up to the next NPC.
	var steps := count if k == KEY_S else ceili(count * Engine.physics_ticks_per_second / 60.0)
	for i in steps:
		await physics_frame
		if door and t.busy():break
	keycode(k,false)
	for n in 1800:
		if not t.busy():break
		await process_frame
	await create_timer(.5).timeout


# Spawn on the street. Both crossings have to go through the real Area3D
# and movement controller, including in a 30 Hz Web build.
func _kit_doors(game: Node) -> void:
	var transitions = root.get_node("Transitions")
	var world := "res://scenes/world/overworld.tscn"
	for stop in [["viridian_city", "vc_house_door", "house"],
			["pewter_city", "pw_house1_door", "house1"],
			["cerulean_city", "ce_house1_door", "house1"],
			["vermilion_city", "house1_door", "house1"],
			["celadon_city", "cd_1f_door", "dept_store"],
			["celadon_city", "cm_1f_door", "mansion"]]:
		await transitions.go_to(world, stop[1], true, 0.12)
		await create_timer(0.5).timeout
		var stream = get_first_node_in_group("zone_streamer")
		var name := String(stop[0]) + "/" + String(stop[2])
		check(stream.active == stop[0] and game.get_player().controls_enabled, "approach " + name)
		if failures:
			return
		var door = stream.loaded[stop[0]].get_node("Doors/Door_" + stop[2])
		var target: String = door.target_scene
		await move(KEY_UP, 90, true)
		check(current_scene.scene_file_path == target and game.get_player().controls_enabled
			and not transitions.busy(), "entered " + name)
		if failures:
			return
		await move(KEY_DOWN, 90, true)
		var player = game.get_player()
		check(current_scene.scene_file_path == world and game.event_zone(player) == stop[0]
			and player.controls_enabled and not transitions.busy(), "returned " + name)
		if failures:
			return


func run():
	var world := load("res://scenes/world/overworld.tscn") as PackedScene
	if world == null:
		quit(1)
		return
	var g=root.get_node("Game")
	await g.start_checkpoint("viridian")
	await create_timer(1.25).timeout
	if "--kit-doors" in OS.get_cmdline_user_args():
		root.get_node("Debug").no_trainers = true
		root.get_node("Debug").no_encounters = true
		await _kit_doors(g)
		print("KIT_DOORS failures=", failures)
		await preload("compact.gd").settle(self)
		quit(1 if failures else 0)
		return
	var p=g.get_player()
	var here=g.event_zone(p)
	print("ENTRY ",here," ",p.global_position," level ",current_scene.name)
	check(here=="viridian_city" and p.controls_enabled,"Viridian loads and controls enabled")
	await move(KEY_UP,58,true)
	p=g.get_player()
	here=g.event_zone(p)
	print("IN ",here," ",p.global_position," level ",current_scene.name)
	check(current_scene.name=="ViridianCityInteriors" and current_scene.find_child("PokemonCenter",true,false)!=null and p.controls_enabled,"center entered using Up")
	if failures:
		quit(1)
		return
	await move(KEY_DOWN,58,true)
	p=g.get_player()
	here=g.event_zone(p)
	print("OUT ",here," ",p.global_position," level ",current_scene.name)
	check(here=="viridian_city" and p.controls_enabled,"center exited with Down")
	if failures:
		quit(1)
		return
	var hud=g.get_hud()
	var sign=current_scene.find_child("ViridianSign",true,false)
	if sign:print("SIGN ",sign.global_position," children ", sign.get_children())
	await move(KEY_LEFT,9)
	keycode(KEY_DOWN,true)
	for i in 158:
		await physics_frame
		if i%20==0:print("WALK ",i," ",p.global_position," ",hud.interact_verb()," ",p.focus_target())
		if hud.interact_verb().to_lower()=="read" and hud.interact_available():break
	keycode(KEY_DOWN,false)
	await create_timer(.18).timeout
	print("AT ",p.global_position," ",hud.interact_verb()," ",p.focus_target())
	check(hud.interact_available() and hud.interact_verb().to_lower()=="read","city sign reached by walking")
	if failures==0:
		await move(KEY_S,2)
		print("READ ",g.talking," ",p.controls_enabled)
		check(g.talking and not p.controls_enabled,"S reads sign")
		for i in 6:
			if not g.talking:break
			await move(KEY_S,2)
		var before: Vector3 = p.global_position
		await move(KEY_UP,22)
		print("EXIT ",p.global_position," ",hud.interact_verb()," ",p.focus_target())
		check(not g.talking and p.controls_enabled and not hud.interact_available()
				and before.z - p.global_position.z > 1.0,"exit sign and move away")
	print("VIRIDIAN failures=",failures)
	await preload("compact.gd").settle(self)
	quit(0 if failures==0 else 1)
