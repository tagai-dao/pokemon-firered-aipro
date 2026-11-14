extends Node




















const Dex: = preload("res://scripts/dex.gd")
const VfxBeam: = preload("res://scripts/vfx_beam.gd")
const ProjectileScript: = preload("res://scripts/projectile.gd")
const StatCalc: = preload("res://scripts/stats/stat_calc.gd")
const StatusRoll: = preload("res://scripts/status_roll.gd")
const Fields: = preload("res://scripts/fields.gd")
const Flail: = preload("res://scripts/flail.gd")
const BodySize: = preload("res://scripts/combat/body_size.gd")
const StreamClash: = preload("res://scripts/stream_clash.gd")
const DashClash: = preload("res://scripts/dash_clash.gd")

signal move_used(user, move)


signal move_released(user, move)
signal hit_landed(user, target, info)
signal move_missed(user, target, move)

signal accuracy_failed(user, target, move)
signal effect_applied(user, target, move_id: String, effect: String, value: int)

var _cast_serial: = 0

signal knocked_out(user, target)



var debug_force_miss: = false

var debug_force_crit: = false

var accuracy_scale: = 1.0


var status_scale: = 1.0


var damage_override = null


var damage_override_target = null


var damage_override_move: = ""


var promo_authored: = false

var dash_clash: Node


func _ready() -> void :
	dash_clash = DashClash.new()
	add_child(dash_clash)



var _cast_gen: = {}
var _anim_played: = {}

static var _data: = {}


static func _json() -> Dictionary:
	if _data.is_empty():
		var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/move_fx.json"))
		_data = parsed if parsed is Dictionary else {}
	return _data



static func fx_roles(mv: Dictionary) -> Dictionary:
	return _json().get("moves", {}).get(String(mv.get("id", "")), {})




func _legacy_fx(mv: Dictionary) -> bool:
	if mv.has("screen") or bool(mv.get("blink", false)) or String(mv.get("id", "")) in Combatant.OTHER_SELF_BUFFS:
		return false
	var roles: = fx_roles(mv)
	return roles.is_empty() or bool(roles.get("legacy", false))



static func status_role(status: String) -> Dictionary:
	return _role(_json().get("status", {}), status)



static func stat_role(stat_k: String, up: bool) -> Dictionary:
	var pair = _json().get("stats", {}).get(stat_k)
	return _role(pair, "up" if up else "down") if pair is Dictionary else {}



static func _role(roles: Dictionary, name: String) -> Dictionary:
	var v = roles.get(name)
	if v is String:
		return {"fx": v}
	return v if v is Dictionary else {}

const MISSABLE: = ["dash", "arc", "multi_arc", "whip", "projectile", "aoe_target", "zone"]

const STATUS_IMMUNE: = {"burn": "fire", "poison": "poison", "paralysis": "electric", "leech": "grass", "freeze": "ice"}
const STAT_NAMES: = {"atk": "Attack", "def": "Defense", "spa": "Sp. Atk", "spd": "Sp. Def", "spe": "Speed", "acc": "Accuracy", "eva": "Evasion"}


func root() -> Node:
	return get_tree().current_scene


func targets_of(user: Node) -> Array:
	var out: Array = []
	if not is_instance_valid(user):
		return out
	for n in get_tree().get_nodes_in_group("combatant"):
		if n != user and is_instance_valid(n) and n.side != user.side and n.alive():
			out.append(n)
	return out






func can_afford(user: Node, id: String, careful: = true) -> bool:
	var mv: = Dex.move(id)
	if mv.is_empty() or user.pp_max < Dex.pp_cost(mv):
		return false
	return not careful or user.stamina >= Dex.fatigue(mv) or randf() < 0.1





func _name_of(user: Node) -> String:
	var m = user.get("mon")
	return m.display_name if m != null else "It"




func _status_say(user: Node, line: String, col: Color, delay: = 0.0) -> void :
	if not is_instance_valid(user):
		return
	if delay <= 0.0:
		Vfx.popup(user.global_position + Vector3(0, 0.8, 0), line, col, 1.0, "status")
		return
	get_tree().create_timer(delay).timeout.connect( func():
		if is_instance_valid(user):
			Vfx.popup(user.global_position + Vector3(0, 0.8, 0), line, col, 1.0, "status"))


func use(user: Node, id: String, feedback: = false) -> bool:
	if Battle.online_guest:
		return false
	if Battle.fight_speed() <= 0.0:
		return false
	SpikeLog.mark("move:%s" % id)
	var mv: = Dex.move_for(id, user.species) if is_instance_valid(user) else {}
	if mv.is_empty() or not is_instance_valid(user):
		return false

	if user.status == "sleep":
		_status_say(user, "%s is fast asleep!" % _name_of(user), Dex.type_color("normal"))
		return false
	if user.status == "freeze":
		_status_say(user, "%s is frozen solid!" % _name_of(user), Dex.type_color("ice"))
		return false
	if not user.can_act():
		return false
	if float(user.move_cd.get(id, 0.0)) > 0.0 or user.gcd_t > 0.0 or user.root_t > 0.0 or user.dash_t > 0.0:
		if feedback:
			Audio.ui("sfx/ui/error")
		return false


	if not user.may_start(mv):
		if feedback:
			Audio.ui("sfx/ui/error")
		return false
	var head: Vector3 = user.global_position + Vector3(0, 0.8, 0)


	if not Battle.online_guest:
		if user.status == "paralysis" and StatusRoll.chance(Combatant.PARALYSIS_SKIP):
			_status_say(user, "%s is Paralyzed!" % _name_of(user), Dex.type_color("electric"))
			_status_say(user, "It can't move!", Dex.type_color("electric"), 0.3)
			Vfx.status_action_blocked(user)
			return false
		if user.confusion_t > 0.0 and StatusRoll.chance(Combatant.CONFUSION_SELF):
			_status_say(user, "%s is Confused!" % _name_of(user), Dex.type_color("psychic"))
			user.combat.confuse_self_hit()
			_status_say(user, "It hit itself!", Dex.type_color("psychic"), 0.3)
			return false
	var cost: = Dex.pp_cost(mv)
	var tired: = Dex.fatigue(mv)
	if user.pp_max < cost:
		if feedback:
			Audio.ui("sfx/ui/error")
			Vfx.popup(head, "Not enough PP!", Color(1, 0.6, 0.4))
		return false

	user.pp_max -= cost
	user.stamina = minf(user.stamina - tired, user.pp_max)
	var exhausted: bool = user.stamina < 0.0
	if user.mon:
		user.mon.pp = user.pp_max
	user.combat.check_held_berry()

	var cooldown_gen: int = user.combat.begin_move_cooldown(id, mv)

	var _uk: = user.get_instance_id()
	_cast_gen[_uk] = int(_cast_gen.get(_uk, 0)) + 1
	mv = mv.duplicate()
	_cast_serial += 1
	mv["_cast_id"] = _cast_serial
	if _anim_played.size() > 256:
		_anim_played.clear()
	if exhausted:
		_stagger_after(user, mv)


	var prepare: = Dex.prepare_time(mv) / maxf(user.speed_factor(), 0.001)


	_announce_cast(user, mv, head)

	user.combat.note_rage_move(id)
	move_used.emit(user, mv)
	if prepare <= 0.0:
		_deliver(user, mv, cooldown_gen)
		return true
	var gen: int = user.combat.begin_prepare(id, mv, prepare)
	_release_after(user, mv, gen, cooldown_gen)
	return true





func replay(user: Node, id: String, dir: Vector3) -> void :
	if not is_instance_valid(user) or not user.alive():
		return
	var mv: = Dex.move(id)
	if mv.is_empty():
		return
	user.facing = dir
	if id == "leer":
		Vfx.status_move_fx(user, "leer")
	_announce_cast(user, mv, user.global_position + Vector3(0, 0.8, 0))
	_deliver(user, mv)




func show_cast(user: Node, id: String, at: Vector3) -> void :
	if not is_instance_valid(user) or not user.alive():
		return
	var mv: = Dex.move_for(id, user.species)
	if mv.is_empty():
		return
	mv = mv.duplicate()
	mv["_show"] = true
	_cast_serial += 1
	mv["_cast_id"] = _cast_serial
	var dir: Vector3 = at - user.global_position
	dir.y = 0.0
	if dir.length() > 0.01:
		user.facing = dir.normalized()
	_announce_cast(user, mv, user.global_position + Vector3(0, 0.8, 0))
	await _deliver(user, mv)




func _release_after(user: Node, mv: Dictionary, gen: int, cooldown_gen: int) -> void :
	if not await user.combat.wait_prepare(gen):
		if is_instance_valid(user):
			user.combat.finish_move_cooldown(cooldown_gen)
		return
	if not is_instance_valid(user) or not user.alive():
		return
	if String(mv.get("id", "")) == "revenge":
		mv = mv.duplicate(true)
		mv["_revenge_bonus"] = user.combat.revenge_bonus
	user.combat.end_prepare()
	_deliver(user, mv, cooldown_gen)





func _announce_cast(user: Node, mv: Dictionary, head: Vector3) -> void :
	if user.has_method("hide_label_for"):
		user.hide_label_for(0.66)

	Vfx.popup(head + Vector3(0, 0.9, 0), tr(mv.name), Dex.type_color(mv.type), 1.0, "move", 1, str(user.get_instance_id()))





func _deliver(user: Node, mv: Dictionary, cooldown_gen: = -1) -> void :
	await _execute(user, mv)

	while is_instance_valid(user) and user.combat.cooldown_clash:
		await get_tree().physics_frame
	if is_instance_valid(user) and cooldown_gen >= 0:
		user.combat.finish_move_cooldown(cooldown_gen)


func _execute(user: Node, mv: Dictionary) -> void :
	var head: Vector3 = user.global_position + Vector3(0, 0.8, 0)
	move_released.emit(user, mv)
	var dir: Vector3 = user.aim_dir()

	var aimed: Node = user.opponent if is_instance_valid(user.opponent) and user.opponent.alive() else null
	var miss: Node = null


	if not Battle.online_guest and not bool(mv.get("_show", false)):
		var acc: = float(mv.get("accuracy", 0.0))
		var eff_acc: = acc * accuracy_scale * _acc_mult(int(user.stages.get("acc", 0)))
		if aimed:
			eff_acc /= _acc_mult(int(aimed.stages.get("eva", 0)))
		if aimed and acc > 0.0 and (String(mv.kind) in MISSABLE or String(mv.id) in ["heat_wave", "dragon_breath", "twister"]) and (debug_force_miss or (eff_acc < 100.0 and randf() * 100.0 >= eff_acc)):
			miss = aimed
			if String(mv.kind) != "multi_arc":
				dir = _miss_dir(user, aimed, mv, dir)
			_announce_miss(user, aimed, mv)
	user.facing = dir
	if user.has_method("play_move_anim"):
		user.play_move_anim(mv)
	_play_cast_anim(user, mv)


	if mv.has("magnitude"):
		var roll: Array = _roll_magnitude(mv.magnitude)
		mv = mv.duplicate()
		mv.power = int(roll[1])
		mv["mag_level"] = int(roll[0])
		if user.has_method("hide_label_for"):
			user.hide_label_for(0.66)
		Vfx.popup(head + Vector3(0, 0.9, 0), "Magnitude %d" % int(roll[0]), Dex.type_color(mv.type), 1.0, "move", 1, str(user.get_instance_id()))

	user.combat.cast_move = mv
	user.combat.cast_n += 1
	match String(mv.kind):
		"transform":
			if user.transform_into(aimed):
				Vfx.popup(head, "Transformed!", Dex.type_color("normal"))
		"dash":

			if user.combat.should_water_leap():
				user.combat.start_water_leap(mv, aimed, dir)
			else:
				user.combat.hop_to_reach(aimed)
				user.start_dash(mv, dir, miss)
			if String(mv.id) == "rage" and is_instance_valid(user.combat.rage_fx):
				user.combat.rage_fx.attack_started()


			while is_instance_valid(user) and user.alive() and ( not user.combat.dash_over()\
			or (user.combat._leaping and not user.combat._leap_hit)\
			or is_instance_valid(user.combat.seismic_throw)):
				await get_tree().physics_frame
		"arc":
			await _arc_cast(user, mv, dir, miss)
		"whip":
			if String(mv.id) in ["bind", "wrap"]:
				await _bind_reach(user, mv, dir, miss)
			else:
				await _whip(user, mv, dir, miss)
		"multi_arc":
			await _multi_arc(user, mv, miss)
		"projectile":
			await _projectiles(user, mv, dir, mv.has("drain"), miss)
		"homing":
			await _projectiles(user, mv, dir, true)
		"stream":
			await _stream(user, mv, dir, miss)
		"aoe_self":
			await _aoe_self(user, mv)
		"aoe_target":
			await _aoe_target(user, mv, dir, miss)
		"zone":
			_zone(user, mv, dir, miss)
		"self_buff":
			if bool(mv.get("blink", false)):

				var step: Vector3 = user.combat.teleport_blink()
				Vfx.style_a_teleport(user, step)
				while is_instance_valid(user) and user.combat.evade_t > 0.0:
					await get_tree().physics_frame
			elif String(mv.id) in ["rain_dance", "water_sport", "sweet_scent"]:
				Battle.move_fields().cast(user, String(mv.id))
			elif String(mv.id) == "splash":
				user.play_status_gesture("splash")
				Vfx.defense_buff_fx(user, "splash")
			elif mv.has("screen"):
				set_screen(user, String(mv.screen))
			elif mv.get("stat", "") == "crit":
				var before: int = user.crit_stage
				user.crit_stage = mini(user.crit_stage + int(mv.stages), 4)
				if user.crit_stage != before:
					effect_applied.emit(user, user, String(mv.id), "stage_crit", user.crit_stage - before)
					Audio.play_at("sfx/battle/stat_up", user.global_position)
					Vfx.stat_up_arrows(user)
					user.play_status_gesture("focus_energy")
					Vfx.defense_buff_fx(user, "focus_energy")
			elif mv.get("stat", "") == "evasion":

				user.evasion_t = float(mv.get("duration", 5.0))
				user.evasion = float(mv.get("evasion", 0.4))
				effect_applied.emit(user, user, String(mv.id), "evasion", 1)
				Vfx.popup(head, "EVA UP!", Color(0.95, 0.6, 0.9), 1.0, "stat_up", 1)
				play_stat_fx(user, "eva", true)
			elif mv.get("stats") is Dictionary:

				for k in mv.stats:
					_change_stage(user, String(k), int(mv.stats[k]), String(mv.id))
			else:
				_change_stage(user, String(mv.stat), int(mv.stages), String(mv.id))
			if _legacy_fx(mv):
				Vfx.burst(user.global_position + Vector3(0, 0.3, 0), Dex.type_color(mv.type), 24, 0.8, 2.5, 0.12, 15.0, Vector3.UP, Vector3.ZERO, 0.6)
		"debuff_aoe":
			_debuff(user, mv)
		"clones":
			_clones(user, mv)



func _miss_dir(user: Node, target: Node, mv: Dictionary, dir: Vector3) -> Vector3:
	var to: Vector3 = target.global_position - user.global_position
	to.y = 0.0
	var dist: = maxf(to.length(), 0.5)
	var side: = 1.0 if randf() < 0.5 else -1.0
	var deg: = 0.0
	match String(mv.kind):
		"arc", "multi_arc", "whip", "stream":
			deg = float(mv.get("angle", 90)) / 2.0 + 25.0
		"projectile":
			deg = float(mv.get("spread", 0)) / 2.0 + rad_to_deg(atan2(1.4, dist)) + 6.0
		_:
			deg = rad_to_deg(atan2(1.4, dist)) + 6.0
	return dir.rotated(Vector3.UP, side * deg_to_rad(minf(deg, 80.0)))





func dodge_tell(target: Node, id: = "") -> void :
	Vfx.popup(target.head_pos(0.15), "DODGED!", Color(0.75, 0.9, 1.0), 1.1, "dodge")
	if id != "":
		print("[dodge] %s jumped over %s" % [target.species, id])



func _announce_miss(user: Node, target: Node, mv: Dictionary) -> void :
	accuracy_failed.emit(user, target, mv)
	var delay: = 0.15
	var dist: float = user.global_position.distance_to(target.global_position)
	match String(mv.kind):
		"projectile":
			delay = dist / float(mv.get("speed", 12.0))
		"dash":
			delay = minf(dist, float(mv.get("range", 3.0))) / float(mv.get("speed", 12.0))
		"aoe_target":
			delay = float(mv.get("windup", 0.6)) + 0.1
	await Battle.fight_timer(delay).timeout
	if is_instance_valid(target) and target.alive():
		Vfx.popup(target.head_pos(0.15), "Miss!", Color(0.75, 0.85, 1.0), 1.0, "miss")
		move_missed.emit(user, target, mv)
		print("[acc] %s missed %s" % [mv.id, target.species])



func _stagger_after(user: Node, mv: Dictionary) -> void :
	var prep: = Dex.prepare_time(mv)
	var delay: = prep + float(mv.get("windup", 0.0)) + float(mv.get("duration", 0.0)) + 0.25
	if mv.get("kind", "") == "dash":
		delay = prep + float(mv.get("range", 3.0)) / float(mv.get("speed", 12.0)) + 0.1
	await Battle.fight_timer(delay).timeout
	if is_instance_valid(user) and user.alive():
		user.stagger()







func expected_damage(user: Node, target: Node, mv: Dictionary) -> float:
	if not is_instance_valid(user) or not is_instance_valid(target) or not target.alive():
		return 0.0
	if String(mv.get("id", "")) in ["bind", "wrap"] and target.look_height() > user.look_height() * 2.0:
		return 0.0
	var power: = move_power(user, mv)
	if power <= 0.0:
		return 0.0
	var eff: = Dex.effectiveness(String(mv.get("type", "")), target.types)
	if eff <= 0.0:
		return 0.0



	if is_instance_valid(target.combat):
		if String(mv.get("kind", "")) == "dash" and (target.combat.is_airborne() or target.combat.is_underground()):
			if target.combat.is_underground():
				return 0.0


			if not target.combat.is_hovering():


				var lift: float = user.combat.jump_height if user.combat.can_jump() else user.combat.air_h
				if target.combat.air_h - lift >= user.combat.dash_reach():
					return 0.0
		if String(mv.get("kind", "")) == "aoe_self" and String(mv.get("type", "")) == "ground" and target.combat.is_airborne():
			return 0.0
	var physical: bool = mv.get("category", "") == "physical"
	if String(mv.get("id", "")) == "dragon_rage":
		return 40.0 * hit_chance(user, mv)
	if String(mv.get("id", "")) == "seismic_toss":
		return float(user.level) * hit_chance(user, mv)
	if String(mv.get("id", "")) == "super_fang":

		return maxf(1.0, floorf(float(target.hp) / 2.0)) * hit_chance(user, mv)
	var a: float = user.stat("atk" if physical else "spa")
	var d: float = target.stat("def" if physical else "spd")


	var shots: = float(mv.get("count", 1))
	var base: float = ((2.0 * float(user.level) / 5.0 + 2.0) * power * a / maxf(d, 1.0)) / 50.0 + 2.0
	var stab: = 1.5 if mv.get("type") in user.types else 1.0
	var t: = String(mv.get("type", ""))
	var wet: = Fields.wet_mult(Fields.is_wet(user), "out", t) * Fields.wet_in(target, t)
	var score: float = base * shots * stab * eff * 0.925 * hit_chance(user, mv) * user.combat.terrain_damage_mult() * field_mult(mv) * wet * target.combat.screen_mult(mv)
	if bool(mv.get("self_destruct", false)):


		score *= clampf(1.0 - float(user.hp) / maxf(float(user.max_hp), 1.0), 0.0, 1.0)
	return score




func move_power(user: Node, mv: Dictionary) -> float:
	if String(mv.get("id", "")) == "flail" and is_instance_valid(user):
		return float(Flail.power(int(user.hp), int(user.max_hp)))
	var power: = float(mv.get("power", 0.0))
	if String(mv.get("id", "")) == "revenge":

		var boosted: bool = bool(mv.get("_revenge_bonus", false)) if mv.has("_revenge_bonus") else (is_instance_valid(user) and user.combat.prepare_id == "revenge" and user.combat.revenge_bonus)
		return power * (2.0 if boosted else 1.0)
	return power



func hit_chance(user: Node, mv: Dictionary) -> float:
	var acc: = float(mv.get("accuracy", 0.0))
	if acc <= 0.0 or ( not String(mv.get("kind", "")) in MISSABLE and not bool(mv.get("arena", false)) and String(mv.get("id", "")) not in ["heat_wave", "dragon_breath", "twister"]):
		return 1.0
	var side: = Battle.ally_acc_mult if Battle.in_battle and Battle.allies.has(user) else 1.0
	return clampf(acc * accuracy_scale * side * _acc_mult(int(user.stages.get("acc", 0))) / 100.0, 0.0, 1.0)






static func split_total(total: int, weights: Array = [], need: = 1) -> Array:
	var w: Array = []
	for x in weights:
		w.append(maxf(0.0, float(x)))
	var count: int = w.size() if not w.is_empty() else maxi(1, need)
	if w.is_empty():
		for i in count:
			w.append(1.0)
	var sum: = 0.0
	for x in w:
		sum += x
	if sum <= 0.0:
		w.clear()
		for i in count:
			w.append(1.0)
		sum = float(count)
	var exact: Array = []
	var out: Array = []
	var used: = 0
	for i in count:
		var e: = float(total) * float(w[i]) / sum
		exact.append(e)
		var s: = int(floor(e))
		out.append(s)
		used += s
	var left: = total - used
	if left > 0:
		var order: Array = []
		for i in count:
			order.append(i)
		order.sort_custom( func(a, b):
			var fa: float = exact[a] - floor(exact[a])
			var fb: float = exact[b] - floor(exact[b])
			if is_equal_approx(fa, fb):
				return a > b
			return fa > fb)
		for k in left:
			out[int(order[k % order.size()])] += 1
	return out






func hit(user: Node, target: Node, mv: Dictionary, dir: Vector3, power_scale: = 1.0, final: = true, split: = {}) -> bool:
	if Battle.online_guest:
		return false
	if Battle.pause_for_evolution:
		return false
	if bool(mv.get("_show", false)):
		return false
	if not is_instance_valid(target) or not target.alive() or not is_instance_valid(user):
		return false

	var head: Vector3 = target.head_pos(0.15)


	var bind_tick: = bool(mv.get("_bind_tick", false))
	var seismic_slam: = String(mv.get("id", "")) == "seismic_toss" and bool(mv.get("_seismic_slam", false))
	if not seismic_slam and not bind_tick and float(mv.get("power", 0)) > 0.0 and target.has_method("is_evading") and target.is_evading():


		var away: = Vector3(dir.x, 0.0, dir.z).normalized()
		Vfx.evade_fx("ring", target.global_position + Vector3(0, 0.5 * target.look_height(), 0) - away * 0.25 * target.look_height(), target.look_height())
		dodge_tell(target)

		if String(mv.get("kind", "")) in ["dash", "arc", "multi_arc"] and user.has_method("whiff_stumble"):
			user.whiff_stumble(dir)
		return false
	if not seismic_slam and not bind_tick and target.evasion_t > 0.0 and randf() < target.evasion:
		Vfx.popup(head, "Miss!", Color(0.9, 0.9, 1.0), 1.0, "miss")
		return false


	if bool(mv.get("break_screens", false)):
		target.combat.screens.clear()
	var eff: = float(mv._seismic_eff) if seismic_slam else Dex.effectiveness(mv.type, target.types)


	var scripted: bool = damage_override != null\
	and (damage_override_target == null or damage_override_target == target)\
	and (damage_override_move == "" or damage_override_move == String(mv.get("id", "")))
	if eff == 0.0 and scripted:
		eff = 1.0
	var power: float = move_power(user, mv) * power_scale * Battle.field_power(String(mv.type), user.global_position)



	var sa: Dictionary = StyleA.params(mv, user.species)
	if String(mv.get("id", "")) == "flail":


		var fk: float = Flail.visual_k(Flail.power(int(user.hp), int(user.max_hp)))
		sa["spark"] = 0.6 * fk
		sa["shake"] = 0.032 * fk
		sa["knockback"] = 0.189 * fk
		sa["stop"] = 0.05 + 0.03 * fk
		sa["debris"] = 10
	if String(mv.get("id", "")) == "revenge":
		var boosted: bool = power > float(mv.power) * power_scale * Battle.field_power(String(mv.type), user.global_position)
		sa["spark"] = 1.35 if boosted else 0.8
		sa["stop"] = 0.085 if boosted else 0.055
		sa["shake"] = 0.064 if boosted else 0.032
		sa["knockback"] = 0.405 if boosted else 0.216
		sa["spark_col"] = "#ffb0a0" if boosted else "#ffffff"
		sa["ring_col"] = "#ff4a3a" if boosted else "#ffffff"
		sa["grudge_fist"] = boosted
	if String(mv.get("id", "")) == "rage":
		sa["spark"] = 0.8 + 0.05 * user.combat.rage_builds
	if String(mv.get("id", "")) == "electro_ball":


		var ek: float = StyleA.electro_k(user)
		sa["spark"] = 0.9 * ek
		sa["ring_scale"] = ek
		sa["stop"] = (60.0 + 25.0 * ek) / 1000.0
		sa["shake"] = 0.04 * (1.0 + 0.4 * ek)
		sa["knockback"] = 0.27 * (1.0 + 0.5 * ek)
		sa["contact_sheet"] = {"sheet": "discharge_hit", "size": 1.4 + 0.7 * ek}
	var kind: = String(mv.get("kind", ""))
	var style_projectile: = (kind == "projectile" or kind == "homing") and String(sa.get("art", "")) != ""

	var live_wire: = bool(sa.get("live_wire", false)) or bool(sa.get("body_spin", false)) or bool(sa.get("sky_strike", false))
	var chain_bolt: = not (sa.get("chain_bolt", {}) as Dictionary).is_empty()


	var multi: = not split.is_empty()
	var tomb: = bool(sa.get("tomb", false))


	var each: = bool(sa.get("each_hit", false))
	var chip: = (style_projectile or multi) and not final and not bool(mv.get("full_contact", false)) and not each
	var moon_hit: = String(mv.id) in ["absorb", "mega_drain", "leech_life", "astonish", "confusion"]


	var combo: = not ((sa.get("shadow_jaws", {})) as Dictionary).is_empty()
	var twister: = bool(sa.twister)
	if twister:
		sa["spark"] = 0.6 * [0.6, 0.5, 0.5, 0.7][clampi(int(split.get("idx", 0)), 0, 3)]
	var breath: = bool(sa.dragon_breath)
	if breath:
		sa["spark"] = 1.1 * [0.8, 0.6, 0.6, 0.6, 1.3][clampi(int(split.get("idx", 0)), 0, 4)]
	var heat: = bool(sa.heat_haze)
	if heat:
		var idx: = clampi(int(split.get("idx", 0)), 0, 3)
		sa["spark"] = 0.7 * [0.7, 0.5, 0.5, 0.6][idx]
		sa["final_spark"] = 1.0
	var barrage: = bool(sa.close_barrage)
	if barrage:
		sa["spark"] = [0.7, 0.9, 1.0][clampi(int(split.get("idx", 0)), 0, 2)]
	var petal: = bool(sa.get("petal_storm", false)) or not (sa.get("stream_art", {}) as Dictionary).is_empty()\
	or bool(sa.get("volley", false)) or String(sa.get("aoe_art", "")) != "" or bool(sa.get("thrash", false))
	var style_a: = not bind_tick and (moon_hit or kind == "dash" or style_projectile or String(mv.id) == "gust" or live_wire or tomb\
	or chain_bolt or heat or breath or twister or each or petal or (kind == "multi_arc" and mv.has("style_a")))
	var stop: = float(sa.stop) if style_a else -1.0
	if chip or ((combo or barrage) and not final):
		stop = 0.0
	var info: = {"move": mv.id, "damage": 0, "eff": eff, "cast_id": int(mv.get("_cast_id", 0))}
	if power > 0.0 and eff == 0.0:
		Vfx.popup(head, "No effect...", Color(0.7, 0.7, 0.7))
		hit_landed.emit(user, target, info)
		return true
	if String(mv.id) in ["bind", "wrap"] and not bind_tick:
		return _bind_contact(user, target, mv, dir)
	if String(mv.id) == "seismic_toss" and not seismic_slam:
		if is_instance_valid(user.combat.seismic_throw) or is_instance_valid(target.combat.seismic_throw):
			return false
		var throw_fx: = preload("res://scripts/seismic_throw.gd").new()
		throw_fx.setup(user, target, mv, dir, eff)
		(get_tree().current_scene if get_tree().current_scene != null else get_tree().root).add_child(throw_fx)
		return true
	if not bind_tick:
		_play_hit_anim(user, target, mv)
	if power > 0.0:
		var physical: bool = mv.category == "physical"
		var crit_stage: int = int(mv.get("crit", 0)) + int(user.crit_stage)
		var reuse_roll: = (barrage or heat or breath or twister) and multi and split.has("total")
		var crit: bool = false if String(mv.id) == "dragon_rage" else (bool(split.crit) if reuse_roll else (debug_force_crit or randf() < StatCalc.crit_chance(crit_stage)))
		if String(mv.id) in ["super_fang", "seismic_toss", "dragon_rage"]:
			crit = false
		var ak: = "atk" if physical else "spa"
		var dk: = "def" if physical else "spd"
		var a: float = user.crit_stat(ak, true) if crit else user.stat(ak)
		var d: float = target.crit_stat(dk, false) if crit else target.stat(dk)
		var lv: = float(user.level)
		var base: float = ((2.0 * lv / 5.0 + 2.0) * power * a / maxf(d, 1.0)) / 50.0 + 2.0
		var stab: = 1.5 if mv.type in user.types else 1.0
		var wet_mult: float = Fields.wet_mult(Fields.is_wet(user), "out", String(mv.type))\
		* Fields.wet_in(target, String(mv.type))

		var dmg: = 40 if String(mv.id) == "dragon_rage" else (int(split.total) if reuse_roll else maxi(1, int(base * stab * eff * (StatCalc.CRIT_MULT if crit else 1.0) * randf_range(0.85, 1.0) * user.combat.terrain_damage_mult() * field_mult(mv) * wet_mult * target.combat.screen_mult(mv, crit))))
		if String(mv.id) == "super_fang":


			dmg = maxi(1, target.hp / 2)
		if String(mv.id) == "seismic_toss":
			dmg = maxi(1, int(user.level))
		if multi:


			if not split.has("total"):
				split["total"] = dmg
				split["crit"] = crit
				split["shares"] = split_total(int(split.total), mv.get("split", []), int(mv.get("hits", 1)))
			var shares: Array = split.shares
			var si: = int(split.idx)

			dmg = int(shares[si]) if si >= 0 and si < shares.size() else 0
			crit = bool(split.crit) and final
			if dmg == 0:
				if twister:
					Vfx.twister(user, target, dir, target.global_position, target.look_height(), final, si, true)
				elif breath:
					var zh: float = target.look_height()
					Vfx.dragon_breath(user, target, dir, "contact", target.global_position - dir * zh * 0.1 + Vector3.UP * zh * 0.5, zh, final, si)
				elif style_a:
					var zh: float = target.look_height() if target.has_method("look_height") else 1.0
					Vfx.style_a_impact(target.global_position, zh, dir, float(sa.spark), 0, Color(0, 0, 0, 0), false, Color(0, 0, 0, 0), true, -1.0, 
						BodySize.impact_back(target.combat.body_radius(), zh))
				hit_landed.emit(user, target, info)
				return true
		if scripted:
			dmg = maxi(0, int(damage_override))
			damage_override = null
		elif promo_authored:
			dmg = 0
		if dmg == 0 and promo_authored:


			hit_landed.emit(user, target, info)
			return true
		info.damage = dmg
		info["crit"] = crit
		var contact_feet: Vector3 = target.global_position
		var hp_before: int = target.hp
		target.last_hit_by = user

		var knock_mult: = Combatant.type_knockback_mult(eff)

		var kb: = float(mv.get("knockback", 4.0)) * knock_mult


		var bp: Dictionary = user.combat.brain.p if user.combat != null and user.combat.brain != null else {}
		if bp.has("knock_mult") and ( not bp.has("knock_moves") or String(mv.id) in bp.knock_moves):
			kb *= float(bp.knock_mult)
		if tomb:
			kb = 0.0
		elif multi and not final:



			kb = 0.0

		var knock_dir: = Vector3.ZERO if bind_tick else ( - dir if String(mv.id) == "aerial_ace" else dir)

		if not bind_tick and dmg > 0 and user != target and not target.evolving and target.combat.prepare_id == "revenge" and target.combat.prepare_t > 0.0:
			if not target.combat.revenge_bonus:
				Vfx.style_a_revenge_tell(target)
			target.combat.revenge_bonus = true
		var imp: float = target.take_damage(dmg, knock_dir, kb, 
			{"source": user, "move": String(mv.id), "kind": "move", "crit": crit, "eff": eff, "final": final, "stop": stop})

		target.combat.on_damaging_hit(String(mv.type))
		if dmg > 0 and user != target and target.alive() and target.combat.rage_active:
			_change_stage(target, "atk", 1, "rage")
		if style_a and ( not chip or combo or barrage or heat or breath or twister):
			if target.has_method("style_a_hit"):
				var target_sa: = sa.duplicate()

				target_sa["knockback"] = float(sa.knockback) * knock_mult if final else 0.0
				target.style_a_hit(knock_dir, maxf(imp, 0.0), target_sa)
			if String(mv.id) not in ["gust", "astonish", "absorb", "mega_drain", "leech_life"] and not live_wire and not tomb and not heat and not breath and not twister and not each and not petal and user.has_method("style_a_attack"):
				user.style_a_attack(dir, maxf(imp, 0.0))
		if String(mv.id) in ["astonish", "confusion"]:
			target.moon_squeeze(String(mv.id))
			Vfx.moon_fx(String(mv.id), target.global_position, target.look_height(), target).source = user
		if heat:
			Vfx.heat_wave(user, target, dir, false, true, final)
		info["impact"] = imp
		if dmg >= hp_before:
			knocked_out.emit(user, target)


		if mv.has("drain") and is_instance_valid(user) and user.alive():
			_drain_flow(user, target, maxi(1, int(float(dmg) * float(mv.drain))), String(mv.id))

		var col: = Color(1, 0.75, 0.15) if eff > 1.0 else (Color(0.55, 0.58, 0.66) if eff < 1.0 else Color(0.9, 0.25, 0.22))
		if crit:
			col = Color(1, 0.45, 0.25)
		Vfx.popup(head, str(dmg), col, 1.5 if crit else 1.0, "damage")
		if crit:
			Vfx.popup(head, "CRITICAL!", Color(1, 0.55, 0.3), 1.0, "crit")



		if style_a:
			var ih: float = target.look_height() if target.has_method("look_height") else 1.0


			var tint: = Dex.type_color(mv.type) if style_projectile else Color(0, 0, 0, 0)
			var light: = Dex.type_light(mv.type) if style_projectile else Color(0, 0, 0, 0)

			if String(sa.get("ring_col", "")) != "":
				tint = Color(String(sa.ring_col))
			if String(sa.get("spark_col", "")) != "":
				light = Color(String(sa.spark_col))
			var ring: = bool(sa.ring) and not chip and (final or not bool(sa.get("ring_final", false)))
			var sq: = int(sa.debris) if ( not chip or combo or barrage or heat or breath or twister) else 0
			var back_c: = Vector3(dir.x, 0.0, dir.z).normalized() * (0.5 * ih) if Vector2(dir.x, dir.z).length_squared() > 0.0001 else Vector3.ZERO
			var ct: Dictionary = sa.get("cut_through", {})
			if not ct.is_empty() and not chip:

				Vfx.style_a_aerial_ace(target.global_position - back_c + Vector3(0, ih * 0.5, 0), 
					ih, dir, ct.get("crescent", {}))
			if not (sa.talon as Dictionary).is_empty() and not chip:


				var tback: = Vector3(dir.x, 0.0, dir.z).normalized() * (0.1 * ih) if Vector2(dir.x, dir.z).length_squared() > 0.0001 else Vector3.ZERO
				Vfx.style_a_dragon_claw(target.global_position - tback + Vector3(0, ih * 0.5, 0), ih, dir, sa.talon, target)
			if bool(sa.get("iron_slam", false)) and not chip:


				Vfx.style_a_iron_slam(target.global_position, ih, dir)
			if bool(sa.get("aqua_tail", false)) and not chip:


				Vfx.style_a_aqua_splash(target.global_position, ih, dir)
			if String(mv.id) == "fire_blast":
				Vfx.fire_blast(user, "impact", null, target, target.global_position, ih, dir)
			if seismic_slam:
				Vfx.style_a_seismic_ground(mv._seismic_anchor, ih)
			if bool(sa.get("comet", false)) and not chip:
				var comet = user.combat.comet_fx
				if not is_instance_valid(comet):
					comet = Vfx.style_a_comet(user)
				comet.contact(target.global_position, ih, dir)
			if bool(sa.get("sole_print", false)) and not chip:
				Vfx.style_a_sole_print(target.global_position, ih, dir, user.species)
			if bool(sa.get("roundhouse", false)) and not chip:
				Vfx.style_a_roundhouse(target.global_position, ih, dir)
			if bool(sa.get("grudge_fist", false)) and not chip:
				Vfx.style_a_grudge_fist(target.global_position, ih, dir)
			if bool(sa.get("palm_shatter", false)) and not chip:
				Vfx.style_a_palm_shatter(target.global_position, ih, dir)
			if bool(sa.get("x_chop", false)) and not chip:

				Vfx.style_a_cross_chop(target.global_position, ih, dir)
			if bool(sa.get("poison_jab", false)) and not chip:


				Vfx.style_a_poison_jab(target.global_position, ih, dir)
			if bool(sa.get("thrash", false)):
				Vfx.style_a_thrash_event(user, "slash", target, int(split.get("idx", 0)) if multi else 0)
			if not (sa.burst as Dictionary).is_empty() and not chip:

				Vfx.style_a_burst(target.global_position, ih, dir, sa.burst, final)
			if not (sa.pincer as Dictionary).is_empty() and not chip:



				var pc: Dictionary = sa.pincer
				var pback: = Vector3(dir.x, 0.0, dir.z).normalized() * (float(pc.get("back", 0.1)) * ih) if Vector2(dir.x, dir.z).length_squared() > 0.0001 else Vector3.ZERO
				Vfx.style_a_vice_grip(target.global_position - pback + Vector3(0, ih * 0.5, 0), ih, dir, pc)
			if barrage and not split.get("burst_played", false):
				split["burst_played"] = true
				Vfx.style_a_close_barrage(target.global_position - dir * (0.1 * ih) + Vector3.UP * ih * 0.5, ih)
			if twister:
				Vfx.twister(user, target, dir, contact_feet, ih, final, int(split.get("idx", 0)), true)
			if breath:
				Vfx.dragon_breath(user, target, dir, "contact", contact_feet - dir * ih * 0.1 + Vector3.UP * ih * 0.5, ih, final, int(split.get("idx", 0)))
			if String(mv.id) == "dragon_rage":
				Vfx.dragon_rage(user, "impact", null, contact_feet - Vector3(dir.x, 0, dir.z).normalized() * ih * 0.1 + Vector3.UP * ih * 0.5, ih)
			var impact_at: Vector3 = contact_feet if String(mv.id) in ["dragon_rage", "dragon_breath"] else target.global_position
			if barrage:
				impact_at.y -= (int(split.get("idx", 0)) - 1) * ih * 0.2
			if not breath and not twister:


				var back: = BodySize.impact_back(target.combat.body_radius(), ih)
				Vfx.style_a_impact(impact_at, ih, dir, float(sa.spark) * (float(sa.final_spark) if final else 1.0), sq, tint, ring, light, true, float(sa.ring_scale), back)

			if String(sa.get("art", "")) == "water_gun":
				Vfx.style_a_type_burst(target.global_position, ih, dir, "water", 1.0 if not chip else 0.5)
			elif String(sa.get("art", "")) == "ember":
				Vfx.style_a_type_burst(target.global_position, ih, dir, "fire", 1.0 if not chip else 0.5)
			if not (sa.feathers as Dictionary).is_empty():
				Vfx.style_a_feather_burst(user, target.global_position + Vector3(0, ih * 0.5, 0))
			if not (sa.glint as Dictionary).is_empty() and not chip:

				var back: = Vector3(dir.x, 0.0, dir.z).normalized() * (0.5 * ih) if Vector2(dir.x, dir.z).length_squared() > 0.0001 else Vector3.ZERO
				Vfx.style_a_glint(user, target.global_position - back + Vector3(0, ih * 0.5, 0), ih, sa.glint)
				if user.has_method("pop"):
					user.pop(float(sa.glint.pop_ms) / 1000.0, float(sa.glint.pop_dur_ms) / 1000.0, float(sa.glint.pop_h))
			if not (sa.rake as Dictionary).is_empty() and not chip:

				var kback: = Vector3(dir.x, 0.0, dir.z).normalized() * (0.1 * ih) if Vector2(dir.x, dir.z).length_squared() > 0.0001 else Vector3.ZERO
				Vfx.style_a_slash(target.global_position - kback + Vector3(0, ih * 0.5, 0), ih, dir, sa.rake, target)
			if not (sa.gouges as Dictionary).is_empty() and not chip:

				var gback: = Vector3(dir.x, 0.0, dir.z).normalized() * (0.05 * ih) if Vector2(dir.x, dir.z).length_squared() > 0.0001 else Vector3.ZERO
				Vfx.style_a_crush_claw(target.global_position - gback + Vector3(0, ih * 0.5, 0), ih, dir, sa.gouges, target)
			if not (sa.crescent as Dictionary).is_empty() and not chip:

				var cback: = Vector3(dir.x, 0.0, dir.z).normalized() * (0.5 * ih) if Vector2(dir.x, dir.z).length_squared() > 0.0001 else Vector3.ZERO
				Vfx.style_a_crescent(target.global_position - cback + Vector3(0, ih * 0.5, 0), ih, dir, sa.crescent)
			if not (sa.shock_ring as Dictionary).is_empty() and not chip:

				var rback: = Vector3(dir.x, 0.0, dir.z).normalized() * (0.5 * ih) if Vector2(dir.x, dir.z).length_squared() > 0.0001 else Vector3.ZERO
				Vfx.style_a_shock_ring(target.global_position - rback + Vector3(0, ih * 0.5, 0), ih, dir, sa.shock_ring)
			if not (sa.pin as Dictionary).is_empty() and not chip:

				var pback: = Vector3(dir.x, 0.0, dir.z).normalized() * (float((sa.pin as Dictionary).get("crack", {}).get("fwd", -0.1)) * ih) if Vector2(dir.x, dir.z).length_squared() > 0.0001 else Vector3.ZERO
				Vfx.style_a_pin(user, target.global_position + pback, ih, dir, sa.pin)
			if not (sa.bolt_trail as Dictionary).is_empty() and not chip:


				var vback: = Vector3(dir.x, 0.0, dir.z).normalized() * (0.5 * ih) if Vector2(dir.x, dir.z).length_squared() > 0.0001 else Vector3.ZERO
				Vfx.style_a_contact_sheet(target.global_position - vback + Vector3(0, ih * 0.5, 0), ih, dir, sa.bolt_trail)
			var wind_hit: Dictionary = sa.get("wind_hit", {})
			if not wind_hit.is_empty() and not chip:

				var wback: = Vector3(dir.x, 0.0, dir.z).normalized() * (0.1 * ih) if Vector2(dir.x, dir.z).length_squared() > 0.0001 else Vector3.ZERO
				Vfx.style_a_wind_hit(target.global_position - wback + Vector3(0, ih * 0.5, 0), ih, wind_hit, 1 if final else 0)
			if not (sa.contact_sheet as Dictionary).is_empty() and not chip:

				var mback: = Vector3(dir.x, 0.0, dir.z).normalized() * (0.5 * ih) if Vector2(dir.x, dir.z).length_squared() > 0.0001 else Vector3.ZERO
				Vfx.style_a_contact_sheet(target.global_position - mback + Vector3(0, ih * 0.5, 0), ih, dir, sa.contact_sheet)
			if not (sa.jaws as Dictionary).is_empty() and not chip:


				var jback: = Vector3(dir.x, 0.0, dir.z).normalized() * (float((sa.jaws as Dictionary).get("back", 0.1)) * ih) if Vector2(dir.x, dir.z).length_squared() > 0.0001 else Vector3.ZERO
				Vfx.style_a_fire_fang(target.global_position - jback + Vector3(0, ih * 0.5, 0), ih, sa.jaws)
			if not (sa.halving_bite as Dictionary).is_empty() and not chip:

				var hb: Dictionary = sa.halving_bite
				var sback: = Vector3(dir.x, 0.0, dir.z).normalized() * (float(hb.get("back", 0.1)) * ih) if Vector2(dir.x, dir.z).length_squared() > 0.0001 else Vector3.ZERO
				Vfx.style_a_super_fang(target.global_position - sback + Vector3(0, ih * 0.5, 0), ih, dir, target, hb)
			if combo:

				var sj: Dictionary = sa.shadow_jaws
				var sback: = Vector3(dir.x, 0.0, dir.z).normalized() * (float(sj.get("back", 0.1)) * ih) if Vector2(dir.x, dir.z).length_squared() > 0.0001 else Vector3.ZERO
				var bi: = int(split.get("idx", 0)) if multi else 0
				Vfx.style_a_crunch(target.global_position - sback + Vector3(0, ih * 0.5, 0), ih, sj, bi, final)
			if not chip:
				Vfx.camera_punch((0.07 * 2.2 if String(mv.id) == "fire_blast" else (0.07 if String(mv.id) in ["dragon_rage", "twister"] else 0.09)) * float(sa.punch))
				Vfx.shake(float(sa.shake) * ih, 0.42 if String(mv.id) in ["fire_blast", "dragon_rage", "twister"] else 0.24)
		elif imp > 0.0:
			var ih2: float = target.look_height() if target.has_method("look_height") else 1.0
			var imul: = 1.6 if dmg >= hp_before else (1.3 if (crit or eff > 1.0) else 1.0)
			Vfx.impact_star(target.global_position + Vector3(0, ih2 * 0.4, 0), Dex.type_color(mv.type), ih2, imul)
			Vfx.shake(0.04 + imp * 0.8)
		if multi and not final:
			pass
		elif eff > 1.0:
			Vfx.popup(head, "SUPER EFFECTIVE!", Color(1, 0.8, 0.2), 1.0, "super", 2)
		elif eff < 1.0:
			Vfx.popup(head, "Not very effective", Color(0.7, 0.7, 0.8), 1.0, "weak")
		if _legacy_fx(mv) and not style_a:
			Vfx.burst(target.global_position + Vector3(0, 0.6, 0), Dex.type_color(mv.type), 12, 0.35, 3.5)
	var ef = mv.get("effect")


	var effect_due: = not multi or final
	if (breath or twister) and multi:
		effect_due = not bool(split.get("status_rolled", false))
		split["status_rolled"] = true
	if ef is Dictionary and target.alive() and effect_due and randf() < float(ef.get("chance", 0.0)) * status_scale:
		if ef.has("stat"):
			_change_stage(user if ef.get("self", false) else target, String(ef.stat), int(ef.stages), String(mv.id), user)
			if ef.get("self", false) and String(mv.get("fx", "")) == "steel_claw":
				Vfx.steel_flash(user)
		else:
			var st: String = ef.status
			if ef.has("any"):
				st = String((ef.any as Array).pick_random())
			if STATUS_IMMUNE.get(st, "") in target.types:
				Vfx.popup(head, "Immune to %s" % st, Color(0.8, 0.8, 0.8))
			elif target.apply_status(st, user):
				Vfx.popup(head, STATUS_WORDS.get(st, st.to_upper() + "!"), _status_color(st), 1.0, "status")
				info["status"] = st
				effect_applied.emit(user, target, String(mv.id), "status_" + st, 1)
	hit_landed.emit(user, target, info)
	return true


const STATUS_WORDS: = {"burn": "BURNED!", "poison": "POISONED!", "paralysis": "PARALYZED!", "sleep": "ASLEEP!", 
	"leech": "SEEDED!", "flinch": "FLINCHED!", "confusion": "CONFUSED!", "freeze": "FROZEN!"}


func _status_color(st: String) -> Color:
	return {"burn": Dex.type_color("fire"), "poison": Dex.type_color("poison"), "paralysis": Dex.type_color("electric"), 
		"sleep": Color(0.7, 0.75, 1.0), "leech": Dex.type_color("grass"), "flinch": Color(1, 1, 1), 
		"confusion": Dex.type_color("psychic"), "freeze": Dex.type_color("ice")}.get(st, Color.WHITE)



func field_mult(mv: Dictionary) -> float:
	if Battle.field_type_mult.is_empty() or not Battle.in_battle:
		return 1.0
	return float(Battle.field_type_mult.get(String(mv.get("type", "")), 1.0))



func _acc_mult(stage: int) -> float:
	return (3.0 + stage) / 3.0 if stage >= 0 else 3.0 / (3.0 - stage)



func _roll_magnitude(table: Array) -> Array:
	var total: = 0.0
	for row in table:
		total += float(row[2])
	var r: = randf() * total
	for row in table:
		r -= float(row[2])
		if r <= 0.0:
			return row
	return table[-1]


func _change_stage(c: Node, stat_k: String, delta_s: int, source: = "", user: Node = null) -> void :
	if delta_s == 0:
		return

	if delta_s < 0 and c.combat.guard:
		Vfx.popup(c.head_pos(0.15), "GUARDED!", Color(0.85, 0.95, 1.0), 1.0, "stat_up", 1)
		return
	var cur: int = c.stages.get(stat_k, 0)
	var nv: = clampi(cur + delta_s, -6, 6)
	var name: String = STAT_NAMES.get(stat_k, stat_k)
	var head: Vector3 = c.head_pos(0.15)
	if nv == cur:
		if source == "rage":
			return
		Vfx.popup(head, "%s won't go any %s!" % [name, "higher" if delta_s > 0 else "lower"], Color(0.8, 0.8, 0.8))
		return
	c.stages[stat_k] = nv
	effect_applied.emit(user if is_instance_valid(user) else c, c, source, "stage_" + stat_k, nv - cur)
	if source == "rage":
		c.combat.rage_builds = mini(c.combat.rage_builds + 1, 6)
		if is_instance_valid(c.combat.rage_fx):
			c.combat.rage_fx.build()
		Audio.play_at("sfx/battle/rage_build", c.global_position, -3.0, 1.0, true)
		return
	Audio.play_at("sfx/battle/stat_up" if delta_s > 0 else "sfx/battle/stat_down", c.global_position)
	Vfx.popup(head, name.to_upper(), Color.WHITE, 1.0, "stat_up" if delta_s > 0 else "stat_down", absi(nv - cur))
	if (source in Combatant.STATUS_GESTURES or source in ["sand_attack", "sweet_scent", "string_shot", "rock_tomb"]) and delta_s < 0:
		Vfx.stat_down_arrows(c)
		if source == "sand_attack":
			c.play_status_gesture("reaction")
	elif (source in Combatant.DEFENSE_BUFFS or source in Combatant.OTHER_SELF_BUFFS) and delta_s > 0:
		Vfx.stat_up_arrows(c)
		c.play_status_gesture(source if source in Combatant.OTHER_SELF_BUFFS else "reaction")
		Vfx.defense_buff_fx(c, source)
	else:
		play_stat_fx(c, stat_k, delta_s > 0)



func set_screen(user: Node, screen: String) -> bool:
	if user.combat.screens.has(screen):
		return false
	user.combat.screens[screen] = true
	effect_applied.emit(user, user, screen, "screen", 1)
	Audio.play_at("sfx/battle/stat_up", user.global_position)
	Vfx.popup(user.head_pos(0.15), screen.replace("_", " ").to_upper(), Color.WHITE, 1.0, "stat_up", 1)
	Vfx.stat_up_arrows(user)
	user.play_status_gesture("reaction")
	Vfx.defense_buff_fx(user, screen)
	return true




func set_guard(user: Node) -> bool:
	if user.combat.guard:
		return false
	user.combat.guard = true
	effect_applied.emit(user, user, "guard_spec", "guard", 1)
	Audio.play_at("sfx/battle/stat_up", user.global_position)
	Vfx.popup(user.head_pos(0.15), "GUARD SPEC.", Color(0.85, 0.95, 1.0), 1.0, "stat_up", 1)
	Vfx.stat_up_arrows(user)
	user.play_status_gesture("reaction")
	return true






func _play_cast_anim(user: Node, mv: Dictionary) -> void :
	var id: = String(mv.get("id", ""))
	if id in Combatant.DEFENSE_BUFFS or id in Combatant.OTHER_SELF_BUFFS:
		return
	if id in Combatant.STATUS_GESTURES:
		if id in ["growl", "scary_face", "screech", "metal_sound"]:
			var role: = _role(fx_roles(mv), "user")
			Vfx.status_move_fx(user, String(role.fx))
		return


	if bool(mv.get("slam", false)) or bool(StyleA.params(mv).get("body_spin", false)):
		return
	var roles: = fx_roles(mv)
	if not roles.is_empty():
		var role: = _role(roles, "user")
		if not role.is_empty():
			var h: float = user.look_height() if user.has_method("look_height") else 1.0
			Vfx.pmd_fx(String(role.fx), user.global_position + Vector3(0, h * 0.4, 0), user.aim_dir(), role)
		return
	var anim: = String(mv.get("anim", ""))
	if anim == "" or String(mv.get("anim_at", "target")) != "user":
		return
	var h: float = user.look_height() if user.has_method("look_height") else 1.0
	Vfx.flipbook(anim, user.global_position + Vector3(0, h * 0.4, 0), h, String(mv.get("type", "normal")))




static func healing_shares(amount: int) -> Array[int]:
	var n: = mini(6, maxi(0, amount))
	var shares: Array[int] = []
	for i in n:
		shares.append(amount / n + (1 if i < amount % n else 0))
	return shares


func _drain_flow(user: Node, target: Node, amount: int, move_id: = "") -> void :
	if not is_instance_valid(user) or not user.alive():
		return
	var pending: = int(user.get_meta("drain_pending", 0))
	amount = mini(maxi(0, amount), maxi(0, user.max_hp - user.hp - pending))
	if amount == 0:
		return
	var budget: = {"left": amount}
	user.set_meta("drain_pending", pending + amount)
	var fx: = Vfx.moon_drain(user, target, healing_shares(amount))
	fx.mote_arrived.connect( func(i: int, share: int):
		budget.left -= share
		if not is_instance_valid(user):
			return
		user.set_meta("drain_pending", maxi(0, int(user.get_meta("drain_pending", 0)) - share))
		if not user.alive():
			return
		var gained: = mini(share, maxi(0, user.max_hp - user.hp))
		if gained > 0:
			user.heal(gained, {"move": move_id, "kind": "drain"})
			user.heal_bounce()
			fx.gains[i] = gained
			Audio.play_at("sfx/battle/drain_arrive", user.global_position, 0.0, 1.0, true))
	fx.tree_exiting.connect( func():
		if is_instance_valid(user):
			user.set_meta("drain_pending", maxi(0, int(user.get_meta("drain_pending", 0)) - int(budget.left))))



func _play_hit_anim(user: Node, target: Node, mv: Dictionary) -> void :


	if String(mv.id) in ["twister", "dragon_breath", "dragon_rage", "fire_blast", "heat_wave", "astonish", "absorb", "mega_drain", "leech_life", "supersonic", "confusion"]:
		return

	if not (StyleA.params(mv).get("chain_bolt", {}) as Dictionary).is_empty():
		return
	var accent: = bool(StyleA.params(mv).hit_fx)

	if not (StyleA.params(mv).get("wind_hit", {}) as Dictionary).is_empty():
		return
	if ( not (StyleA.params(mv).get("burst", {}) as Dictionary).is_empty() or bool(StyleA.params(mv).get("petal_storm", false))\
	or not (StyleA.params(mv).get("stream_art", {}) as Dictionary).is_empty() or String(StyleA.params(mv).get("aoe_art", "")) != "") and not accent:
		return


	var style_kind: = String(mv.get("kind", "")) == "dash"\
	or (String(mv.get("kind", "")) == "multi_arc" and mv.has("style_a"))
	if (style_kind and not accent) or String(mv.id) in Combatant.WIND_MOVES:
		return
	var roles: = fx_roles(mv)
	var role: = _role(roles, "hit")

	var anim: = String(mv.get("anim", ""))
	var pack: = _legacy_fx(mv) and anim != "" and String(mv.get("anim_at", "target")) == "target"
	if role.is_empty() and not pack:
		return
	var uk: = user.get_instance_id()
	var key: = "%d:%d" % [uk, target.get_instance_id()]
	var gen: = int(_cast_gen.get(uk, 0))
	if int(_anim_played.get(key, -1)) == gen:
		return
	_anim_played[key] = gen
	var h: float = target.look_height() if target.has_method("look_height") else 1.0
	var at: Vector3 = target.global_position + Vector3(0, h * 0.4, 0)
	if accent and not role.is_empty():

		var e: Dictionary = Vfx.PmdFx.entry(String(role.fx))
		role = role.duplicate()
		role["scale"] = h * 1.15 / (float(e.frame[1]) * Vfx.PmdFx.FX_PIXEL_M)
		at = target.global_position + Vector3(0, h * 0.52, 0)
	if not role.is_empty():
		Vfx.pmd_fx(String(role.fx), at, target.global_position - user.global_position, role)
	else:
		Vfx.flipbook(anim, at, h, String(mv.get("type", "normal")))




func play_status_fx(target: Node3D, status: String, at_head: = false) -> void :
	var role: = status_role(status)
	if role.is_empty():
		return
	var h: float = target.look_height() if target.has_method("look_height") else 1.0
	var at: Vector3 = target.global_position + Vector3(0, (h + 0.2) if at_head else h * 0.4, 0)
	Vfx.pmd_fx(String(role.fx), at, _aim(target), role)



func play_stat_fx(target: Node3D, stat_k: String, up: bool) -> void :
	var role: = stat_role(stat_k, up)
	if role.is_empty():
		return
	var h: float = target.look_height() if target.has_method("look_height") else 1.0
	Vfx.pmd_fx(String(role.fx), target.global_position + Vector3(0, h * 0.4, 0), _aim(target), role)



func _aim(target: Node3D) -> Vector3:
	return target.aim_dir() if target.has_method("aim_dir") else Vector3.FORWARD


func _in_cone(user: Node, t: Node, dir: Vector3, r: float, half_angle: float, padding: = 0.4) -> bool:
	var to: Vector3 = t.global_position - user.global_position
	to.y = 0.0
	var d: = to.length()
	if d > r + padding:
		return false
	return d < 0.6 or dir.angle_to(to / d) <= half_angle




func _arc_cast(user: Node, mv: Dictionary, dir: Vector3, miss: Node = null) -> void :
	if user.combat.start_arc_step(dir, String(mv.id) == "astonish", float(mv.get("range", 1.8))):
		await user.combat.wait_arc_step()
		if not is_instance_valid(user) or not user.alive():
			return
		user.facing = dir
	_arc(user, mv, dir, miss)


func _arc(user: Node, mv: Dictionary, dir: Vector3, miss: Node = null, final: = true, splits: = {}, idx: = -1) -> void :
	var r: = float(mv.get("range", 1.8))
	var half: = deg_to_rad(float(mv.get("angle", 90))) / 2.0
	var steel: = String(mv.get("fx", "")) == "steel_claw"
	var legacy: = _legacy_fx(mv)


	var reach: float = minf(r * 0.7, 1.2)
	var at: Vector3 = user.global_position + dir * reach + Vector3(0, 0.7, 0)
	if not steel and legacy:
		Vfx.slash(at, Dex.type_color(mv.type))
	var drew: = false
	var hit_count: = 0
	for t in targets_of(user):
		if t != miss and _in_cone(user, t, dir, r, half):
			var to: Vector3 = t.global_position - user.global_position
			to.y = 0.0
			var d: Vector3 = to.normalized() if to.length() > 0.01 else dir
			if steel and legacy:

				Vfx.steel_claw(t.global_position + Vector3(0, 0.45, 0), d)
				if final:
					Vfx.steel_glint(t.global_position + Vector3(0, 0.45, 0))
				else:
					Vfx.burst(t.global_position + Vector3(0, 0.45, 0), Color(1.0, 0.95, 0.8), 5, 0.2, 3.0)
				drew = true
			hit(user, t, mv, d, 1.0, final, _split_for(splits, t, idx))
			hit_count += 1
	if steel and legacy and not drew:
		Vfx.steel_claw(user.global_position + dir * reach + Vector3(0, 0.45, 0), dir)
	elif ( not _role(fx_roles(mv), "tip").is_empty() or hit_count == 0)\
	and (bool(StyleA.params(mv).whiff_fx) or String(mv.get("kind", "")) != "multi_arc"):



		var h: float = user.look_height() if user.has_method("look_height") else 1.0
		play_reach_fx(user, mv, user.global_position + dir * reach + Vector3(0, h * 0.4, 0), dir)





func play_reach_fx(user: Node, mv: Dictionary, at: Vector3, aim: Vector3) -> void :
	var roles: = fx_roles(mv)
	var role: = _role(roles, "tip")
	if role.is_empty():
		role = _role(roles, "hit")
	if role.is_empty():
		return
	Vfx.pmd_fx(String(role.fx), at, aim, role)



func play_dash_reach_fx(user: Node, mv: Dictionary, dir: Vector3) -> void :
	if not is_instance_valid(user) or not bool(StyleA.params(mv).whiff_fx):
		return
	var h: float = user.look_height() if user.has_method("look_height") else 1.0
	play_reach_fx(user, mv, user.global_position + dir * 0.6 + Vector3(0, h * 0.4, 0), dir)









func _whip(user: Node, mv: Dictionary, dir: Vector3, miss: Node = null) -> void :
	var vcfg: Dictionary = StyleA.params(mv).get("vines", {})
	var tips: = Dex.whip_tips(user.species, mv)
	var reach: = Dex.whip_reach(user.species, mv)
	var tip_r: = float(mv.get("tip_radius", 0.6))
	var grow: = float(vcfg.get("grow_ms", 300.0)) / 1000.0
	var slice: = float(vcfg.get("slice_ms", 80.0)) / 1000.0
	var gap: = float(vcfg.get("gap_ms", 380.0)) / 1000.0
	var cut_at: = grow + slice * 0.5
	var m: = mv.duplicate()
	m["hits"] = tips
	var splits: = {}
	for k in tips:
		if not is_instance_valid(user) or not user.alive() or (k > 0 and not user.combat.can_act(true)):
			return
		var aim: Vector3 = user.aim_dir() if user.has_method("aim_dir") else dir
		var victim: = _whip_victim(user, aim, reach, tip_r, miss)
		Vfx.style_a_vine(user, victim, aim, reach, -1.0 if k % 2 == 0 else 1.0)
		await Battle.fight_timer(cut_at).timeout
		if not is_instance_valid(user) or not user.alive():
			return
		if is_instance_valid(victim) and victim.alive()\
		and user.global_position.distance_to(victim.global_position) <= reach + tip_r:
			var to: Vector3 = victim.global_position - user.global_position
			to.y = 0.0
			hit(user, victim, m, to.normalized() if to.length() > 0.01 else aim, 1.0, k == tips - 1, _split_for(splits, victim, k))
		if k < tips - 1:
			await Battle.fight_timer(maxf(gap - cut_at, 0.0)).timeout




func _whip_victim(user: Node, aim: Vector3, reach: float, tip_r: float, miss: Node) -> Node:
	var best: Node = null
	var best_ahead: = INF
	for t in targets_of(user):
		if t == miss or not is_instance_valid(t) or not t.alive():
			continue
		var to_t: Vector3 = t.global_position - user.global_position
		to_t.y = 0.0
		var ahead: float = to_t.dot(aim)
		if ahead < 0.0:
			continue
		if (to_t - aim * minf(ahead, reach)).length() > tip_r:
			continue
		if ahead < best_ahead:
			best = t
			best_ahead = ahead
	return best


func _multi_arc(user: Node, mv: Dictionary, miss: Node = null) -> void :
	var splits: = {}
	if bool(StyleA.params(mv).get("volley", false)):
		await _seed_volley(user, mv, miss, splits)
		return
	await _multi_arc_contacts(user, mv, miss, splits)


	if bool(StyleA.params(mv).get("thrash", false)):
		Vfx.style_a_thrash_event(user, "end")
		if is_instance_valid(user) and user.alive() and not splits.is_empty():
			if user.apply_status("confusion", user):
				effect_applied.emit(user, user, String(mv.id), "status_confusion", 1)
				Vfx.popup(user.global_position + Vector3(0, user.look_height() * 1.3, 0), "CONFUSED!", _status_color("confusion"), 1.0, "status")


	if String(mv.id) == "close_combat" and is_instance_valid(user):
		for state in splits.values():
			if state.has("total"):
				for stat in ["def", "spd"]:
					if int(user.stages.get(stat, 0)) > -6:
						_change_stage(user, stat, -1, "close_combat")
				break


func _multi_arc_contacts(user: Node, mv: Dictionary, miss: Node, splits: Dictionary) -> void :
	var hits: = int(mv.get("hits", 3))



	var d: Vector3 = user.aim_dir()
	if is_instance_valid(miss):
		d = _miss_dir(user, miss, mv, d)
	var lunge: = mv.duplicate()
	lunge["kind"] = "dash"


	if not mv.has("style_a"):
		lunge["style_a"] = {"hop": 0.25, "ghosts": 0, "spark": 0.8, "debris": 6, "hit_fx": true, "whiff_fx": false}
	lunge["full_contact"] = true



	lunge["range"] = float(mv.get("range", 0.9))
	lunge["speed"] = float(mv.get("charge_speed", 10.0))
	user.combat.hop_to_reach(user.opponent)
	user.start_dash(lunge, d, miss)
	if bool(StyleA.params(mv).get("comet", false)) or bool(StyleA.params(mv).close_barrage):
		user.play_move_anim(lunge)
	user.combat.dash_splits = splits
	var waited: = 0.0
	while is_instance_valid(user) and waited < 2.0 and not user.combat.dash_over():
		await Battle.fight_timer(0.02).timeout
		waited += 0.02


	var landed: = false
	var intended: Node = null
	for k in splits:
		if splits[k] is Dictionary and splits[k].has("total"):
			landed = true
			if intended == null:
				intended = instance_from_id(k)
	if not is_instance_valid(user) or not user.combat._dash_hit or not landed:
		return



	var ported: = mv.has("style_a")
	if ported and not _combo_target_ok(user, intended):
		return
	for i in range(1, hits):
		var interval: = float(mv.get("interval", 0.2))
		var stepping: = false
		if ported:


			if not is_instance_valid(user) or not user.combat.can_act(true) or not _combo_target_ok(user, intended):
				return
			d = user.aim_dir()
			if is_instance_valid(miss):
				d = _miss_dir(user, miss, mv, d)
			stepping = user.combat.start_arc_step(d, false, 1.5)
		await Battle.fight_timer(interval).timeout
		if not is_instance_valid(user) or not user.combat.can_act(true):
			return
		if ported:
			if not _combo_target_ok(user, intended):
				return
		elif is_instance_valid(user.opponent) and not user.opponent.alive():
			return
		d = user.aim_dir()
		if is_instance_valid(miss):
			d = _miss_dir(user, miss, mv, d)
		if stepping:
			await user.combat.wait_arc_step()
			if not is_instance_valid(user) or not user.combat.can_act(true)\
			or (ported and not _combo_target_ok(user, intended)):
				return


		if user.combat.start_arc_step(d, false, 1.5):
			await user.combat.wait_arc_step()
			if not is_instance_valid(user) or not user.combat.can_act(true)\
			or (ported and not _combo_target_ok(user, intended)):
				return
		if ported and not _combo_target_ok(user, intended):
			return

		_arc(user, mv, d, miss, i == hits - 1, splits, i)





func _seed_volley(user: Node, mv: Dictionary, miss: Node, splits: Dictionary) -> void :
	var hits: = int(mv.get("hits", 3))
	var interval: = float(mv.get("interval", 0.16))
	var vsa: = StyleA.params(mv)
	var flight: = float(vsa.flight_ms) / 1000.0
	var own_art: = not (vsa.icicles as Dictionary).is_empty()
	var needles: = bool(vsa.needles)
	for i in hits:
		if not is_instance_valid(user) or not user.combat.can_act(true):
			return
		var d: Vector3 = user.aim_dir()
		if is_instance_valid(miss):
			d = _miss_dir(user, miss, mv, d)
		var foe = user.opponent
		if is_instance_valid(foe) and needles:
			Vfx.style_a_needle(user, foe, i, flight)
		elif is_instance_valid(foe) and not own_art:
			Vfx.style_a_seed_shot(user, foe)
		await Battle.fight_timer(flight).timeout
		if not is_instance_valid(user) or not user.alive():
			return
		_arc(user, mv, user.aim_dir() if not is_instance_valid(miss) else d, miss, i == hits - 1, splits, i)
		if i < hits - 1:
			await Battle.fight_timer(maxf(interval - flight, 0.0)).timeout




func _combo_target_ok(user: Node, target) -> bool:
	return is_instance_valid(target) and target.alive()\
	and is_instance_valid(user.opponent) and user.opponent == target




func _split_for(splits: Dictionary, target: Node, idx: int) -> Dictionary:
	if idx < 0 or not is_instance_valid(target):
		return {}
	var key: int = target.get_instance_id()
	if not splits.has(key):
		splits[key] = {}
	splits[key]["idx"] = idx
	return splits[key]


func _projectiles(user: Node, mv: Dictionary, dir: Vector3, homing: bool, miss: Node = null) -> void :
	var shots: Array[Node] = []
	var n: = int(mv.get("count", 1))
	var spread: = deg_to_rad(float(mv.get("spread", 0.0)))
	var roles: = fx_roles(mv)
	var legacy: = _legacy_fx(mv)
	var travel: = _role(roles, "travel") if not roles.is_empty() else {}
	var sa: Dictionary = StyleA.params(mv)
	var art: = String(sa.get("art", ""))
	if art != "" and art not in ["fire_blast", "dragon_rage"]:
		var ch: float = user.look_height() if user.has_method("look_height") else 1.0
		Vfx.style_a_cue(user.global_position + Vector3(0, ch * 0.54, 0) + dir.normalized() * ch * 0.56, 
			String(mv.get("type", "normal")), ch, dir)
	for i in n:
		if not is_instance_valid(user):
			return
		var d: = dir
		if art == "swift":
			d = dir
		elif homing and not mv.has("drain") and n > 1:


			d = dir.rotated(Vector3.UP, randf_range(-1.3, 1.3))
		elif n > 1:
			d = dir.rotated(Vector3.UP, lerpf( - spread / 2.0, spread / 2.0, float(i) / (n - 1)))
		var p: = Node3D.new()
		p.set_script(ProjectileScript)
		if art == "razor_leaf":


			p.leaf_i = i
			p.launch_delay = 0.0 if i == 0 else (0.04 if i == 2 else 0.08)
			p.final_hit = i == 1
		var shot_mv: = mv
		if art == "air_slash":


			p.leaf_i = i
			p.launch_delay = 0.16 * i
			p.final_hit = i == n - 1
		if art == "air_slash":
			shot_mv = mv.duplicate()
			shot_mv["power"] = float(mv.get("power", 0)) / float(maxi(n, 1))
			if i < n - 1:
				shot_mv.erase("effect")
		if art == "swift":


			p.leaf_i = i
			p.final_hit = i == n - 1
			var mult: Array = sa.get("star_power", [])
			if i < mult.size():
				shot_mv = mv.duplicate()
				shot_mv["power"] = float(mv.get("power", 0)) * float(mult[i])
		p.setup(user, shot_mv, d, homing)
		shots.append(p)
		p.miss_target = miss
		p.hide_body = not travel.is_empty() or art != "" or bool(mv.get("hide_body", false))
		p.legacy_fx = legacy and art == ""
		root().add_child(p)
		var hh: float = user.look_height() if user.has_method("look_height") else 1.0
		p.global_position = user.global_position + Vector3(0, hh * 0.4, 0) + d * 0.5
		var launch: Dictionary = sa.get("launch", {})
		if not launch.is_empty():
			p.global_position = user.global_position + Vector3(0, hh * float(launch.up), 0) + d.normalized() * hh * float(launch.fwd)
		if not travel.is_empty() and String(mv.id) not in ["supersonic", "fire_blast", "dragon_rage"]:
			if String(mv.id) == "leech_life":
				travel = travel.duplicate()
				travel["scale"] = hh * 0.44 / (32.0 * Vfx.PmdFx.FX_PIXEL_M)
			Vfx.pmd_fx_travel(p, String(travel.fx), d, travel)
		elif String(mv.get("anim", "")) != "" and String(mv.get("anim_at", "")) == "travel":
			var h: float = user.look_height() if user.has_method("look_height") else 1.0
			Vfx.flipbook_travel(p, String(mv.get("anim", "")), h, String(mv.get("type", "normal")))
		if homing and i < n - 1:
			await Battle.fight_timer(0.08).timeout

	for shot in shots:
		while is_instance_valid(user) and is_instance_valid(shot) and not shot.cooldown_resolved:
			await get_tree().physics_frame





const STREAM_FRONT_SPEED: = 25.0
const STREAM_MOUTH_AHEAD: = 0.55


const STREAM_RANGE_PAD: = 0.4

func _mouth(user: Node, aim: Vector3, h: = 0.5) -> Vector3:
	var hh: float = user.look_height() if user.has_method("look_height") else 1.0
	return user.global_position + Vector3(0, hh * h, 0) + aim * STREAM_MOUTH_AHEAD




func _stream_lock(user: Node, dir: Vector3, half: float, r: float, padding: = 0.4) -> Node:
	var best: Node = null
	var best_dot: = -2.0
	for t in targets_of(user):
		if not _in_cone(user, t, dir, r, half, padding):
			continue
		var to: Vector3 = t.global_position - user.global_position
		to.y = 0.0
		var dot: = dir.dot(to.normalized()) if to.length_squared() > 0.0001 else 1.0
		if dot > best_dot:
			best_dot = dot
			best = t
	return best



const STREAM_TURN_SPEED: = PI / 9.0
var _stream_tracks: = {}

static func _stream_target_live(target: Variant) -> bool:
	return is_instance_valid(target) and target.alive() and target.hp > 0 and target.global_position.is_finite()

func _physics_process(delta: float) -> void :
	for user in _stream_tracks.keys():
		if not is_instance_valid(user) or not user.is_inside_tree():
			_stream_tracks.erase(user)
			continue
		var state: Dictionary = _stream_tracks[user]
		var dt: float = delta * user.combat.battle_speed()
		if state.finished:
			state.tail -= dt
			if state.tail <= 0.0:
				_stream_tracks.erase(user)
			continue
		var target = state.target
		if user.confusion_t > 0.0 or not _stream_target_live(target):
			continue
		var desired: Vector3 = target.global_position - user.global_position
		desired.y = 0.0
		if desired.length_squared() > 0.0001:
			var angle: float = state.aim.signed_angle_to(desired.normalized(), Vector3.UP)
			state.aim = state.aim.rotated(Vector3.UP, clampf(angle, - STREAM_TURN_SPEED * dt, STREAM_TURN_SPEED * dt)).normalized()




func _stream_aim(user: Node, dir: Vector3, lock: Variant) -> Vector3:
	if _stream_tracks.has(user):
		return _stream_tracks[user].aim
	if user.confusion_t > 0.0:
		return dir


	var t: Node = lock if is_instance_valid(lock) and lock.alive() else null
	if t == null:
		return dir
	var to: Vector3 = t.global_position - user.global_position
	to.y = 0.0
	return to.normalized() if to.length_squared() > 0.0001 else dir





func _flame_front(user: Node, target: Node, r: float, travel: float, t: float, gated: bool, front_reach: = -1.0) -> bool:
	if not gated:
		return true
	return _flame_eta(user, target, r, travel, t, front_reach) <= 0.0




func _flame_eta(user: Node, target: Node, r: float, travel: float, t: float, front_reach: = -1.0) -> float:
	var to: Vector3 = target.global_position - user.global_position
	to.y = 0.0
	var reach: = front_reach if front_reach >= 0.0 else r + STREAM_RANGE_PAD
	var arrived: = travel * (to.length() - STREAM_MOUTH_AHEAD) / maxf(reach, 0.001)
	return arrived - t



func _breath_mouth(user: Node3D, heading: Vector3) -> Vector3:
	return user.sprite.global_position + Vector3.UP * user.look_height() * 0.7 + heading * STREAM_MOUTH_AHEAD

func _breath_point(target: Node3D, heading: Vector3) -> Vector3:
	return target.sprite.global_position + Vector3.UP * target.look_height() * 0.5 - heading * target.look_height() * 0.1

func _breath_axis(user: Node3D, heading: Vector3, lock: Variant) -> Vector3:
	if user.confusion_t <= 0.0 and is_instance_valid(lock) and lock.alive():
		var to: Vector3 = _breath_point(lock, heading) - _breath_mouth(user, heading)
		var flat: = Vector2(to.x, to.z).length()
		return (heading * flat + Vector3.UP * to.y).normalized() if flat > 0.0001 else heading
	return heading



var stream_clash: Node
func _stream_clash() -> Node:
	if stream_clash == null:
		stream_clash = StreamClash.new()
		add_child(stream_clash)
	return stream_clash


func _stream(user: Node, mv: Dictionary, dir: Vector3, miss: Node = null) -> void :
	if String(mv.id) == "twister":
		await _twister(user, mv, dir, miss)
		return
	if bool(StyleA.params(mv).get("petal_storm", false)):
		await _petal_storm(user, mv, dir, miss)
		return
	var heat: = String(mv.id) == "heat_wave"
	var breath: = String(mv.id) == "dragon_breath"
	var breath_fx: Control = null
	var arrivals: = {}
	var slots: = {}
	var generation: int = user.combat.prepare_gen
	var heat_fx: Control = null
	var sart: Dictionary = StyleA.params(mv, user.species).get("stream_art", {})
	var art_fx: Control = null
	var dur: = float(mv.get("duration", 1.0))
	var tick: = float(mv.get("tick", 0.15))
	var r: = float(mv.get("range", 5.0))
	var half: = deg_to_rad(float(mv.get("angle", 35))) / 2.0
	var col: = Dex.type_color(mv.type)
	user.root_t = maxf(user.root_t, dur + float(mv.get("recharge", 0.0)))
	var once: = bool(mv.get("once", false))
	var already: = {}
	var em: GPUParticles3D = null
	if _legacy_fx(mv):
		em = Vfx.emitter(col, 70, 0.4, r / 0.4, 0.18, rad_to_deg(half), Vector3(0, 0, -1), Vector3.ZERO)
		root().add_child(em)
		em.global_position = _mouth(user, dir)
		em.look_at(em.global_position + dir, Vector3.UP)
		em.emitting = true




	var travel: = maxf(r / maxf(float(mv.get("front_speed", STREAM_FRONT_SPEED)), 0.1), 0.05)


	if breath:
		dur += travel
		user.root_t = maxf(user.root_t, dur)
	var stream: Dictionary = fx_roles(mv).get("stream", {}).duplicate()
	if not stream.is_empty():
		stream["travel"] = travel
	var has_art: = not stream.is_empty()
	var beam_art: = VfxBeam.beam_for(String(mv.id)) != ""
	var sweep: = String(mv.id) in Combatant.SWEEP_MOVES
	var padding: = 0.0 if sweep else STREAM_RANGE_PAD
	var front_reach: = r - STREAM_MOUTH_AHEAD if sweep else r + STREAM_RANGE_PAD
	if sweep:
		dur = travel + 0.001


	var nticks: = maxi(1, int(round(float(mv.get("duration", dur)) / tick))) if not (sweep or once) else 1
	var splits: = {}
	var mv_split: = mv
	if nticks > 1 and float(mv.get("power", 0)) > 0.0:
		mv_split = mv.duplicate()
		mv_split["hits"] = nticks


	if beam_art:
		var bstart: Vector3 = user.global_position + Vector3(0, 0.7, 0)
		var reach: = r
		for tg in targets_of(user):
			if _in_cone(user, tg, dir, r, half, padding):
				var along: float = (tg.global_position - user.global_position).dot(dir)
				reach = minf(reach, maxf(along, 1.0))
		VfxBeam.aim(String(mv.id), bstart, dir, reach, "", dur)
		Audio.play_at(VfxBeam.sfx_for(String(mv.id)), user.global_position)
		Vfx.shake(0.25)
	var gated: = has_art or beam_art or not sart.is_empty()
	var lock: Node = _stream_lock(user, dir, half, r, padding) if gated and miss == null else null
	var track: = {"target": lock, "had_target": is_instance_valid(lock), "aim": dir, "finished": false, "tail": 0.6}
	_stream_tracks[user] = track
	var jet_sfx: = String(StyleA.params(mv).get("sfx", ""))
	if jet_sfx != "" and is_instance_valid(user):
		Audio.play_at(jet_sfx, user.global_position)
	if not sart.is_empty():
		art_fx = Vfx.style_a_stream_art(user, lock, dir, sart, front_reach, travel, dur, tick)
		if art_fx != null and miss == null and float(mv.get("power", 0)) > 0.0:
			_stream_clash().register(user, mv, art_fx)

	var jet: Node3D = null

	var mh: = float(stream.get("mouth_h", 0.72))
	if has_art:
		if breath:
			breath_fx = Vfx.dragon_breath(user, lock, dir)
			breath_fx.reach = front_reach
			breath_fx.travel = travel
		elif heat:
			heat_fx = Vfx.heat_wave(user, lock, dir)
			heat_fx.reach = front_reach
			heat_fx.travel = travel
			heat_fx.tick = tick
			heat_fx.duration = dur
		elif sweep:
			Vfx.stream_sweep(user, lock, dir, String(mv.id), front_reach, travel)
		elif String(stream.get("style", "")) == "jet":
			jet = _stream_jet(user, mv, dir, r, stream, lock, travel, mh)
		else:
			_stream_puffs(user, mv, dir, r, half, stream, lock)
	var t: = 0.0
	while t < dur:
		if not is_instance_valid(user):
			break
		if breath and ( not is_instance_valid(breath_fx) or breath_fx.is_queued_for_deletion()):
			break
		if user.combat.prepare_gen != generation or (track.had_target and not _stream_target_live(lock)):
			break
		if not user.can_act():
			if breath and user.combat.can_act(true):

				await Battle.fight_timer(0.02).timeout
				t += 0.02
				continue
			break

		var aim: = _stream_aim(user, dir, lock)
		if em != null:
			em.global_position = _mouth(user, aim)
			em.look_at(em.global_position + aim, Vector3.UP)
		if jet != null and is_instance_valid(jet):
			var mfrom: = _mouth(user, aim, mh)
			VfxBeam.place_jet(jet, mfrom, _jet_dir(user, aim, lock, mh), r + STREAM_RANGE_PAD)


		var wake: = minf(tick, dur - t) if heat or breath else tick
		for tg in targets_of(user):
			if tg == miss:
				continue
			if stream_clash != null and stream_clash.blocked(user):
				continue
			if not _in_cone(user, tg, aim, r, half, padding):
				continue
			if once and already.has(tg):
				continue
			var breath_slot: = -1
			var front_arrived: = _flame_front(user, tg, r, travel, t, gated, front_reach)
			if breath:
				var contact_vector: = _breath_point(tg, aim) - _breath_mouth(user, aim)
				var distance: = contact_vector.length()
				var axis: = _breath_axis(user, aim, lock)
				var beam_length: = front_reach
				if user.confusion_t <= 0.0 and is_instance_valid(lock) and lock.alive():
					beam_length = minf(beam_length, _breath_mouth(user, aim).distance_to(_breath_point(lock, aim)))
				if distance > beam_length + 0.001 or (distance > 0.001 and axis.angle_to(contact_vector / distance) > half):
					continue
				var eta: = travel * distance / maxf(front_reach, 0.001)
				front_arrived = t + 0.001 >= eta
				if not arrivals.has(tg):
					arrivals[tg] = eta
				breath_slot = int(floor((t - float(arrivals[tg]) + 0.001) / tick))
				if breath_slot >= nticks:
					continue
				if breath_slot >= 0:
					wake = minf(wake, maxf(float(arrivals[tg]) + (breath_slot + 1) * tick - t, 0.001))
				if breath_slot < 0 or breath_slot <= int(slots.get(tg, -1)):
					wake = minf(wake, maxf(float(arrivals[tg]) - t, 0.001)) if breath_slot < 0 else wake
					continue
			if front_arrived:
				if breath:
					slots[tg] = breath_slot
				if once:
					already[tg] = true

				if nticks > 1 and mv_split != mv:
					hit(user, tg, mv_split, aim, 1.0, breath_slot == nticks - 1 if breath else t + tick >= dur - 0.001, _split_for(splits, tg, breath_slot if breath else mini(int(t / tick + 0.001), nticks - 1)))
				else:
					hit(user, tg, mv, aim, 1.0, t + tick >= dur)
			else:


				wake = minf(wake, maxf((travel * _breath_mouth(user, aim).distance_to(_breath_point(tg, aim)) / maxf(front_reach, 0.001) - t) if breath else _flame_eta(user, tg, r, travel, t, front_reach), 0.06))
		if sweep:
			wake = minf(wake, maxf(travel - t, 0.001))
		await Battle.fight_timer(wake).timeout
		t += wake
	track.finished = true
	if stream_clash != null and is_instance_valid(user):
		stream_clash.unregister(user)
	if is_instance_valid(breath_fx):
		breath_fx.finish(t < dur or not is_instance_valid(user) or user.combat.prepare_gen != generation)
	if is_instance_valid(heat_fx):
		heat_fx.finish(t < dur or not is_instance_valid(user) or user.combat.prepare_gen != generation)
	if is_instance_valid(art_fx):
		art_fx.finish(t < dur or not is_instance_valid(user))


	if is_instance_valid(em):
		em.emitting = false
		Battle.fight_timer(0.6).timeout.connect(em.queue_free)




func _twister(user: Node, mv: Dictionary, dir: Vector3, miss: Node) -> void :
	var generation: int = user.combat.prepare_gen
	var duration: = float(mv.duration)
	var tick: = float(mv.tick)
	var reach: = float(mv.range)
	var half: = deg_to_rad(float(mv.angle)) * 0.5
	var lock: Node = _stream_lock(user, dir, half, reach) if miss == null and user.confusion_t <= 0.0 else null
	var fx: Control = Vfx.twister(user, lock, dir)
	fx.duration = duration
	fx.travel = maxf(reach / STREAM_FRONT_SPEED, 0.05)
	fx.reach = reach + STREAM_RANGE_PAD
	fx.latch()
	var m: = mv.duplicate()
	var count: = maxi(1, int(round(duration / tick)))
	m["hits"] = count
	var splits: = {}
	var slots: = {}
	var elapsed: = 0.0
	user.root_t = maxf(user.root_t, duration)
	while elapsed < duration:
		if not is_instance_valid(user) or not is_instance_valid(fx) or fx.is_queued_for_deletion():
			return
		if not Battle.in_battle or Battle.pause_for_evolution or not user.alive() or user.is_queued_for_deletion() or user.combat.prepare_gen != generation:
			fx.finish(true)
			return
		if not user.can_act():
			if not user.combat.can_act(true):
				fx.finish(true)
				return

		else:
			var slot: = mini(int(floor(elapsed / tick + 0.001)), count - 1)
			var centre: Vector3 = fx.front(elapsed)
			for target in targets_of(user):
				if not user.can_act():
					break
				if target == miss or not is_instance_valid(target) or not target.alive():
					continue
				if not _in_cone(user, target, dir, reach, half, STREAM_RANGE_PAD):
					continue
				var delta: Vector3 = target.global_position - centre
				if delta.y > fx.body_h * 1.15 or delta.y + target.look_height() < 0.0:
					continue
				delta.y = 0.0

				if delta.length() > fx.body_h * 0.55 + target.look_height() * 0.2:
					continue
				if slot <= int(slots.get(target, -1)):
					continue
				slots[target] = slot
				hit(user, target, m, dir, 1.0, slot == count - 1, _split_for(splits, target, slot))
		var wake: = minf(0.02, duration - elapsed)
		await Battle.fight_timer(wake).timeout
		if is_instance_valid(fx):
			elapsed = fx.age
		else:
			return
	if is_instance_valid(fx):
		fx.finish(false)






func _petal_storm(user: Node, mv: Dictionary, dir: Vector3, miss: Node) -> void :
	var dur: = float(mv.get("duration", 1.8))
	var tick: = float(mv.get("tick", 0.12))
	var rad: = float(mv.get("radius", 8.0))
	var nticks: = maxi(1, int(round(dur / tick)))
	var m: = mv.duplicate()
	m["hits"] = nticks
	var splits: = {}
	user.root_t = maxf(user.root_t, dur)
	Vfx.style_a_petal_storm(user, rad, dur)
	for i in nticks:
		if not is_instance_valid(user) or not user.alive() or not user.combat.can_act(true):
			return
		var aim: Vector3 = user.aim_dir() if user.has_method("aim_dir") else dir
		for t in targets_of(user):
			if t == miss or not is_instance_valid(t) or not t.alive():
				continue
			var to: Vector3 = t.global_position - user.global_position
			to.y = 0.0
			if to.length() > rad:
				continue
			hit(user, t, m, to.normalized() if to.length() > 0.01 else aim, 1.0, i == nticks - 1, _split_for(splits, t, i))
		await Battle.fight_timer(tick).timeout





func _stream_jet(user: Node, mv: Dictionary, dir: Vector3, r: float, cfg: Dictionary, lock: Node, 
		travel: float, mh: float) -> Node3D:
	var aim: = _stream_aim(user, dir, lock)
	return VfxBeam.flame_jet(_mouth(user, aim, mh), _jet_dir(user, aim, lock, mh), 
		r + STREAM_RANGE_PAD, cfg, travel, float(mv.get("duration", 1.0)))




func _jet_dir(user: Node, aim: Vector3, lock: Variant, mh: = 0.72) -> Vector3:
	var t: Node = lock if is_instance_valid(lock) and lock.alive() else null
	if t == null:
		return aim
	var hh: float = t.look_height() * 0.5 if t.has_method("look_height") else 0.5
	var to: Vector3 = t.global_position + Vector3(0, hh, 0) - _mouth(user, aim, mh)
	var flat: = Vector2(to.x, to.z).length()
	return (aim * flat + Vector3.UP * to.y).normalized() if flat > 0.0001 else aim











func _stream_puffs(user: Node, mv: Dictionary, dir: Vector3, r: float, half: float, cfg: Dictionary, 
		lock: Variant) -> void :
	var fx: = String(cfg.get("fx", ""))
	if fx == "":
		return
	var every: = maxf(float(cfg.get("every", 0.03)), 0.02)
	var travel: = maxf(float(cfg.get("travel", 0.25)), 0.05)
	var spread: = clampf(float(cfg.get("spread", 1.0)), 0.0, 1.0)
	var fade_at: = clampf(float(cfg.get("fade", 0.6)), 0.0, 1.0)
	var dur: = float(mv.get("duration", 1.0))
	for i in int(ceil(dur / every)):
		var delay: = i * every
		if delay <= 0.0:
			_spawn_puff(user, dir, r, half, spread, fx, cfg, travel, fade_at, lock)
		else:
			Battle.fight_timer(delay).timeout.connect(
				_spawn_puff.bind(user, dir, r, half, spread, fx, cfg, travel, fade_at, lock))


	var extra = cfg.get("extra")
	if extra is Dictionary and String(extra.get("fx", "")) != "":
		for i in int(ceil(dur / every)):
			var ed: = i * every
			if ed <= 0.0:
				_spawn_puff(user, dir, r, half, spread, String(extra.fx), extra, travel, fade_at, lock)
			else:
				Battle.fight_timer(ed).timeout.connect(_spawn_puff.bind(user, dir, r, half, spread, 
					String(extra.fx), extra, travel, fade_at, lock))
	var smoke: = String(cfg.get("smoke", ""))
	if smoke == "":
		return
	var s_every: = maxf(float(cfg.get("smoke_every", 0.12)), 0.04)
	for i in int(ceil(dur / s_every)):
		var sd: = i * s_every
		if sd <= 0.0:
			_spawn_smoke(user, dir, r, cfg, lock)
		else:
			Battle.fight_timer(sd).timeout.connect(_spawn_smoke.bind(user, dir, r, cfg, lock))






func _spawn_puff(user: Node, dir: Vector3, r: float, half: float, spread: float, fx: String, 
		cfg: Dictionary, travel: float, fade_at: float, lock: Variant) -> void :
	if not is_instance_valid(user) or not user.alive() or (is_instance_valid(lock) and not lock.alive()):
		return

	var aim: = _stream_aim(user, dir, lock)
	var mouth: Vector3 = _mouth(user, aim)
	var d: Vector3 = aim.rotated(Vector3.UP, randf_range( - half * spread, half * spread))
	var role: = cfg.duplicate()
	role["over"] = travel
	var puff: Node3D = Vfx.pmd_fx(fx, mouth, d, role)
	if puff == null:
		return
	var reach: = r + STREAM_RANGE_PAD
	var hh: float = user.look_height() * 0.5 if user.has_method("look_height") else 0.5
	var spr: = puff.get_node_or_null("Sprite")


	var step: = func(p: float):
		if is_instance_valid(puff) and is_instance_valid(user):
			puff.global_position = mouth.lerp(
				user.global_position + Vector3(0, hh, 0) + _stream_aim(user, dir, lock) * reach, p)
	var tw: = Battle.fight_tween(puff)
	tw.tween_method(step, 0.0, 1.0, travel)
	var grow: Array = cfg.get("body_scale", [])
	if spr != null and grow.size() == 2:
		var base: float = spr.pixel_size
		spr.pixel_size = base * float(grow[0])
		tw.parallel().tween_property(spr, "pixel_size", base * float(grow[1]), travel)
	if spr != null and fade_at < 1.0:
		tw.parallel().tween_property(spr, "modulate:a", 0.0, travel * (1.0 - fade_at)).set_delay(travel * fade_at)
	var glow: = float(cfg.get("glow", 0.0))
	if glow <= 0.0:
		return
	var grole: = {"blend": "add", "scale": float(cfg.get("scale", 1.0)) * glow, 
		"range": cfg.get("range", [0, 0]), "over": travel}
	var g: Node3D = Vfx.pmd_fx(fx, mouth, d, grole)
	if g == null:
		return
	var gspr: = g.get_node_or_null("Sprite")
	var gstep: = func(p: float):
		if is_instance_valid(g) and is_instance_valid(user):
			g.global_position = mouth.lerp(
				user.global_position + Vector3(0, hh, 0) + _stream_aim(user, dir, lock) * reach, p)
	var gtw: = Battle.fight_tween(g)
	gtw.tween_method(gstep, 0.0, 1.0, travel)
	if gspr != null:
		gspr.modulate = Color(1, 1, 1, float(cfg.get("glow_alpha", 0.35)))
		gtw.parallel().tween_property(gspr, "modulate:a", 0.0, travel * 0.6).set_delay(travel * 0.4)





func _spawn_smoke(user: Node, dir: Vector3, r: float, cfg: Dictionary, lock: Variant) -> void :
	if not is_instance_valid(user) or not user.alive():
		return
	var smoke: = String(cfg.get("smoke", ""))
	if smoke == "":
		return
	var aim: = _stream_aim(user, dir, lock)
	var at: Vector3 = _mouth(user, aim) + aim * r * randf_range(0.25, 0.9)
	at.y += randf_range(0.0, 0.5)
	var scale: = float(cfg.get("smoke_scale", 0.5))
	var rise: = float(cfg.get("smoke_rise", 1.2))
	for off in [Vector3.ZERO, Vector3(0, 0.35, 0)]:
		var sp: Node3D = Vfx.pmd_fx(smoke, at + off, Vector3.UP, {"fx": smoke, "scale": scale})
		if sp == null:
			continue
		var tw: = Battle.fight_tween(sp)
		tw.tween_property(sp, "global_position", at + off + Vector3(0, rise, 0), 0.6)
		var spr: = sp.get_node_or_null("Sprite")
		if spr != null:

			spr.modulate = Color(0.3, 0.3, 0.34, 0.8)
			tw.parallel().tween_property(spr, "modulate:a", 0.0, 0.6)




func magnitude_windup(level: int) -> float:
	return 0.2 + (clampf(float(level), 4.0, 10.0) - 4.0) / 6.0 * 0.2



const SLAM_CROUCH: = 0.28

const SLAM_SPEED: = 1.5


func _aoe_self(user: Node, mv: Dictionary) -> void :
	if bool(mv.get("arena", false)):
		await _arena_cloud(user, mv)
		return
	if bool(StyleA.params(mv).get("body_spin", false)):
		await _rapid_spin(user, mv)
		return
	var quake: = String(mv.get("fx", "")) == "quake"
	var rad: = float(mv.get("radius", 4.0))
	var col: = Dex.type_color(mv.type)
	var windup: = float(mv.get("windup", 0.4))
	var mag: = int(mv.get("mag_level", 7))
	if quake:
		windup = magnitude_windup(mag)


	var qa: = StyleA.params(mv, user.species)
	var slam: bool = bool(mv.get("slam", false)) and not bool(qa.no_slam) and user.combat._can_launch_jump()
	if bool(qa.quake_tremble):
		user.play_status_gesture("quake_tremble")

	var apex: = 1.0
	if slam:
		apex = (1.5 + 0.5 * (clampf(float(mag), 4.0, 10.0) - 4.0) / 6.0) if quake else 1.7
	var slam_air: float = user.combat.slam_air_time(apex, SLAM_SPEED) if slam else 0.0
	var crouch: = SLAM_CROUCH if slam else 0.0
	user.root_t = maxf(user.root_t, windup + crouch + slam_air + 0.2)


	var tell_col: = col
	if quake:
		tell_col = Color(0.85, 0.4, 0.05).lerp(Color(1.0, 0.08, 0.04), clampf((float(mag) - 4.0) / 6.0, 0.0, 1.0))
	var tell: = Vfx.quake_tell(user.global_position, rad, tell_col)

	var prep: = windup + crouch
	var tau: = 0.0
	while tau < prep:
		if not is_instance_valid(user) or not user.alive():
			_drop_tell(tell)
			return
		var f: = tau / maxf(prep, 0.01)
		Vfx.shake(0.04 + 0.22 * f)
		if quake:
			var a: = randf() * TAU
			Vfx.burst(user.global_position + Vector3(cos(a), 0, sin(a)) * rad * 0.92 + Vector3(0, 0.1, 0), 
				Color(0.5, 0.42, 0.32), 5, 0.4, 1.8, 0.12, 90.0, Vector3.UP, Vector3(0, -4, 0), 0.2)
		if tau >= windup:
			user.combat.body.squash = user.combat.JUMP_SQUASH
		await Battle.fight_timer(0.15).timeout
		tau += 0.15
	if not is_instance_valid(user) or not user.alive():
		_drop_tell(tell)
		return

	if slam:
		if user.combat.start_slam_jump(apex, SLAM_SPEED):
			while is_instance_valid(user) and user.alive() and user.combat.air_t > 0.0:
				Vfx.shake(0.14)
				await Battle.fight_timer(0.05).timeout
		if not is_instance_valid(user) or not user.alive():
			_drop_tell(tell)
			return
	_drop_tell(tell)
	var c: Vector3 = user.global_position
	if not (qa.quake as Dictionary).is_empty():
		var reach: = minf(rad, 4.5)
		if is_instance_valid(user.opponent):
			var fd: Vector3 = user.opponent.global_position - c
			fd.y = 0.0
			reach = clampf(fd.length() + 0.7 * user.opponent.look_height(), 2.0, rad)
		Vfx.style_a_quake(c, user.look_height(), reach)
	elif slam:
		Vfx.quake_slam(c, rad, col, apex)
	else:
		Vfx.shockwave(c, rad, col)
	Vfx.shake(0.5 if not slam else 0.55 + 0.18 * apex)
	if _legacy_fx(mv):
		Vfx.burst(c + Vector3(0, 0.1, 0), col, 40, 0.6, 5.0, 0.16, 80.0, Vector3.UP, Vector3(0, -9, 0), rad * 0.6)
	var ground: = String(mv.get("type", "")) == "ground"
	for t in targets_of(user):


		if ground and t.is_airborne():
			dodge_tell(t, mv.id)
			continue
		var to: Vector3 = t.global_position - c
		to.y = 0.0
		if to.length() <= rad:
			hit(user, t, mv, to.normalized() if to.length() > 0.01 else Vector3.BACK)


	if bool(mv.get("self_destruct", false)) and is_instance_valid(user) and user.alive():
		await Battle.fight_timer(0.3).timeout
		if is_instance_valid(user) and user.alive():
			user.take_damage(user.hp, Vector3.ZERO, 0.0, {"source": user, "move": String(mv.id), "kind": "self_destruct"})






func _arena_cloud(user: Node, mv: Dictionary) -> void :
	var windup: = float(mv.get("windup", 0.3))
	user.root_t = maxf(user.root_t, windup + 0.7)
	await Battle.fight_timer(windup).timeout
	if not is_instance_valid(user) or not user.alive():
		return
	Vfx.style_a_arena_fog(user, "gas" if String(mv.id) == "poison_gas" else "smog")
	await Battle.fight_timer(0.45).timeout
	if not is_instance_valid(user) or not user.alive():
		return
	var acc: = float(mv.get("accuracy", 0.0))
	for n in get_tree().get_nodes_in_group("combatant"):
		if n == user or not is_instance_valid(n) or not n.alive():
			continue
		var to: Vector3 = n.global_position - user.global_position
		to.y = 0.0
		var d: Vector3 = to.normalized() if to.length() > 0.01 else user.aim_dir()
		var eff: = acc * accuracy_scale * _acc_mult(int(user.stages.get("acc", 0))) / _acc_mult(int(n.stages.get("eva", 0)))
		if acc > 0.0 and (debug_force_miss or (eff < 100.0 and randf() * 100.0 >= eff)):
			_announce_miss(user, n, mv)
			continue
		hit(user, n, mv, d)





func _rapid_spin(user: Node, mv: Dictionary) -> void :
	var rad: = float(mv.get("radius", 4.0))
	user.root_t = maxf(user.root_t, 0.65)
	user.play_status_gesture("rapid_spin")
	await Battle.fight_timer(0.13).timeout
	if not is_instance_valid(user) or not user.alive():
		return
	Vfx.status_move_fx(user, "gust_wind")
	await Battle.fight_timer(maxf(float(mv.get("windup", 0.2)) - 0.13, 0.0)).timeout
	if not is_instance_valid(user) or not user.alive():
		return
	var c: Vector3 = user.global_position
	var back: = Vector3.ZERO
	if is_instance_valid(user.opponent):
		back = (c - user.opponent.global_position)
		back.y = 0.0
		back = back.normalized()
	Vfx.style_a_dust(c, user.look_height(), back, 4, 0.8, 0.4, 0.0)
	for t in targets_of(user):
		var to: Vector3 = t.global_position - c
		to.y = 0.0
		if to.length() <= rad:
			hit(user, t, mv, to.normalized() if to.length() > 0.01 else Vector3.BACK)



func _drop_tell(tell) -> void :
	if is_instance_valid(tell):
		tell.queue_free()



func _aim_point(user: Node, dir: Vector3, r: float, miss: Node = null, miss_offset: = 3.0) -> Vector3:
	if is_instance_valid(user.opponent) and user.opponent.alive():
		var p: Vector3 = user.opponent.global_position
		if user.global_position.distance_to(p) <= r:
			if is_instance_valid(miss):
				var side: = Vector3( - dir.z, 0.0, dir.x) * (1.0 if randf() < 0.5 else -1.0)
				p += side * miss_offset + dir * randf_range(-0.8, 0.8)
			return Vector3(p.x, 0.0, p.z)
	var q: Vector3 = user.global_position + dir * r * 0.6
	return Vector3(q.x, 0.0, q.z)


func _aoe_target(user: Node, mv: Dictionary, dir: Vector3, miss: Node = null) -> void :
	var windup: = float(mv.get("windup", 1.0))
	var rad: = float(mv.get("radius", 2.0))


	var ground: = String(mv.get("type", "")) == "ground"
	var cleared: Array = []
	if ground:
		for t in targets_of(user):
			if is_instance_valid(t) and t.combat.is_airborne():
				cleared.append(t)
	var col: = Dex.type_color(mv.type)
	var p: = _aim_point(user, dir, float(mv.get("range", 10.0)), miss, rad + randf_range(0.9, 1.5))
	var tele: = Vfx.disc(rad, Color(col.r, col.g, col.b, 0.3))
	root().add_child(tele)
	tele.global_position = p + Vector3(0, 0.03, 0)
	var pulse: = Battle.fight_tween(tele).set_loops()
	pulse.tween_property(tele, "scale", Vector3(0.85, 1, 0.85), 0.15)
	pulse.tween_property(tele, "scale", Vector3.ONE, 0.15)
	var sky = null
	if bool(StyleA.params(mv).get("sky_strike", false)):
		var sh: float = user.opponent.look_height() if is_instance_valid(user.opponent) else 1.0
		sky = Vfx.style_a_thunder(p, sh, windup)
	var art_kind: = String(StyleA.params(mv).get("aoe_art", ""))
	if art_kind != "":
		var ah: float = user.opponent.look_height() if is_instance_valid(user.opponent) else 1.0
		sky = Vfx.style_a_aoe_art(art_kind, user, p, ah, windup, StyleA.params(mv).get("aoe_cfg", {}))
	await Battle.fight_timer(windup).timeout
	tele.queue_free()
	if not is_instance_valid(user):
		return
	var fx: = String(mv.get("fx", ""))
	if fx == "rock_drop":
		await _rock_tomb(user, mv, p, rad)
		return
	if fx == "psy_rings":
		_psy_strike(user, mv, p, rad)
		return
	if sky != null and is_instance_valid(sky):
		var struck: Array = []
		for t in targets_of(user):
			var d: Vector3 = t.global_position - p
			d.y = 0.0
			if d.length() <= rad:
				struck.append(t)
		sky.strike(struck)
		Vfx.shake(0.3)


		var land_ms: = float((StyleA.params(mv).get("aoe_cfg", {}) as Dictionary).get("land_ms", 0.0))
		if land_ms > 0.0:
			await Battle.fight_timer(land_ms / 1000.0).timeout
			if not is_instance_valid(user):
				return
	elif float(mv.get("power", 0)) > 0.0:
		if VfxBeam.sky(mv.id, p) == null:
			Vfx.bolt(p, col)
		Vfx.shake(0.3)
	elif String(mv.id) in ["stun_spore", "sleep_powder"]:
		var hh: float = user.opponent.look_height() if is_instance_valid(user.opponent) else 1.0
		Vfx.moon_fx(String(mv.id), p, hh).radius = rad
	elif _legacy_fx(mv):
		Vfx.burst(p + Vector3(0, 0.4, 0), col, 50, 1.2, 1.5, 0.14, 180.0, Vector3.UP, Vector3(0, -0.5, 0), rad * 0.8)
	for t in targets_of(user):
		if ground and (t in cleared or t.combat.is_airborne()):
			dodge_tell(t, mv.id)
			continue
		var to: Vector3 = t.global_position - p
		to.y = 0.0
		if to.length() <= rad:
			hit(user, t, mv, to.normalized() if to.length() > 0.01 else dir)



func _body_radius(c: Node) -> float:
	if is_instance_valid(c):
		var cs: = c.get_node_or_null("CollisionShape3D")
		if cs != null and cs.shape is CapsuleShape3D:
			return (cs.shape as CapsuleShape3D).radius
	return 0.35








func _rock_tomb(user: Node, mv: Dictionary, p: Vector3, rad: float) -> void :
	var trap: = float(mv.get("trap", 2.0))
	var avoid: Array = []
	for f in [user, user.opponent]:
		if is_instance_valid(f):
			avoid.append({"pos": f.global_position, "r": _body_radius(f)})
	var hh: float = user.opponent.look_height() if is_instance_valid(user.opponent) else 1.0
	Vfx.tomb_rocks(p, hh, avoid, trap)
	var splits: = {}
	var elapsed: = 0.0
	var landings: = maxi(1, int(mv.get("hits", 7)))
	for i in landings:
		var land: = 0.35 + 0.1 * i if i < landings - 1 else 1.2
		await Battle.fight_timer(land - elapsed).timeout
		elapsed = land
		if not is_instance_valid(user):
			return
		for t in targets_of(user):
			if not is_instance_valid(t) or not t.alive():
				continue
			var to: Vector3 = t.global_position - p
			to.y = 0.0
			if to.length() > rad:
				continue
			var last: = i == landings - 1
			hit(user, t, mv, to.normalized() if to.length() > 0.01 else Vector3.BACK, 1.0, last, _split_for(splits, t, i))
			if last and is_instance_valid(t) and t.alive():
				t.combat.entomb(trap)
				Vfx.popup(t.head_pos(0.15), "Trapped!", Dex.type_color("rock"), 1.0, "status")
		if i == landings - 1:
			Vfx.tomb_cracks(Vector3(p.x, user.global_position.y, p.z), hh)



func _psy_strike(user: Node, mv: Dictionary, p: Vector3, rad: float) -> void :
	for t in targets_of(user):
		var to: Vector3 = t.global_position - p
		to.y = 0.0
		if to.length() <= rad:
			hit(user, t, mv, to.normalized() if to.length() > 0.01 else Vector3.BACK)


func _zone(user: Node, mv: Dictionary, dir: Vector3, miss: Node = null) -> void :
	var rad: = float(mv.get("radius", 2.0))
	var dur: = float(mv.get("duration", 4.0))
	var tick: = float(mv.get("tick", 0.5))
	var col: = Dex.type_color(mv.type)
	var p: = _aim_point(user, dir, float(mv.get("range", 7.0)), miss, rad + randf_range(0.9, 1.5))
	var disc: = Vfx.disc(rad, Color(col.r, col.g, col.b, 0.18))
	root().add_child(disc)
	disc.global_position = p + Vector3(0, 0.03, 0)


	var trapped: Array = []
	if String(StyleA.params(mv).get("aoe_art", "")) == "sand_pit":
		var zh: float = user.opponent.look_height() if is_instance_valid(user.opponent) else 1.0
		Vfx.style_a_sand_pit(user, p, zh, dur, tick, rad)
	if mv.has("trap"):
		for tg in targets_of(user):
			var to0: Vector3 = tg.global_position - p
			to0.y = 0.0
			if to0.length() <= rad:
				tg.combat.entomb(float(mv.trap))
				trapped.append(tg)
	var cloud: GPUParticles3D = null
	if String(mv.id) == "poison_powder":
		var hh: float = user.opponent.look_height() if is_instance_valid(user.opponent) else 1.0
		Vfx.moon_fx("poison_powder", p, hh).radius = rad
	elif _legacy_fx(mv):
		cloud = Vfx.emitter(col, 60, 1.6, 0.4, 0.2, 180.0, Vector3.UP, Vector3(0, 0.3, 0), rad * 0.9)
		root().add_child(cloud)
		cloud.global_position = p + Vector3(0, 0.6, 0)
		cloud.emitting = true
	var t: = 0.0
	while t < dur and is_instance_valid(user):
		for tg in targets_of(user):
			var to: Vector3 = tg.global_position - p
			to.y = 0.0
			if to.length() <= rad:
				hit(user, tg, mv, Vector3.ZERO)
		await Battle.fight_timer(tick).timeout
		t += tick

	if not is_instance_valid(user):
		for tg in trapped:
			if is_instance_valid(tg):
				tg.combat.entomb(0.0)

	if is_instance_valid(cloud):
		cloud.emitting = false
	if is_instance_valid(disc):
		Battle.fight_tween(disc).tween_property(disc, "scale", Vector3(0.01, 1, 0.01), 0.4)
	Battle.fight_timer(1.8).timeout.connect( func():
		if is_instance_valid(cloud):
			cloud.queue_free()
		if is_instance_valid(disc):
			disc.queue_free())


func _debuff(user: Node, mv: Dictionary) -> void :
	var rad: = float(mv.get("radius", 6.0))
	var gesture: = String(mv.get("id", "")) in Combatant.STATUS_GESTURES
	if gesture:
		user.play_status_gesture(String(mv.id))
	else:
		Vfx.shockwave(user.global_position, rad, Dex.type_color(mv.type), 0.15)
	for t in targets_of(user):
		if t.global_position.distance_to(user.global_position) <= rad:
			var before: int = t.stages.get(String(mv.stat), 0)
			_change_stage(t, String(mv.stat), int(mv.stages), String(mv.get("id", "")), user)
			if gesture:
				if String(mv.id) == "leer":
					Vfx.leer_rays(user, t)
				if int(t.stages.get(String(mv.stat), 0)) != before:
					t.play_status_gesture("reaction")


func _clones(user: Node, mv: Dictionary) -> void :
	var dur: = float(mv.get("duration", 5.0))
	user.evasion_t = dur
	user.evasion = float(mv.get("evasion", 0.4))
	effect_applied.emit(user, user, String(mv.id), "evasion", 1)
	var spr: Sprite3D = user.sprite
	for i in int(mv.get("count", 2)):
		var c: Sprite3D = spr.duplicate()
		c.modulate = Color(spr.modulate, 0.55)
		c.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		user.add_child(c)
		var side: = -1.0 if i % 2 == 0 else 1.0
		var a: = Vector3(side * 1.1, 0, 0.2)
		var b: = Vector3(side * 0.7, 0, -0.5)
		c.position = a
		var tw: = Battle.fight_tween(c).set_loops()
		tw.tween_property(c, "position", b, 0.35).set_trans(Tween.TRANS_SINE)
		tw.tween_property(c, "position", a, 0.35).set_trans(Tween.TRANS_SINE)
		Battle.fight_timer(dur).timeout.connect(c.queue_free)






func _bind_contact(user: Node, target: Node, mv: Dictionary, dir: Vector3) -> bool:
	if is_instance_valid(user.combat.binding) or is_instance_valid(target.combat.binding)\
	or is_instance_valid(user.combat.seismic_throw) or is_instance_valid(target.combat.seismic_throw)\
	or target.look_height() > user.look_height() * 2.0:
		return false

	var grab: = BodySize.contact(user.combat.body_radius(), target.combat.body_radius(), Combatant.HIT_RANGE) + 0.1
	if user.global_position.distance_to(target.global_position) > (6.0 if String(mv.kind) == "whip" else grab):
		return false
	var hold: = preload("res://scripts/bind_hold.gd").new()
	hold.setup(user, target, mv, dir)
	(get_tree().current_scene if get_tree().current_scene != null else get_tree().root).add_child(hold)
	user.enter_impact(0.07, "attacker")
	target.enter_impact(0.07, "target")
	var sa: = StyleA.params(mv, user.species)
	sa["knockback"] = 0.0
	target.style_a_hit(dir, 0.07, sa)
	Vfx.style_a_impact(target.global_position, target.look_height(), dir, 1.0, 10, Color(0, 0, 0, 0), true, Color(0, 0, 0, 0), true, -1.0, 
		BodySize.impact_back(target.combat.body_radius(), target.look_height()))
	Vfx.flash_white(target, 0.115)
	Vfx.camera_punch()
	Vfx.shake(0.04 * target.look_height(), 0.24)
	hit_landed.emit(user, target, {"move": mv.id, "damage": 0, "eff": Dex.effectiveness(mv.type, target.types), "capture": true, "cast_id": int(mv.get("_cast_id", 0))})
	return true


func _bind_reach(user: Node, mv: Dictionary, dir: Vector3, miss: Node) -> void :
	var target: Node = user.opponent
	var hold: = preload("res://scripts/bind_hold.gd").new()
	hold.setup_reach(user, target, mv, dir, miss)
	(get_tree().current_scene if get_tree().current_scene != null else get_tree().root).add_child(hold)
	while is_instance_valid(hold) and hold.reaching:
		await get_tree().physics_frame
