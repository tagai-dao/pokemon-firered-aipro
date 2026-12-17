class_name WebRegion
extends RefCounted

static var mounted := {}

static func available(key: String) -> bool:
	if not OS.has_feature("web"):
		return false
	var window := JavaScriptBridge.get_interface("window")
	return window.aiproRegionStatus != null and window.aiproRegions[key] != null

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

static func ensure(key: String) -> void:
	if mounted.has(key) or not OS.has_feature("web"):
		return
	var window := JavaScriptBridge.get_interface("window")
	if not window.aiproRegionStatus:
		return
	# Native Studio packs keep shared model kits separate. Kick off all
	# dependencies and the target pack in parallel, then mount dependencies
	# before the requesting area's scenes resolve their resources.
	var deps: Array[String] = []
	if window.aiproRegionDependencies:
		var dependencies = window.aiproRegionDependencies(key)
		for i in int(dependencies.length):
			var dep := str(dependencies[i])
			deps.append(dep)
			if not mounted.has(dep):
				window.aiproRegionStatus(dep)
	window.aiproRegionStatus(key)
	for dep in deps:
		await ensure(dep)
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
