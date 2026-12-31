extends SceneTree
## Emit building -> zone dependencies with the exact runtime lot selector.
## With no --map-out= argument, verify the committed manifest.
const FAMILIES:=["observatory","museum","clinic","teahouse","apricot","arena","qing","song","academy","ajisai"]

func _initialize()->void:
	call_deferred("_run")

func _run()->void:
	var houses=load("res://scripts/coast/courtyard.gd")
	var districts=load("res://scripts/coast/districts.gd")
	var plaza=load("res://scripts/coast/arcade.gd")
	var required:={}
	var count:=0
	for key in FAMILIES:required[key]=[]
	for file in DirAccess.get_files_at("res://data/maps"):
		if not file.ends_with(".json"):continue
		var town:=file.get_basename()
		if town not in districts.TOWNS and town not in districts.GUARDED:continue
		var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/"+file))
		for spec in data.get("buildings",[]):
			if not spec.has("id") or not spec.has("model") or plaza.accepts(town,spec):continue
			var design:Dictionary=houses.plan(town,spec)
			var family:String=design.tag
			if family not in required:continue
			count+=1
			if town not in required[family]:required[family].append(town)
			if not design.parcel and family in ["qing","song","observatory","academy","museum","arena"] and town not in required.ajisai:required.ajisai.append(town)
	for key in required:
		required[key].sort()
		if required[key].is_empty():
			push_error("No consumers for "+key)
			quit(1)
			return
	var filename:="res://../server/coast-regions.json"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--map-out="):
			filename=arg.get_slice("=",1)
			var fh:=FileAccess.open(filename,FileAccess.WRITE)
			fh.store_string(JSON.stringify(required,"  ",true)+"\n")
			fh.close()
	print("FACADE PLAN ",count," plots, ",required.size()," shared groups")
	if JSON.parse_string(FileAccess.get_file_as_string(filename))!=required:
		push_error("Refresh server/coast-regions.json with --map-out=")
		quit(1)
		return
	quit(0)
