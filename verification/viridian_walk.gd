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
	for i in count:
		await physics_frame
		if door and t.busy():break
	keycode(k,false)
	for n in 1800:
		if not t.busy():break
		await process_frame
	await create_timer(.5).timeout
func run():
	var world := load("res://scenes/world/overworld.tscn") as PackedScene
	if world == null:
		quit(1)
		return
	var g=root.get_node("Game")
	await g.start_checkpoint("viridian")
	await create_timer(1.25).timeout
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
		await move(KEY_UP,22)
		print("EXIT ",p.global_position," ",hud.interact_verb()," ",p.focus_target())
		check(not g.talking and p.controls_enabled and not hud.interact_available(),"exit sign and move away")
	print("VIRIDIAN failures=",failures)
	await preload("compact.gd").settle(self)
	quit(0 if failures==0 else 1)
