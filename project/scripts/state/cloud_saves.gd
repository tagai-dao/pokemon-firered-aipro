extends RefCounted

# Account-specific paths are assigned by the hosted title screen before binding.
static var account := ""
static var busy := {}
static var timer: Timer
static var viewing := false

static func bind(player: String) -> void:
	account = player
	if not is_instance_valid(timer):
		timer = Timer.new()
		Net.add_child(timer)
		timer.timeout.connect(retry)
		timer.start(30)

static func read(path: String) -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.load(path)
	return cfg

static func store(path: String, cfg: ConfigFile) -> bool:
	var tmp := path + ".tmp"
	return cfg.save(tmp) == OK and DirAccess.rename_absolute(tmp, path) == OK

static func settings_path() -> String:
	return SaveGame.path + ".cloud.cfg"

static func option(key: String, fallback: Variant) -> Variant:
	return read(settings_path()).get_value("device", key, fallback)

static func set_option(key: String, value: Variant) -> bool:
	var cfg := read(settings_path())
	cfg.set_value("device", key, value)
	return store(settings_path(), cfg)

static func meta_path(slot: int) -> String:
	return SaveGame.slot_path(slot) + ".sync.cfg"

static func digest(snapshot: Dictionary) -> String:
	var content := snapshot.duplicate()
	for key in ["saved_at", "saved_at_ms", "game_version", "aipro_slot", "save_schema"]:
		content.erase(key)
	return JSON.stringify(content).sha256_text()

static func url(query: String) -> String:
	return "/api/saves?" + query + "&account=" + account

static func request_id() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()

static func error_text(code: int) -> String:
	match code:
		0: return "Connection unavailable. Local saves are available."
		401, 403: return "Sign in again with this save's account."
		409: return "Cloud progress changed. Compare both saves before uploading."
		413: return "This save exceeds the cloud backup size limit."
		_: return "Cloud backup unavailable. Try again later."

static func record(slot: int, revision: int, snapshot: Dictionary) -> bool:
	var p := meta_path(slot)
	var cfg := read(p)
	cfg.set_value("cloud", "revision", revision)
	cfg.set_value("cloud", "digest", digest(snapshot))
	if cfg.has_section("queue"):
		cfg.erase_section("queue")
	return store(p, cfg)

static func enqueue(slot: int, snapshot: Dictionary) -> bool:
	if snapshot.is_empty():
		return false
	var p := meta_path(slot)
	var cfg := read(p)
	if cfg.has_section_key("queue", "request"):
		cfg.set_value("queue", "next", snapshot)
	else:
		var base := int(cfg.get_value("cloud", "revision", 0))
		cfg.set_value("queue", "request", {"revision":base, "snapshot":snapshot, "request_id":request_id()})
	return store(p, cfg)

static func local_only() -> bool:
	return OS.has_feature("web") and JavaScriptBridge.get_interface("window").aiproLocalSaves == true

static func save_notice(device_only: bool, signed_in: bool) -> String:
	if not device_only:
		return "Synced to account."
	return "Saved locally. Use Sync Save above." if signed_in else "Saved locally. Sign in to sync."

static func completed_notice() -> String:
	var device_only := local_only()
	return save_notice(device_only, device_only and JavaScriptBridge.get_interface("window").TagClawPlayer.signedIn == true)

static func automatic() -> bool:
	return bool(option("automatic", true))

static func retry() -> void:
	_retry_pending(preload("res://scripts/league/league_net.gd").retry_hosted, automatic(), flush)

static func _retry_pending(retry_scores: Callable, backup_enabled: bool, upload: Callable) -> void:
	if account.is_empty() or viewing:
		return
	retry_scores.call(account)
	if not backup_enabled:
		return
	for slot in SaveGame.SLOTS:
		if viewing:
			return
		var code: int = await upload.call(slot)
		if slot == SaveGame.slot and code == 200 and is_instance_valid(Game.get_hud()):
			Game.get_hud().show_toast(completed_notice(), 4)

static func flush(slot: int) -> int:
	var p := meta_path(slot)
	if busy.has(p):
		return 202
	var cfg := read(p)
	var request: Dictionary = cfg.get_value("queue", "request", {})
	if request.is_empty():
		return 204
	if cfg.has_section_key("queue", "blocked"):
		return int(cfg.get_value("queue", "blocked"))
	busy[p] = true
	var response: Dictionary = await Net.api.call(HTTPClient.METHOD_POST, url("slot=" + str(slot)), request)
	var code := int(response.code)
	# Both the original commit and an idempotent replay acknowledge exactly one revision.
	if code == 200 and (not response.get("body") is Dictionary or response.body.get("revision") != request.revision + 1):
		code = 0
	cfg = read(p)
	# A second manual save can be queued while the first upload is in flight.
	if code == 200:
		var next: Dictionary = cfg.get_value("queue", "next", {})
		cfg.erase_section("queue")
		cfg.set_value("cloud", "revision", response.body.revision)
		cfg.set_value("cloud", "digest", digest(request.snapshot))
		if not next.is_empty() and digest(next) != digest(request.snapshot):
			cfg.set_value("queue", "request", {"revision":response.body.revision, "snapshot":next, "request_id":request_id()})
		if not store(p, cfg):
			code = 0
		elif cfg.has_section("queue"):
			code = 202
	elif code in [400, 409, 413]:
		cfg.set_value("queue", "blocked", code)
		store(p, cfg)
	busy.erase(p)
	return code

static func protected_restore(slot: int, snapshot: Dictionary) -> bool:
	if not SaveGame.compatible(snapshot) or not ResourceLoader.exists(str(snapshot.get("scene",""))):
		return false
	var source := SaveGame.read_path_for(slot)
	if FileAccess.file_exists(source):
		var backup := SaveGame.slot_path(slot) + ".before-restore"
		if DirAccess.copy_absolute(source, backup + ".tmp") != OK or DirAccess.rename_absolute(backup + ".tmp", backup) != OK:
			return false
	var original := SaveGame.slot
	SaveGame.set_slot(slot)
	if SaveGame.write(snapshot.duplicate(true)):
		return true
	SaveGame.set_slot(original)
	return false

# Summaries are display-only. Continue always retrieves the full snapshot and revision.
static func menu_slots(local: Array, reply: Dictionary) -> Array:
	var slots := local.duplicate()
	var rows: Variant = reply.get("body", {}).get("slots") if reply.get("body") is Dictionary else null
	if reply.get("code") != 200 or not rows is Array:
		for i in slots.size():
			if slots[i].is_empty():
				slots[i] = {"cloud_status":"checking" if reply.get("code") == -1 else "retry"}
		return slots
	for row in rows:
		if not row is Dictionary:
			continue
		var i := int(row.get("slot", -1))
		if i >= 0 and i < slots.size() and slots[i].is_empty():
			slots[i] = {"cloud_status":"ready", "location":str(row.get("location","KANTO"))}
	return slots
