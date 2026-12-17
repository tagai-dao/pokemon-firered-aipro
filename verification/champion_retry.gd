extends SceneTree
func _initialize():
	call_deferred("run")
func run():
	var net = load("res://scripts/league/league_net.gd")
	var q = [{"team":[]},{"_owner":"b","team":[]},{"_owner":"a","team":[]},{"_owner":"a","_submission":"pending","team":[{"stats":{}}]}]
	root.get_node("Game").flags["hof_upload_queue"] = q
	var cloud = load("res://scripts/state/cloud_saves.gd")
	cloud.account = "a"
	var attempts = []
	var uploads = []
	var upload = func(slot):
		uploads.append(slot)
		return 204
	var submit = func(owner):
		attempts.append(await net.retry_one(owner))
	cloud.viewing = true
	await cloud._retry_pending(submit, false, upload)
	cloud.viewing = false
	await cloud._retry_pending(submit, false, upload)
	cloud.account = ""
	await cloud._retry_pending(submit, false, upload)
	if attempts.size() != 1 or not uploads.is_empty():
		print("CHAMPION_RETRY false")
		quit(1)
		return
	var result = attempts[0]
	var ok = result.get("_why") == "old" and q.size()==3 and q[1]._owner=="b" and q[2]._submission=="pending"
	net._sending.pending = true
	result = await net.retry_one("a")
	ok = ok and result.get("_why")=="busy"
	net._sending.clear()
	result = await net.retry_one("a")
	ok = ok and result._status==0 and q.size()==3 and net._sending.is_empty()
	q.push_front({"_owner":"a","team":[null]})
	result = await net.retry_one("a")
	ok = ok and result.get("_why")=="old" and q.size()==3
	print("CHAMPION_RETRY ",ok)
	quit(0 if ok else 1)
