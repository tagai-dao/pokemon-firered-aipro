extends SceneTree

var SaveGame
var Cloud

var failures := 0

func check(condition: bool, label: String) -> void:
	print("%s: %s" % ["PASS" if condition else "FAIL", label])
	if not condition:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	SaveGame = load("res://scripts/state/save_game.gd")
	Cloud = load("res://scripts/state/cloud_saves.gd")
	var original_path: String = SaveGame.path
	var original_slot: int = SaveGame.slot
	var original_legacy_path: String = SaveGame.legacy_path
	var temp_dir := OS.get_environment("TMPDIR").path_join("cloud-saves-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.make_dir_recursive_absolute(temp_dir) != OK:
		printerr("FAIL: could not create temporary directory")
		quit(1)
		return
	SaveGame.path = temp_dir.path_join("save.json")
	SaveGame.legacy_path = ""
	SaveGame.set_slot(0)
	var target_path: String = SaveGame.slot_path(1)
	var old_content := '{"old_save":true}'
	var file := FileAccess.open(target_path, FileAccess.WRITE)
	if file == null:
		printerr("FAIL: could not create target save")
		failures += 1
	else:
		file.store_string(old_content)
		file.close()
		var snapshot := {"save_schema": 1, "scene": "res://scenes/world/overworld.tscn", "state": {"test_marker": "restored"}}
		check(Cloud.protected_restore(1, snapshot), "valid restore succeeds")
		var written: Variant = JSON.parse_string(FileAccess.get_file_as_string(target_path))
		check(written is Dictionary and written.get("state", {}).get("test_marker") == "restored", "snapshot written to target slot")
		check(FileAccess.file_exists(target_path + ".before-restore") and FileAccess.get_file_as_string(target_path + ".before-restore") == old_content, "existing target backed up")
		check(SaveGame.slot == 0, "successful restore preserves active slot")
		SaveGame.set_slot(0)
		check(not Cloud.protected_restore(1, {"save_schema": 999, "scene": snapshot.scene, "state": {}}), "incompatible restore fails")
		check(SaveGame.slot == 0, "failed restore preserves active slot")
		check(not Cloud.protected_restore(1, {"save_schema": 1, "scene": "res://missing-scene.tscn", "state": {}}), "missing scene restore fails")
		check(SaveGame.slot == 0, "missing scene preserves active slot")
	SaveGame.path = original_path
	SaveGame.legacy_path = original_legacy_path
	SaveGame.set_slot(original_slot)
	for name in DirAccess.get_files_at(temp_dir):
		if DirAccess.remove_absolute(temp_dir.path_join(name)) != OK:
			printerr("FAIL: could not clean up temporary file: " + name)
			failures += 1
	if DirAccess.remove_absolute(temp_dir) != OK:
		printerr("FAIL: could not remove temporary directory")
		failures += 1
	print("RESULT: %s (%d failure(s))" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures else 0)
