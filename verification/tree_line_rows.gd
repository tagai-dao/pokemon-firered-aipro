extends "res://scripts/world/world_builder.gd"
var reference := false

func _ready() -> void:
	pass

func _model_width(id: String, size: float) -> float:
	var width := super._model_width(id, size)
	if reference:
		_hedge_card = AABB()
	return width
