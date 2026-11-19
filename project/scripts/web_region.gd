class_name WebRegion
extends RefCounted

static var mounted := {}

static func available(key: String) -> bool:
	if not OS.has_feature("web"):
		return false
	var window := JavaScriptBridge.get_interface("window")
	return window.aiproRegionStatus != null and window.aiproRegions[key] != null

static func ensure(key: String) -> void:
	if mounted.has(key) or not OS.has_feature("web"):
		return
	var window := JavaScriptBridge.get_interface("window")
	if not window.aiproRegionStatus:
		return
	var tree := Engine.get_main_loop() as SceneTree
	while not mounted.has(key):
		var status := str(window.aiproRegionStatus(key))
		if status == "bundled":
			mounted[key] = true
		elif status == "ready":
			if ProjectSettings.load_resource_pack("/index-" + key + ".pck", false):
				mounted[key] = true
			else:
				window.aiproRegionFailed(key)
		if not mounted.has(key):
			await tree.process_frame
