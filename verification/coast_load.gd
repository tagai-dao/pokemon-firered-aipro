extends SceneTree
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var failed := 0
	var directory := "res://scripts/coast/"
	for file in DirAccess.get_files_at(directory):
		if file.ends_with(".gd"):
			var script := load(directory+file) as GDScript
			if script==null or not script.can_instantiate():
				print("COAST_LOAD_FAIL ",file)
				failed+=1
	print("COAST_LOAD_DONE failures=",failed)
	quit(1 if failed else 0)
