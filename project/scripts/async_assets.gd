extends RefCounted



static func resource(path: String) -> Resource:
	if not ResourceLoader.exists(path):
		return null
	if ResourceLoader.has_cached(path):
		return ResourceLoader.get_cached_ref(path)
	var tree: = Engine.get_main_loop() as SceneTree
	if tree == null or not OS.has_feature("threads"):
		return load(path)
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
