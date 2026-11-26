extends RefCounted
## Scene helpers used by the move and capture-ball preview rooms in the release.

static func reset_party(members: Array) -> void:
	Game.party = members
	Game.party_changed.emit()

static func environment(parent: Node3D) -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50, -30, 0)
	parent.add_child(light)
	var sky := WorldEnvironment.new()
	sky.environment = preload("res://resources/look/interior_env.tres")
	parent.add_child(sky)

static func ground(parent: Node3D, size: Vector2) -> void:
	var floor_node := CSGBox3D.new()
	floor_node.size = Vector3(size.x, 0.2, size.y)
	floor_node.position.y = -0.1
	floor_node.use_collision = true
	parent.add_child(floor_node)

static func spawn(parent: Node3D, species: String, level: int, at: Vector3, mon: RefCounted, wild: bool) -> Creature:
	var actor: Creature = preload("res://scenes/creature.tscn").instantiate()
	actor.species = species
	actor.level = level
	actor.mon = mon
	actor.position = at
	parent.add_child(actor)
	if not wild:
		actor.mode = Creature.Mode.IDLE
	return actor

static func camera_rig(parent: Node3D, target: Node3D, pitch: float, distance: float) -> Node3D:
	var rig := preload("res://scripts/camera_rig.gd").new()
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	rig.add_child(camera)
	rig.target_path = NodePath("../" + str(target.name))
	rig.pitch_deg = pitch
	rig.distance = distance
	parent.add_child(rig)
	return rig
