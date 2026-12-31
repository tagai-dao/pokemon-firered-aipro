extends SceneTree
## Resolve every project script through the installed resource remaps,
## including optional rooms, menus and battle branches outside the test route.
var faults:=0
var scripts:=PackedStringArray()
var visited:={}
var tracked:=0
var remapped:=0

func _initialize()->void:
	call_deferred("_scan")

func _list(base:String)->void:
	if visited.has(base):return
	visited[base]=true
	for part in DirAccess.get_directories_at(base):
		_list(base.path_join(part))
	for name in DirAccess.get_files_at(base):
		var file:=name.trim_suffix(".remap")
		if file.ends_with(".gd"):
			scripts.append(base.path_join(file))
			if name!=file:remapped+=1

func _scan()->void:
	_list("res://scripts")
	scripts.sort()
	for path in scripts:
		var script=load(path)
		if not script is GDScript:
			faults+=1
			push_error("Cannot resolve "+path)
		if path.contains("/coast/"):tracked+=1
	print("SCAN scripts=",scripts.size()," remapped=",remapped," coast=",tracked," failures=",faults)
	if tracked<80 or scripts.size()<300:faults+=1
	quit(0 if faults==0 else 1)
