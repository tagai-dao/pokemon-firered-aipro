extends RefCounted



# Godot 4.7: compiling GDScript preload()s from a threaded PackedScene can
# leak LoadTokens at shutdown (godotengine/godot#120661). Prime just the
# scripts on the main thread. Keep models, images and the scene asynchronous.
# The caller holds the result only until the PackedScene takes ownership.
static func prime_scene_scripts(path: String) -> Array[Resource]:
	var hold: Array[Resource] = []
	if not path.ends_with(".tscn") or not OS.has_feature("threads") or ResourceLoader.has_cached(path):
		return hold
	var version := Engine.get_version_info()
	if version.major != 4 or version.minor != 7:
		return hold
	var tree := Engine.get_main_loop() as SceneTree
	var budget := Time.get_ticks_usec()
	var visited := {}
	var stack: Array[String] = [path]
	while not stack.is_empty():
		var scene: String = stack.pop_back()
		if visited.has(scene) or ResourceLoader.has_cached(scene):
			continue
		visited[scene] = true
		for desc in ResourceLoader.get_dependencies(scene):
			var file := desc.split("::")[-1]
			if file.ends_with(".tscn"):
				stack.append(file)
			elif file.ends_with(".gd") and not visited.has(file):
				visited[file] = true
				var code: Resource = load(file)
				if code: hold.append(code)
			if tree and Time.get_ticks_usec()-budget > 4700:
				await tree.process_frame
				budget = Time.get_ticks_usec()
	return hold


static func resource(path: String) -> Resource:
	if not ResourceLoader.exists(path):
		return null
	if ResourceLoader.has_cached(path):
		return ResourceLoader.get_cached_ref(path)
	var tree: = Engine.get_main_loop() as SceneTree
	if tree == null or not OS.has_feature("threads"):
		return load(path)
	var _code := await prime_scene_scripts(path)
	var status: = ResourceLoader.load_threaded_get_status(path)
	if status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		if ResourceLoader.load_threaded_request(path) != OK:
			return null
	while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await tree.process_frame
	if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
		return ResourceLoader.load_threaded_get(path)
	if ResourceLoader.has_cached(path):
		return ResourceLoader.get_cached_ref(path)
	return null


static func cpu(work: Callable) -> Variant:
	var tree: = Engine.get_main_loop() as SceneTree
	if tree == null or not OS.has_feature("threads"):
		return work.call()
	var result: = {"value": null}
	var task: = WorkerThreadPool.add_task(_run.bind(work, result))
	while not WorkerThreadPool.is_task_completed(task):
		await tree.process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	return result.value


static func _run(work: Callable, result: Dictionary) -> void :
	result.value = work.call()





static var _orphan_paths: Array[String] = []
static var _orphan_tasks: Array[int] = []


static func abandon(paths: Array, tasks: Array = []) -> void :
	for p in paths:
		_orphan_paths.append(String(p))
	for t in tasks:
		_orphan_tasks.append(int(t))



# Shutdown can arrive in the middle of streaming. Waiting for another
# process_frame in _exit_tree is unsafe: the scene tree may never tick again.
# Each acquired request needs one matching get, including shared paths.
static func finish_abandoned() -> void:
	for task in _orphan_tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	_orphan_tasks.clear()
	for path in _orphan_paths:
		if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			ResourceLoader.load_threaded_get(path)
	_orphan_paths.clear()


static func release_abandoned() -> void :
	var tree: = Engine.get_main_loop() as SceneTree
	while not _orphan_paths.is_empty() or not _orphan_tasks.is_empty():
		for i in range(_orphan_tasks.size() - 1, -1, -1):
			if WorkerThreadPool.is_task_completed(_orphan_tasks[i]):
				WorkerThreadPool.wait_for_task_completion(_orphan_tasks[i])
				_orphan_tasks.remove_at(i)
		for i in range(_orphan_paths.size() - 1, -1, -1):
			var st: = ResourceLoader.load_threaded_get_status(_orphan_paths[i])
			if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				continue
			if st == ResourceLoader.THREAD_LOAD_LOADED:
				ResourceLoader.load_threaded_get(_orphan_paths[i])
			_orphan_paths.remove_at(i)
		if (_orphan_paths.is_empty() and _orphan_tasks.is_empty()) or tree == null:
			return
		await tree.process_frame
