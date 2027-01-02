class_name WebRegion
extends RefCounted

static var mounted := {}

static func available(key: String) -> bool:
	if not OS.has_feature("web"):
		return false
	var window := JavaScriptBridge.get_interface("window")
	return window != null and window.aiproRegionStatus != null and window.aiproRegions != null and window.aiproRegions[key] != null

static func prefetch(key: String) -> void:
	if mounted.has(key) or not OS.has_feature("web"):
		return
	var window := JavaScriptBridge.get_interface("window")
	if not window or not window.aiproPrefetchRegion:
		return
	if window.aiproRegionDependencies:
		var dependencies = window.aiproRegionDependencies(key)
		for i in int(dependencies.length):
			var dep := str(dependencies[i])
			if not mounted.has(dep):
				window.aiproPrefetchRegion(dep)
	window.aiproPrefetchRegion(key)

# Confirmed destinations use the demand queue even on mobile. Optional
# downloads (presentation, nearby scenery) must never raise a blocking retry.
static func request_destination(key: String, optional := false) -> void:
	if mounted.has(key) or not available(key):
		return
	var window := JavaScriptBridge.get_interface("window")
	window.aiproRegionStatus(key, optional)
	if window.aiproRegionDependencies:
		var deps = window.aiproRegionDependencies(key)
		for i in int(deps.length):
			var dep := str(deps[i])
			if not mounted.has(dep):
				window.aiproRegionStatus(dep, optional)


# A positive deadline is shared by the pack and all its dependencies.
# A zero deadline keeps required map transitions pending through manual retry.
static func ensure(key: String, optional := false, deadline_ms := 0) -> bool:
	if mounted.has(key) or not OS.has_feature("web"):
		return true
	var window := JavaScriptBridge.get_interface("window")
	if not window or not window.aiproRegionStatus:
		return true
	var deps: Array[String] = []
	if window.aiproRegionDependencies:
		var dependencies = window.aiproRegionDependencies(key)
		for i in int(dependencies.length):
			var dep := str(dependencies[i])
			deps.append(dep)
			if not mounted.has(dep):
				window.aiproRegionStatus(dep, optional)
	window.aiproRegionStatus(key, optional)
	for dep in deps:
		if not await ensure(dep, optional, deadline_ms):
			return false
	var tree := Engine.get_main_loop() as SceneTree
	while not mounted.has(key):
		var status := str(window.aiproRegionStatus(key, optional))
		if status == "bundled":
			mounted[key] = true
		elif status == "ready":
			if ProjectSettings.load_resource_pack("/index-" + key + ".pck", false):
				mounted[key] = true
			else:
				window.aiproRegionFailed(key)
				if optional:
					return false
		elif optional and (status == "failed" or (deadline_ms > 0 and Time.get_ticks_msec() >= deadline_ms)):
			return false
		if not mounted.has(key):
			await tree.process_frame
	return true
