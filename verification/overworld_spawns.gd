extends SceneTree
## Check every named outdoor landing, including gates whose ground belongs
## to the next zone. Run in a fresh headless game, with or without --physics-30.
## Door triggers and story triggers are tested separately by viridian_walk,
## field_arrival and the story tests.

const WORLD := "res://scenes/world/overworld.tscn"
const FACING := [Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT, Vector2.UP]
const MIN_DISTANCE := 0.35

var checked := 0
var cross_zone := 0
var failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	load("res://scripts/state/save_game.gd").enabled = false
	var debug = root.get_node("Debug")
	debug.no_encounters = true
	debug.no_trainers = true
	if "--mobile-build" in OS.get_cmdline_user_args():
		root.get_node("Settings").mobile_web = true
	seed(4646)
	var game = root.get_node("Game")
	game._apply_checkpoint(game.CHECKPOINTS.pallet)
	game.flags.starter_chosen = true
	game.flags.wounded_tutorial_potions = true
	await root.get_node("Transitions").go_to(WORLD, "start", true)
	var stream = get_first_node_in_group("zone_streamer")
	var player = game.get_player()
	if not stream or not player or not player.collision_mask:
		print("FAIL missing world or character collision mask")
		quit(1)
		return

	# Prevent automatic doors and story areas from changing scenes while
	# probing. Keep the character's normal mask for terrain and obstacles.
	player.collision_layer = 0
	for area in stream.atlas.zones:
		for key in area.spawns:
			await stream.teleport(key)
			checked += 1
			if not _ready_at(stream, player, area.id, key):
				failed += 1
				print("FAIL landing ", area.id, "/", key, " active=", stream.active)
				continue
			if not await _walk_out(player):
				failed += 1
				print("FAIL movement ", area.id, "/", key, " at ", player.global_position)
		print("SPAWNS ", area.id, " checked=", checked, " failed=", failed)
	print("SPAWN_WALK ticks=", Engine.physics_ticks_per_second, " checked=", checked,
			" cross_zone=", cross_zone, " failures=", failed)
	quit(0 if checked > 0 and failed == 0 else 1)


func _ready_at(stream: Node, player: CharacterBody3D, owner: String, key: String) -> bool:
	if not stream.loaded.has(owner) or not player.controls_enabled or not player.collision_mask:
		return false
	for anchor in get_nodes_in_group("spawn_point"):
		if anchor.name != key or not stream.loaded[owner].is_ancestor_of(anchor):
			continue
		if not anchor.global_position.is_equal_approx(player.global_position):
			return false
		var point := Vector2(player.global_position.x, player.global_position.z)
		if not stream._contains(owner, point):
			cross_zone += 1
		return stream.loaded.has(stream.active) and stream._contains(stream.active, point) \
				and stream._collision_ready(stream.active)
	return false


func _walk_out(player: CharacterBody3D) -> bool:
	var hz := Engine.physics_ticks_per_second
	var facing: Vector2 = FACING[player.row]
	player.velocity = Vector3.ZERO
	for tick in roundi(hz * 0.35):
		await physics_frame
	var start := player.global_position
	# The facing direction may point at an NPC or a ledge. A landing is
	# usable if the player can step away in at least one cardinal direction.
	for direction in [facing, -facing, facing.orthogonal(), -facing.orthogonal()]:
		player.global_position = start
		player.velocity = Vector3.ZERO
		await physics_frame
		player.debug_move = direction
		var grounded := player.is_on_floor()
		for tick in roundi(hz * 0.28):
			await physics_frame
			grounded = grounded or player.is_on_floor()
		player.debug_move = Vector2.ZERO
		var delta := player.global_position - start
		if grounded and player.controls_enabled and Vector2(delta.x, delta.z).dot(direction) > MIN_DISTANCE:
			return true
	return false
