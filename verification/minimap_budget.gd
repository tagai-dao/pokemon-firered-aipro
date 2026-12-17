extends SceneTree

class Streamer extends Node:
	var active := "pallet_town"
	var loaded := {}

func _initialize() -> void:
	call_deferred("run")

func requests(map_node, count: int, player: Node3D, speed := 0.0) -> int:
	var total := 0
	for frame in count:
		player.position.x += speed / 60.0
		map_node._process(1.0 / 60.0)
		if map_node._view.render_target_update_mode != SubViewport.UPDATE_DISABLED:
			total += 1
	return total

func run() -> void:
	var game = root.get_node("Game")
	load("res://scripts/state/save_game.gd").enabled = false
	game.state.reset_new_game()
	var player := Node3D.new()
	root.add_child(player)
	player.add_to_group("player")
	var streamer := Streamer.new()
	root.add_child(streamer)
	streamer.add_to_group("zone_streamer")
	var panel := Control.new()
	root.add_child(panel)
	var minimap = load("res://scripts/ui/minimap.gd").new()
	panel.add_child(minimap)
	var hidden := requests(minimap, 600, player)
	game.state.add_item("town_map")
	var initial := requests(minimap, 1, player)
	var idle := requests(minimap, 600, player)
	var moving := requests(minimap, 600, player, 4.0)
	panel.hide()
	var covered := requests(minimap, 600, player, 4.0)
	panel.show()
	var restored := requests(minimap, 1, player)
	streamer.loaded.pallet_town = true
	var streamed := requests(minimap, 60, player)
	streamer.active = "route_19"
	var sea: bool = requests(minimap, 60, player) == 1 and minimap._cam.size == 116.0
	streamer.active = "pallet_town"
	var town: bool = requests(minimap, 60, player) == 1 and minimap._cam.size == 40.0
	# A submerged boulder must remain visible above the water, unlike a land wall.
	var probe = minimap._build_zone({"water": [[0,0,10,10]], "walls": [[3,3,1.8,1.8],[20,20,1,1]]})
	var reef := false
	var land := false
	for vertex in probe.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if vertex.x > 2 and vertex.x < 6 and vertex.y > minimap.Y_WATER:
			reef = true
		if vertex.x > 18 and vertex.y < minimap.Y_WATER:
			land = true
	probe.free()
	var ok := reef and land and sea and town and hidden == 0 and initial == 1 and idle == 0 and moving >= 140 and moving <= 201 and covered == 0 and restored == 1 and streamed >= 1
	print("MINIMAP ", "PASS" if ok else "FAIL", " hidden=", hidden, " initial=", initial, " idle=", idle, " moving=", moving, " covered=", covered, " restored=", restored, " streamed=", streamed)
	panel.free()
	streamer.free()
	player.free()
	quit(0 if ok else 1)
