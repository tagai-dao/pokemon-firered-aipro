extends Node


const Dex: = preload("res://scripts/dex.gd")
const SCHEMA: = 1

const RULES_REVISION: = 1
const CONDITIONS: = ["burn", "poison", "leech", "sleep", "freeze", "paralysis", "confusion"]
static var _data_hash: = ""

var context: = {}
var actors: = {}
var move_rows: = {}
var matchups: = {}
var move_matchups: = {}
var _mons: = {}
var _bodies: = {}
var _status_sources: = {}
var _cast_hits: = {}
var _cast_misses: = {}
var _started: = false
var _active: = false
var _finished: = false
var _connected: = false
var _sim_s: = 0.0


func begin(props: Dictionary, player_team: Array, opponent_team: Array, offered: Array) -> void :
	context = props.duplicate(true)
	context.merge({"balance_schema": SCHEMA, "balance_rules_revision": RULES_REVISION, 
		"balance_data_hash": data_hash()}, true)

	context["offered_species"] = offered.map( func(d): return String(d.species))
	context["player_team"] = player_team.map( func(m): return String(m.species))
	context["opponent_team"] = opponent_team.map( func(m): return String(m.species))
	for side in ["player", "opponent"]:
		var team: Array = player_team if side == "player" else opponent_team
		for i in team.size():
			var mon: RefCounted = team[i]
			var id: = "%s_%d" % [side, i + 1]
			_mons[mon.get_instance_id()] = id
			var row: = _counters().merged({"actor_id": id, "side": side, "slot": i + 1, 
				"species": String(mon.species), "level": int(mon.level), "nature": String(mon.nature), 
				"ability": String(mon.ability), "types": mon.types.duplicate(), "move_ids": mon.moves.duplicate(), 
				"start_hp": int(mon.hp), "max_hp": int(mon.max_hp), "start_pp": float(mon.pp), 
				"deployments": 0, "faints": 0, "active_s": 0.0, "controlled_s": 0.0, 
				"disabled_s": 0.0, "exhausted_s": 0.0, "airborne_s": 0.0, "transformed_s": 0.0, 
				"damage_taken": 0, "self_damage": 0, "environment_damage": 0, "healing_received": 0, 
				"_mon": mon})
			for stat in ["hp", "atk", "def", "spa", "spd", "spe"]:
				row["stat_" + stat] = int(mon.stats.get(stat, 0))
				row["iv_" + stat] = int(mon.ivs.get(stat, 0))
				row["ev_" + stat] = int(mon.evs.get(stat, 0))
			for condition in CONDITIONS:
				row[condition + "_s"] = 0.0
			actors[id] = row
			for move_id in mon.moves:
				_move(id, String(move_id))
	Battle.combatant_joined.connect(join)
	Game.battle_started.connect(_on_started)
	Game.battle_ended.connect(_on_ended)
	Moves.move_used.connect(_on_cast)
	Moves.move_released.connect(_on_release)
	Moves.hit_landed.connect(_on_hit)
	Moves.accuracy_failed.connect(_on_miss)
	Moves.effect_applied.connect(_on_effect)
	_connected = true


static func data_hash() -> String:
	if _data_hash == "":
		var parts: Array[String] = []
		for path in ["species", "moves", "types", "abilities", "daily_roster", "ai_brains", "pmd_anims"]:
			parts.append(FileAccess.get_file_as_string("res://data/%s.json" % path).sha256_text())
		_data_hash = "|".join(parts).sha256_text()
	return _data_hash


func _counters() -> Dictionary:
	return {"casts": 0, "releases": 0, "hit_events": 0, "hit_casts": 0, 
		"accuracy_miss_events": 0, "accuracy_miss_casts": 0, "critical_hit_events": 0, 
		"immune_contacts": 0, "super_effective_contacts": 0, "resisted_contacts": 0, 
		"damage_dealt": 0, "direct_damage": 0, "dot_damage": 0, "damage_pct_dealt": 0.0, 
		"kos": 0, "healing": 0, "pp_spent": 0.0, "fatigue_spent": 0.0, 
		"statuses_inflicted": 0, "stages_raised": 0, "stages_lowered": 0, "screens_applied": 0}


func _id(body: Node) -> String:
	if not is_instance_valid(body) or body.mon == null:
		return ""
	return String(_mons.get(body.mon.get_instance_id(), ""))


func join(body: Node) -> void :
	var id: = _id(body)
	if id == "" or _bodies.has(body.get_instance_id()):
		return
	_bodies[body.get_instance_id()] = weakref(body)
	actors[id].deployments += 1
	body.damage_applied.connect(_on_damage.bind(body))
	body.healing_applied.connect(_on_heal.bind(body))
	body.fainted.connect(_on_faint)


func _on_started(_fighter, _foe) -> void :
	if _started or _finished:
		return
	_started = true
	_active = true
	Analytics.track("daily_balance_started", context)
	for row: Dictionary in actors.values():
		Analytics.track("daily_balance_loadout", context.merged(_public(row)))
	Analytics.flush.call_deferred()


func _on_ended(_result: String) -> void :
	_active = false


func _physics_process(delta: float) -> void :
	if not _active or not Battle.in_battle or Battle._ending or Battle._intro or Battle._battle_paused or get_tree().paused:
		return
	sample(delta * Battle.speed)



func sample(seconds: float) -> void :
	_sim_s += seconds
	var live: Array[Node] = []
	for ref in _bodies.values():
		var body: Node = ref.get_ref()
		if not is_instance_valid(body) or not body.alive() or not (Battle.allies.has(body) or Battle.wild == body):
			continue
		live.append(body)
		var row: Dictionary = actors[_id(body)]
		row.active_s += seconds
		if body == Battle.partner:
			row.controlled_s += seconds
		if not body.can_act():
			row.disabled_s += seconds
		if body.stamina < 0.0:
			row.exhausted_s += seconds
		if body.is_airborne():
			row.airborne_s += seconds
		if body.transformed_species != "":
			row.transformed_s += seconds
		if body.status in CONDITIONS:
			row[body.status + "_s"] += seconds
		if body.combat.confusion_t > 0.0:
			row.confusion_s += seconds
	for a in live:
		for b in live:
			var aid: = _id(a)
			var bid: = _id(b)
			if actors[aid].side != actors[bid].side:
				var matchup: = _matchup(aid, bid)
				matchup.exposure_s += seconds


func _move(actor: String, move_id: String) -> Dictionary:
	var key: = actor + ":" + move_id
	if not move_rows.has(key):
		var data: = Dex.move_for(move_id, String(actors[actor].species))
		move_rows[key] = _counters().merged({"actor_id": actor, "move_id": move_id, 
			"equipped": move_id in actors[actor].move_ids, "move_type": String(data.get("type", "")), 
			"category": String(data.get("category", "")), "kind": String(data.get("kind", "")), 
			"power": float(data.get("power", 0)), "accuracy": float(data.get("accuracy", 0)), 
			"prepare": Dex.prepare_time(data) if not data.is_empty() else 0.0, 
			"cooldown": Dex.cooldown(data) if not data.is_empty() else 0.0, "transformed_casts": 0})
	return move_rows[key]


func _matchup(actor: String, target: String) -> Dictionary:
	var key: = actor + ":" + target
	if not matchups.has(key):
		matchups[key] = _counters().merged({"actor_id": actor, "target_id": target, "exposure_s": 0.0})
	return matchups[key]


func _move_matchup(actor: String, target: String, move_id: String) -> Dictionary:
	var key: = actor + ":" + move_id + ":" + target
	if not move_matchups.has(key):
		move_matchups[key] = _counters().merged({"actor_id": actor, "target_id": target, "move_id": move_id})
	return move_matchups[key]


func _increment(rows: Array, key: String, value: float = 1) -> void :
	for row: Dictionary in rows:
		row[key] = row.get(key, 0) + value


func _rows(actor: String, move_id: String, target: = "") -> Array:
	var rows: Array = [actors[actor], _move(actor, move_id)]
	if target != "" and actors[actor].side != actors[target].side:
		rows.append(_matchup(actor, target))
		rows.append(_move_matchup(actor, target, move_id))
	return rows


func _on_cast(user: Node, move: Dictionary) -> void :
	var actor: = _id(user)
	if not _active or actor == "":
		return
	var rows: = _rows(actor, String(move.id), _id(user.opponent))
	_increment(rows, "casts")
	_increment(rows, "pp_spent", Dex.pp_cost(move))
	_increment(rows, "fatigue_spent", Dex.fatigue(move))
	_increment(rows, "cast_hp_pct_sum", 100.0 * user.hp / maxi(1, int(user.max_hp)))
	if user.hp * 4 <= user.max_hp:
		_increment(rows, "low_hp_casts")
	_increment(rows, "effective_prepare_sum_s", Dex.prepare_time(move) / maxf(user.speed_factor(), 0.001))
	_increment(rows, "effective_cooldown_sum_s", Dex.cooldown(move) / maxf(user.speed_factor(), 0.001))
	if is_instance_valid(user.opponent):
		_increment(rows, "cast_distance_sum_m", user.global_position.distance_to(user.opponent.global_position))
		_increment(rows, "cast_distance_samples")
	if user.transformed_species != "":
		_move(actor, String(move.id)).transformed_casts += 1


func _on_release(user: Node, move: Dictionary) -> void :
	var actor: = _id(user)
	if _active and actor != "":
		_increment(_rows(actor, String(move.id), _id(user.opponent)), "releases")


func _on_miss(user: Node, target: Node, move: Dictionary) -> void :
	var actor: = _id(user)
	if not _active or actor == "":
		return
	var rows: = _rows(actor, String(move.id), _id(target))
	_increment(rows, "accuracy_miss_events")
	_unique_cast(rows, actor, String(move.id), int(move.get("_cast_id", 0)), "accuracy_miss_casts", _cast_misses)


func _unique_cast(rows: Array, actor: String, move_id: String, cast: int, metric: String, seen: Dictionary) -> void :
	if cast <= 0:
		return
	for row: Dictionary in rows:
		var key: = "%s:%s:%d:%s:%s" % [actor, move_id, cast, row.get("actor_id", ""), row.get("target_id", "")]

		key += ":move" if row.has("move_id") else ":actor"
		if not seen.has(key):
			seen[key] = true
			row[metric] += 1


func _on_hit(user: Node, target: Node, info: Dictionary) -> void :
	var actor: = _id(user)
	if not _active or actor == "":
		return
	var move_id: = String(info.get("move", ""))
	var rows: = _rows(actor, move_id, _id(target))
	_increment(rows, "hit_events")
	_unique_cast(rows, actor, move_id, int(info.get("cast_id", 0)), "hit_casts", _cast_hits)
	if bool(info.get("crit", false)):
		_increment(rows, "critical_hit_events")
	var effectiveness: = float(info.get("eff", 1.0))
	if effectiveness == 0.0:
		_increment(rows, "immune_contacts")
	elif effectiveness > 1.0:
		_increment(rows, "super_effective_contacts")
	elif effectiveness < 1.0:
		_increment(rows, "resisted_contacts")


func _on_damage(amount: int, info: Dictionary, target: Node) -> void :
	var victim: = _id(target)
	if not _active or victim == "":
		return
	actors[victim].damage_taken += amount
	var actor: = _id(info.get("source"))
	var move_id: = String(info.get("move", ""))
	var kind: = String(info.get("kind", "other"))
	var dot: = kind in CONDITIONS
	if actor == "" and dot:
		var source: Dictionary = _status_sources.get(victim + ":" + kind, {})
		actor = String(source.get("actor", ""))
		move_id = String(source.get("move", ""))
	if actor == victim or kind in ["confusion", "recoil", "self_destruct"]:
		actors[victim].self_damage += amount
	if actor == "":
		if not dot:
			actors[victim].environment_damage += amount
		return
	if actors[actor].side == actors[victim].side:
		return
	var rows: = _rows(actor, move_id, victim)
	_increment(rows, "damage_dealt", amount)
	_increment(rows, "dot_damage" if dot else "direct_damage", amount)
	_increment(rows, "damage_pct_dealt", 100.0 * amount / maxi(1, int(actors[victim].max_hp)))
	for row: Dictionary in rows:
		row["max_hp_loss"] = maxi(int(row.get("max_hp_loss", 0)), amount)
		row["max_hp_loss_pct"] = maxf(float(row.get("max_hp_loss_pct", 0)), 100.0 * amount / maxi(1, int(actors[victim].max_hp)))
	if target.hp == 0:
		_increment(rows, "kos")


func _on_heal(amount: int, info: Dictionary, body: Node) -> void :
	var actor: = _id(body)
	if not _active or actor == "":
		return
	actors[actor].healing_received += amount
	var move_id: = String(info.get("move", ""))
	if move_id != "":
		_increment(_rows(actor, move_id), "healing", amount)


func _on_faint(body: Node) -> void :
	var actor: = _id(body)
	if _active and actor != "":
		actors[actor].faints += 1


func _on_effect(user: Node, target: Node, move_id: String, effect: String, value: int) -> void :
	var actor: = _id(user)
	var victim: = _id(target)
	if not _active or actor == "" or victim == "":
		return
	var rows: = _rows(actor, move_id, victim)
	if effect.begins_with("status_"):
		_increment(rows, "statuses_inflicted" if actors[actor].side != actors[victim].side else "self_status_applications")
		_increment(rows, effect + "_applications")
		_status_sources[victim + ":" + effect.trim_prefix("status_")] = {"actor": actor, "move": move_id}
	elif effect.begins_with("stage_"):
		_increment(rows, "stages_raised" if value > 0 else "stages_lowered", absi(value))
		_increment(rows, ("self_" if actor == victim else "target_") + ("stages_raised" if value > 0 else "stages_lowered"), absi(value))
		_increment(rows, effect + "_delta", value)
	elif effect == "screen":
		_increment(rows, "screens_applied")
	elif effect == "evasion":
		_increment(rows, "evasion_applications")


func _public(row: Dictionary) -> Dictionary:
	var out: = row.duplicate()
	out.erase("_mon")
	return out


func _actor_props(id: String) -> Dictionary:
	var actor: Dictionary = actors[id]
	return {"actor_id": id, "side": actor.side, "slot": actor.slot, "species": actor.species, 
		"level": actor.level, "side_won": bool(context.get("completed", false)) and ((context.result == "won") == (actor.side == "player")), 
		"active_s": actor.active_s, "controlled_s": actor.controlled_s}


func _target_props(id: String) -> Dictionary:
	var target: Dictionary = actors[id]
	return {"target_id": id, "target_species": target.species, "target_side": target.side, 
		"target_slot": target.slot, "target_max_hp": target.max_hp, "target_level": target.level}


func finish(outcome: String, time_ms: int) -> void :
	if _finished:
		return
	_finished = true
	_active = false
	var result: = "abandoned" if outcome == "aborted" else outcome
	context.merge({"result": result, "completed": result in ["won", "lost"], 
		"time_ms": time_ms, "sim_s": _sim_s, "started": _started, 
		"switches": Battle._an_switches, "jumps": Battle._an_jumps, "items_used": Battle._an_items}, true)
	Analytics.track("daily_balance_finished", context)
	if _started:
		for id: String in actors:
			var row: Dictionary = actors[id]
			var mon: RefCounted = row._mon
			row["end_hp"] = int(mon.hp)
			row["end_hp_pct"] = 100.0 * mon.hp / maxi(1, int(row.max_hp))
			row["end_pp"] = float(mon.pp)
			row["unreleased_casts"] = maxi(0, int(row.casts - row.releases))
			Analytics.track("daily_pokemon_performance", context.merged(_public(row)).merged(_actor_props(id)))
		for row: Dictionary in move_rows.values():
			var props: = context.merged(_public(row)).merged(_actor_props(String(row.actor_id)))
			props["unreleased_casts"] = maxi(0, int(row.casts - row.releases))
			props["has_cast_sample"] = row.casts > 0
			props["damage_per_cast"] = float(row.damage_dealt) / row.casts if row.casts > 0 else 0.0
			props["non_contact_releases"] = maxi(0, int(row.releases - row.hit_casts))
			Analytics.track("daily_move_performance", props)
		for row: Dictionary in matchups.values():
			Analytics.track("daily_matchup_performance", context.merged(row).merged(_actor_props(String(row.actor_id))).merged(_target_props(String(row.target_id))))
		for row: Dictionary in move_matchups.values():
			Analytics.track("daily_move_matchup", context.merged(row).merged(_actor_props(String(row.actor_id))).merged(_target_props(String(row.target_id))))
	_disconnect()
	Analytics.flush.call_deferred()


func _disconnect() -> void :

	if not _connected:
		return
	_connected = false
	for pair in [[Battle.combatant_joined, join], [Game.battle_started, _on_started], 
		[Game.battle_ended, _on_ended], [Moves.move_used, _on_cast], 
		[Moves.move_released, _on_release], [Moves.hit_landed, _on_hit], 
		[Moves.accuracy_failed, _on_miss], [Moves.effect_applied, _on_effect]]:
		if pair[0].is_connected(pair[1]):
			pair[0].disconnect(pair[1])
	for ref in _bodies.values():
		var body: Node = ref.get_ref()
		if is_instance_valid(body):
			body.damage_applied.disconnect(_on_damage.bind(body))
			body.healing_applied.disconnect(_on_heal.bind(body))
			body.fainted.disconnect(_on_faint)


func _exit_tree() -> void :
	_disconnect()
