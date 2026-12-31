extends SceneTree
# Isolate the three actual puzzle nodes. Test pushes, floor handoff and reload,
# plus grid reachability. Does not emulate physics or controller input.
var spawns := {}
var links := {}
var exit_tile: Vector3i
var walked := 0

func reachable(floors, start: Vector3i, goal: Vector3i) -> bool:
	var queue := [start]
	var distances := {start:0}
	var cursor := 0
	while cursor < queue.size():
		var pos: Vector3i = queue[cursor]
		cursor += 1
		if pos == goal:
			walked += distances[pos]
			return true
		var p = floors[pos.z]
		var t := Vector2i(pos.x,pos.y)
		for step in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var v: Vector2i = t + step
			var tile := Vector3i(v.x,v.y,pos.z)
			if p.level(v) == "#" or p.has_boulder(v) or p._barrier_closed(v):
				continue
			if p.level(v) != p.level(t) and "0" not in [p.level(v),p.level(t)]:
				continue
			if links.has(tile):
				if links[tile] == "vr_2f_from_hole" and not root.get_node("Game").flags.get("vr_3f_boulder_dropped",false):
					continue
				tile = spawns[links[tile]]
				var landing = floors[tile.z]
				var at := Vector2i(tile.x,tile.y)
				if landing.level(at) == "#" or landing.has_boulder(at) or landing._barrier_closed(at):
					continue
			if not distances.has(tile):
				distances[tile] = distances[pos]+1
				queue.append(tile)
	printerr("FAIL walk ",start," to ",goal," explored ",queue.size())
	return false

func _initialize():
	call_deferred("_run")

func floor_puzzle(n):
	var room = load("res://scenes/interiors/victory_road/VictoryRoad%dF.tscn" % n).instantiate()
	var puzzle = room.get_node("StrengthPuzzle%dF" % n)
	puzzle.owner = null
	room.remove_child(puzzle)
	root.add_child(puzzle)
	for node in room.get_children():
		if node is Marker3D and node.name.begins_with("vr_"):
			var v = puzzle.tile_of(node.position)
			spawns[String(node.name)] = Vector3i(v.x,v.y,n)
		elif node.name.begins_with("VRLadder") or node.name == "VRHole3F":
			var v = puzzle.tile_of(node.position)
			links[Vector3i(v.x,v.y,n)] = node.target_spawn
		elif node.name == "ExitDoor":
			var v = puzzle.tile_of(node.position)
			exit_tile = Vector3i(v.x,0,n)
	room.free()
	return puzzle

func _run():
	var floors = [null, floor_puzzle(1), floor_puzzle(2), floor_puzzle(3)]
	var cases = [
		[1, Vector2i(19,15), "RD", "vr_1f_switch_1"],
		[2, Vector2i(6,17), "LLDDLL", "vr_2f_switch_1"],
		[3, Vector2i(32,5), "UU"+"L".repeat(21)+"D"+"LLLLLDDDR", "vr_3f_switch_1"],
		[3, Vector2i(33,18), "R", "vr_3f_boulder_dropped"],
		[2, Vector2i(33,19), "L".repeat(19), "vr_2f_switch_2"]
	]
	var flags = root.get_node("Game").flags
	var player = spawns["vr_1f_in"]
	for c in cases:
		var p = floors[c[0]]
		var t = c[1]
		for key in c[2]:
			var d = {"L":Vector2i.LEFT,"R":Vector2i.RIGHT,"U":Vector2i.UP,"D":Vector2i.DOWN}[key]
			if not p.has_boulder(t) or not p.can_move(t,d) or p.level(t-d) == "#" or p.has_boulder(t-d):
				printerr("FAIL push ", c, t, key)
				quit(1); return
			if not reachable(floors,player,Vector3i(t.x-d.x,t.y-d.y,c[0])):
				quit(1); return
			await p.push(t,d)
			player = Vector3i(t.x,t.y,c[0])
			t += d
		await process_frame
		await process_frame
		if not flags.get(c[3],false):
			printerr("FAIL flag ", c)
			quit(1); return
		print("PASS ", c[3])
	if not reachable(floors,player,exit_tile):
		quit(1); return
	print("PASS walk ",walked)
	for n in [1,2,3]:
		floors[n].free()
		var p = floor_puzzle(n)
		for tile in p.switches:
			if not p.has_boulder(Vector2i(tile)):
				printerr("FAIL reload ", n,tile)
				quit(1); return
		for tile in p.barriers:
			if p._barrier_closed(Vector2i(tile)):
				printerr("FAIL barrier ",n,tile)
				quit(1); return
		p.free()
	print("PASS Victory Road reload")
	await process_frame
	await preload("compact.gd").settle(self)
	quit()
