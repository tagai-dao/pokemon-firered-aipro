extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print("OK " if ok else "FAILED ", label)
	if not ok:
		failures += 1

func hold(action: String, frames: int) -> void:
	Input.action_press(action)
	for i in frames:
		await process_frame
	Input.action_release(action)
	await process_frame

func run() -> void:
	var _world = load("res://scenes/world/overworld.tscn")
	var game = root.get_node("Game")
	var debug = root.get_node("Debug")
	debug.no_encounters = true
	debug.no_trainers = true
	load("res://scripts/state/save_game.gd").enabled = false
	await game.start_checkpoint("mount")
	game.flags["wounded_tutorial_potions"] = true
	await create_timer(1.0).timeout
	var player = game.get_player()
	var mask: int = player.collision_mask
	check(not player.mount_up(-1) and player.riding_slot() == -1, "invalid slot rejected")
	var buddy = await game.send_out(1, player.global_position + Vector3.LEFT)
	if not is_instance_valid(buddy) or not player.mount_up(1):
		printerr("FAILED mount from active companion")
		quit(1)
		return
	check(not buddy.visible and not buddy.is_physics_processing(), "companion hidden and direct physics processing suspended")
	check(not player.mount_up(0) and player.riding_slot() == 1, "second ride blocked")
	var start: Vector3 = player.global_position
	await hold("move_up", 60)
	var distance := start.distance_to(player.global_position)
	print("RIDE distance=", distance, " hidden_gap=", buddy.global_position.distance_to(player.global_position))
	check(distance > 7.0 and player.mount.uses_model(), "mounted 3D movement")
	await hold("ride", 1)
	check(player.riding_slot() == -1 and player.mount == null and player.collision_mask == mask, "ride input dismounts")
	check(buddy.visible and buddy.is_physics_processing(), "companion restored")
	var gap: float = buddy.global_position.distance_to(player.global_position)
	print("RIDE gap=", gap)
	check(gap < 2.5, "companion appears near rider")
	var parked: Vector3 = player.global_position
	check(player.mount_up(1), "remount")
	check(parked.distance_to(player.global_position) < 2.5, "remount does not teleport backwards")
	player.stow_mount()
	check(player.riding_slot() == -1 and buddy.visible and buddy.is_physics_processing(), "stow restores companion")
	print("RIDE failures=", failures)
	await preload("compact.gd").settle(self)
	quit(0 if failures == 0 else 1)
