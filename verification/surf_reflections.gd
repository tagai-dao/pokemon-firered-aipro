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
var mode:String
var g
var p
var r
func move(key: Key, frames: int):
	keycode(key,true)
	for i in frames:
		await physics_frame
	keycode(key,false)
	await physics_frame

func run():
	# Hold the world scene while checkpoint dependencies load in headless mode.
	var _world_scene = load("res://scenes/world/overworld.tscn")
	mode="surf"
	g=root.get_node("Game")
	var preview=load("res://scripts/aipro_preview.gd")
	var runner=preview.new()
	root.add_child(runner)
	await runner._run(mode)
	p=g.get_player()
	if not is_instance_valid(p) or not is_instance_valid(p.mount):
		printerr("FAILED no mount ",mode)
		quit(1)
		return
	await create_timer(1.65).timeout
	r=g.get_camera_rig()
	var m=p.mount
	var start=p.global_position
	refs("at spawn")
	# A model with a rider seat uses a central boom. The legacy sprite uses
	# the side boom. Exercise a real orbit and return on the seated rig.
	check(r._swim_shot > .96, "swimming camera active")
	if m.has_rider_seat():
		var original: Vector3 = r.camera.global_position
		check(r._saddle_shot > .96 and absf(r.camera.position.x) < .1 and r.camera.position.z > 4.85, "centred saddle camera")
		await move(KEY_BRACKETRIGHT, 60)
		check(original.distance_to(r.camera.global_position) > 4.85 and r.camera.is_position_in_frustum(p.global_position + Vector3.UP), "swimming side orbit keeps rider in frame")
		await move(KEY_BACKSLASH, 2)
		check(original.distance_to(r.camera.global_position) < .25, "orbit recentres")
	else:
		check(r.camera.position.x > 4.85, "legacy swimming side camera")
	print("CAMERA ",r.camera.position," shot ",r._swim_shot)
	var wr=root.get_node("WaterReflections")
	var sprites=[p.sprite,m.sprite]
	for s in sprites:
		var v=s.get_node("AIPROModel")
		check(s.layers==0 and not wr._refs.has(s),"hidden 3D sprite source absent")
		v.set_enabled(false)
		wr._refresh(wr._active_rects(),wr._deck_rects())
		var entry=wr._refs.get(s)
		print("FALLBACK ",s.name," layers=",s.layers," present=",entry!=null," drawing=",entry.node.is_visible_in_tree() if entry else false)
		check(s.layers!=0 and entry!=null and entry.node.is_visible_in_tree() and entry.mat.get_shader_parameter("albedo_tex")==s.texture,"legacy sprite restored with its original texture")
		s.hide()
		wr._refresh(wr._active_rects(),wr._deck_rects())
		check(not wr._refs.has(s),"explicitly hidden 2D ignored")
		s.show()
		wr._refresh(wr._active_rects(),wr._deck_rects())
		check(wr._refs.has(s),"visible fallback again reflects")
		v.set_enabled(true)
		wr._refresh(wr._active_rects(),wr._deck_rects())
		check(not wr._refs.has(s),"returning 3D clears 2D reflection")
	await process_frame
	await process_frame
	await move(KEY_UP,17)
	refs("north")
	await move(KEY_RIGHT,18)
	refs("east")
	var wake=m.get_node("SurfWake")
	var ok=true
	var samples=[]
	for mark in wake._samples:
		samples.append(mark.at)
		var level=INF
		for rect in g.water_rects():
			if rect.has_point(Vector2(mark.at.x,mark.at.z)):
				level=g.water_level_of(rect)
				break
		if not is_finite(level) or absf(mark.at.y-level-.028)>.002:ok=false
	print("WAKE ",samples.size()," ",samples)
	check(ok and samples.size()>=4 and samples.size()<=16,"bounded wake at water level")
	await create_timer(1.3).timeout
	check(wake._samples.is_empty() and wake.multimesh.visible_instance_count==1,"wake faded after stop, only contact ring remains")
	refs("stopped")
	var exercised := false
	for fish in get_nodes_in_group("wild"):
		if not fish.get("_swim_wake") or not fish.combat.water_contact():
			continue
		var fx = fish._swim_wake
		var water_y = fish._water_surface_y()
		var surface = fish.combat.surface()
		fx.update_wake(fish,Vector3.ZERO,0.016,surface,water_y)
		if not fx.visible:
			continue
		check(fx._frame == -1 and absf(fx.global_position.y - water_y - 0.023) < 0.001,"idle contact at water level")
		fx.update_wake(fish,Vector3.RIGHT * 0.05,0.016,surface,water_y)
		check(fx.visible and fx._frame >= 0,"moving swimmer trail")
		var old_air = fish.combat.air_t
		fish.combat.air_t = 0.25
		fx.update_wake(fish,Vector3.ZERO,0.016,surface,water_y)
		check(not fx.visible,"airborne swimmer has no wake")
		fish.combat.air_t = old_air
		exercised = true
		break
	check(exercised,"wild swimmer sampled")
	print("DONE REFLECTION errors=",failures)
	await preload("compact.gd").settle(self)
	quit(0 if failures==0 else 1)
func refs(stage):
	var wr=root.get_node("WaterReflections")
	var stale=0
	var vis=0
	var local=0
	var details=[]
	for s in wr._refs:
		if not is_instance_valid(s):continue
		var n=wr._refs[s].node
		if not is_instance_valid(n):continue
		if not n.is_visible_in_tree():continue
		vis+=1
		if s.layers==0 or not s.is_visible_in_tree():
			stale+=1
			if p.is_ancestor_of(s):
				local+=1
				details.append([s.name,s.layers,s.visible,s.is_visible_in_tree(),s.texture.resource_path])
	print("REFLECT ",stage," entries=",wr._refs.size()," drawing=",vis," stale=",stale," rider=",local," sources=",details)
	check(stale==0,"no hidden sprite reflection")
