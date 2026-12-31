extends "player_views.gd"
class_name AiproOffscreen
## Studio-only test entry, injected into a temporary copy of the initial pack.
## Let the unchanged region streamer pull dependencies as each town is visited.
## No models, materials or town packs are loaded by the test entry.
func _initialize()->void:
	DirAccess.make_dir_recursive_absolute("user://proof")
	var browser:=JavaScriptBridge.get_interface("window")
	if browser.aiproStagedWorld!=true:
		push_error("Expected a streamed Web build")
		return
	browser.aiproRequireWorld()
	while browser.aiproWorldReady!=true:
		await process_frame
	if not ProjectSettings.load_resource_pack("/index-world.pck",false):
		push_error("World could not be mounted")
		return
	OS.set_meta(&"aipro_world_loaded",true)
	browser.aiproWorldMounted()
	print("STUDIO_WORLD_MOUNTED")
	super()

func _boot()->void:
	super()
	# Inventory by name. Future buildings have no .glb.import file mounted yet.
	var names:=FileAccess.get_file_as_string("res://verification/stream_targets.txt")
	for key in names.split("\n",false):
		audit.desired[key]=true
	print("STREAM_TARGETS ",audit.desired.size())
