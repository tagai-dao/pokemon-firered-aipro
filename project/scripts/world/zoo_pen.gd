extends Node3D





@export var species: = ""
@export var level: = 5
@export var count: = 1
@export var radius: = 4.0
@export var lines: = PackedStringArray()
var mons: Array = []


func _ready() -> void :
	for i in count:
		preload("res://scripts/world/spawn_queue.gd").push(_spawn_one.bind(i))


func _spawn_one(i: int) -> void :
	if not is_inside_tree() or is_queued_for_deletion():
		return
	var a: = TAU * (float(i) + randf() * 0.6) / float(maxi(count, 1))
	var off: = Vector3(cos(a), 0.0, sin(a)) * radius * (0.25 if count > 1 else 0.0) * (1.0 + randf())
	var m = preload("res://scripts/stats/mon.gd").create(species, level)
	var c: Creature = Encounters.spawn_mon(m, get_parent(), global_position + off, false, Creature.Behaviour.PASSIVE)
	c.wander_radius = radius * 0.5
	c.add_to_group("npc")
	c.label.visible = false
	c.talk_lines = PackedStringArray([species.to_upper() + ": " + species.substr(0, 4).to_lower() + "!"]) + lines
	mons.append(c)
