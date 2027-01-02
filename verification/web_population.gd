extends SceneTree
## Drive the production Web scheduler with counters in place of random
## species and terrain. Real spawns are also checked by sprint_stream.

var failures := 0


func _initialize() -> void:
	ProjectSettings.set_setting("aipro/league_online_enabled", false)
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL web population ", label)


func _run() -> void:
	var script := GDScript.new()
	script.source_code = """
extends "res://scripts/spawn_zone.gd"
var singles := 0
var groups := 0
func _ready() -> void:
	set_physics_process(false)
func _spawn(_hidden: bool) -> int:
	singles += 1
	return 1
func _spawn_herd(_hidden: bool) -> int:
	groups += 1
	return 3
"""
	if script.reload() != OK:
		quit(1)
		return
	var hero := Node3D.new()
	root.add_child(hero)
	var field := Node3D.new()
	root.add_child(field)
	var patches := []
	for x in [0.0, 41.0, 90.0]:
		var patch = script.new()
		patch._web_fill = true
		patch.max_alive = 3
		patch._max_herds = 2
		patch.position.x = x
		patch.size = Vector2(16, 12)
		field.add_child(patch)
		patches.append(patch)
	# Cover exactly one process_frame per iteration, including the first.
	await process_frame
	hero.add_to_group("player")
	var transitions := root.get_node("Transitions")
	transitions._transitioning = true
	patches[0]._fill_near_player()
	check(patches[0].singles == 0, "never populate the placeholder spawn")
	transitions._transitioning = false
	hero.remove_from_group("player")
	for step in 10:
		hero.add_to_group("player")
		# A catch-up physics tick and multiple patches must still share one slot.
		for tick in 2:
			for patch in patches:
				if not patch._filled:
					patch._fill_near_player()
		var bodies := 0
		for patch in patches:
			bodies += int(patch.singles) + int(patch.groups)
		hero.remove_from_group("player")
		check(bodies == step + 1, "one group per rendered frame %d got %d" % [step + 1, bodies])
		await process_frame
	for patch in patches.slice(0, 2):
		check(patch._filled and patch.singles == 3 and patch.groups == 2, "authored singles and herds near patch edge")
	check(not patches[2]._filled and patches[2].singles == 0, "defer far population")
	hero.position.x = 65
	for step in 5:
		hero.add_to_group("player")
		patches[2]._fill_near_player()
		hero.remove_from_group("player")
		await process_frame
	check(patches[2]._filled and patches[2].singles == 3 and patches[2].groups == 2, "populate on approach")
	var manager := root.get_node("Creatures")
	var id := hero.get_instance_id()
	manager.add(hero)
	manager._tier[id] = 2
	manager._next[id] = 3
	manager._accum[id] = 0.8
	manager.remove(hero)
	check(not manager._tier.has(id) and not manager._next.has(id) and not manager._accum.has(id), "retire creature timers")
	hero.free()
	field.free()
	print("WEB_POPULATION failures=", failures)
	quit(int(failures != 0))
