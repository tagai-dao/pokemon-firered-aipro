extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var fixture = load("res://../verification/cloud_conflict_case.gd").new()
	root.add_child(fixture)
