extends StaticBody3D







@export var until_flag: = ""
@export var size: = Vector3(6.0, 6.0, 1.0)

var _player: Node3D
var _hit: = false


func _ready() -> void :
	if _lifted():
		queue_free()
		return
	_layer = collision_layer
	var cs: = CollisionShape3D.new()
	var sh: = BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position.y = size.y * 0.5
	add_child(cs)


	var zone: = Area3D.new()
	zone.collision_layer = 0
	zone.collision_mask = 1
	zone.monitorable = false
	var zcs: = CollisionShape3D.new()
	var zsh: = BoxShape3D.new()
	zsh.size = size + Vector3(1.2, 0.0, 1.2)
	zcs.shape = zsh
	zcs.position.y = size.y * 0.5
	zone.add_child(zcs)
	add_child(zone)
	zone.body_entered.connect( func(body: Node):
		if body.is_in_group("player"):
			if until_flag == "night_prologue_done":
				Game.show_night_path(false)
			Analytics.track("blocked_exit_hit", {"wall": until_flag, "zone": SaveGame.location_name()}))




func _process(_delta: float) -> void :
	if _lifted():
		queue_free()
		return


	var fighting: = until_flag.begins_with("static_") and Battle.in_battle\
	and "static_" + String(Battle.get("_static_uid")) == until_flag
	collision_layer = 0 if fighting else _layer


var _layer: = 1


func _lifted() -> bool:
	return until_flag != "" and bool(Game.flags.get(until_flag, false))
