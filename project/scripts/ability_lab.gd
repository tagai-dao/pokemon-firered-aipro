extends Node3D






const Dex: = preload("res://scripts/dex.gd")
const MonScript: = preload("res://scripts/stats/mon.gd")
const Abilities: = preload("res://scripts/abilities.gd")
const CREATURE_SCENE: = "res://scenes/creature.tscn"


const ROWS: = [
	["blaze", "pinch"], ["overgrow", "pinch"], ["torrent", "pinch"], ["swarm", "pinch"], 
	["guts", "guts"], 
	["limber", "status", "paralysis"], ["insomnia", "status", "sleep"], ["vital_spirit", "status", "sleep"], 
	["water_veil", "status", "burn"], ["own_tempo", "status", "confusion"], ["inner_focus", "status", "flinch"], 
	["hyper_cutter", "drop", "atk"], ["clear_body", "drop", "spe"], ["keen_eye", "drop", "acc"], 
	["soundproof", "sound"], 
	["water_absorb", "absorb", "water"], ["volt_absorb", "absorb", "electric"], 
	["flash_fire", "absorb", "fire"], 
	["shell_armor", "crit"], ["battle_armor", "crit"], 
	["shield_dust", "dust"], ["rock_head", "recoil"], 
	["thick_fat", "thick_fat"], ["adaptability", "stab"], 
	["intimidate", "intimidate"], 
	["static", "contact"], ["poison_point", "contact"], ["flame_body", "contact"], 
	["effect_spore", "contact"], ["cute_charm", "contact"], 
	["synchronize", "sync"], ["shed_skin", "shed"], ["natural_cure", "cure"], ["early_bird", "sleep"], 
	["compound_eyes", "eyes"], ["serene_grace", "serene"], ["sturdy", "sturdy"], ["pressure", "pressure"], 
	["liquid_ooze", "ooze"], ["sticky_hold", "theft"], ["oblivious", "love"], 
	["arena_trap", "trap"], ["magnet_pull", "trap"], 
]

@onready var subject: Creature = $Subject
@onready var cam: Node = $CameraRig

var _sel: = 0
var _sp_i: = 0
var _foe: Creature = null
var _info: RichTextLabel
var _log: Array = []
var _debug_trigger: = false


func _ready() -> void :
	var battle: Node = get_node("/root/Battle")
	battle.in_battle = true
	battle._intro = false
	battle._ending = false
	battle._battle_paused = false
	battle.speed = 1.0
	_build_arena()
	subject.add_to_group("combatant")
	subject.remove_from_group("wild")
	subject.is_wild = false
	subject.side = 0
	subject.immortal = true
	subject.mode = Creature.Mode.DUMMY
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ability="):
			for i in ROWS.size():
				if ROWS[i][0] == a.substr(10):
					_sel = i
		elif a == "--trigger":
			_debug_trigger = true
	_build_ui()
	_reset()
	if _debug_trigger:
		await get_tree().create_timer(1.5).timeout
		_trigger()


func _exit_tree() -> void :
	var battle: Node = get_node_or_null("/root/Battle")
	if battle != null:
		battle.in_battle = false


func _build_arena() -> void :
	var ground: = MeshInstance3D.new()
	var pm: = PlaneMesh.new()
	pm.size = Vector2(40, 40)
	var m: = StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/textures/ground_path.png")
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	pm.material = m
	ground.mesh = pm
	add_child(ground)
	var sb: = StaticBody3D.new()
	var cs: = CollisionShape3D.new()
	var bs: = BoxShape3D.new()
	bs.size = Vector3(40, 1, 40)
	cs.shape = bs
	sb.add_child(cs)
	sb.position = Vector3(0, -0.5, 0)
	add_child(sb)


func _build_ui() -> void :
	var layer: = CanvasLayer.new()
	add_child(layer)
	_info = RichTextLabel.new()
	_info.bbcode_enabled = true
	_info.scroll_active = false
	_info.position = Vector2(16, 12)
	_info.size = Vector2(620, 700)
	_info.add_theme_font_size_override("normal_font_size", 16)
	_info.add_theme_font_size_override("bold_font_size", 16)
	layer.add_child(_info)


func _unhandled_key_input(e: InputEvent) -> void :
	if not e.pressed or e.echo:
		return
	match e.keycode:
		KEY_UP, KEY_Q:
			_select(_sel - 1)
		KEY_DOWN, KEY_E:
			_select(_sel + 1)
		KEY_SPACE:
			_trigger()
		KEY_R:
			_reset()
		KEY_TAB:
			_sp_i += 1
			_reset()


func _select(i: int) -> void :
	_sel = posmod(i, ROWS.size())
	_sp_i = 0
	_reset()


func _ability() -> String:
	return ROWS[_sel][0]



func _species_with(ability: String) -> Array:
	var out: Array = []
	for sp in Dex.all_species():
		if Dex.species(sp).get("abilities", []).has(ability):
			out.append(sp)
	return out


func _reset() -> void :
	_clear_foe()
	var ab: = _ability()
	var carriers: = _species_with(ab)
	var sp: String = carriers[posmod(_sp_i, carriers.size())] if not carriers.is_empty() else "Pikachu"
	subject.species = sp
	subject.level = 25
	subject.mon = null
	subject.apply_species()
	subject.global_position = Vector3(0, 0.1, 2)
	subject.mon.ability_override = ab
	var c: Combatant = subject.combat
	c.flash_fire = false
	c.ability_entered = true
	c.clear_status()
	c.confusion_t = 0.0
	c.stun_t = 0.0
	subject.stages.clear()
	subject.hp = subject.max_hp
	subject.mon.hp = subject.hp
	if ROWS[_sel][1] == "absorb" and ab in ["water_absorb", "volt_absorb"]:
		subject.hp = subject.max_hp / 2
		subject.mon.hp = subject.hp
	subject.refresh_label()
	_log.clear()
	_note("ready: ability is OFF. Press SPACE.")
	_refresh()


func _ensure_foe() -> Creature:
	if is_instance_valid(_foe):
		return _foe
	var m = MonScript.create("Rattata", 25)
	m.heal_full()
	_foe = (load(CREATURE_SCENE) as PackedScene).instantiate()
	_foe.mon = m
	_foe.species = "Rattata"
	_foe.level = 25
	_foe.position = Vector3(0, 0.1, -2.5)
	add_child(_foe)
	_foe.remove_from_group("wild")
	_foe.side = 1
	_foe.is_wild = false
	_foe.immortal = true
	_foe.add_to_group("combatant")
	_foe.mode = Creature.Mode.DUMMY
	_foe.opponent = subject
	subject.opponent = _foe
	return _foe


func _clear_foe() -> void :
	if is_instance_valid(_foe):
		_foe.queue_free()
	_foe = null


func _mv(id: String) -> Dictionary:
	return Dex.move(id).duplicate()


func _trigger() -> void :
	var moves: Node = get_node("/root/Moves")
	var row: Array = ROWS[_sel]
	var arg: String = row[2] if row.size() > 2 else ""
	var hp0: int = subject.hp
	match row[1]:
		"pinch":
			subject.hp = maxi(1, subject.max_hp / 4)
			subject.mon.hp = subject.hp
			_note("HP dropped to 1/4: the %s boost switches on" % Abilities.PINCH.get(_ability(), "?"))
		"guts":
			var ok: bool = subject.apply_status("burn", null)
			_note("burned: Guts %s" % ("switches on (Attack x1.5, no burn halving)" if ok else "(not applied)"))
		"status":
			var ok: = false
			match arg:
				"confusion":
					ok = subject.combat.confuse()
				_:
					ok = subject.apply_status(arg, null)
			_note("%s attempted: %s" % [arg, "LANDED (ability failed!)" if ok else "blocked"])
		"drop":
			moves._change_stage(subject, arg, -1, "growl", self)
			_note("a foe lowers %s: stage is now %d" % [arg, int(subject.stages.get(arg, 0))])
		"sound":
			moves._change_stage(subject, "atk", -1, "growl", self)
			_note("Growl: Attack stage %d" % int(subject.stages.get("atk", 0)))
		"absorb":
			Abilities.absorb(subject, arg)
			_note("a %s move lands: HP %d -> %d" % [arg, hp0, subject.hp])
		"crit":
			var foe: = _ensure_foe()
			moves.debug_force_crit = true
			moves.hit(foe, subject, _mv("tackle"), Vector3.BACK)
			moves.debug_force_crit = false
			_note("forced crit Tackle: HP %d -> %d (no CRITICAL popup = blocked)" % [hp0, subject.hp])
		"dust":
			var foe: = _ensure_foe()
			var mv: = _mv("ember")
			mv["effect"] = {"status": "burn", "chance": 1.0}
			moves.hit(foe, subject, mv, Vector3.BACK)
			_note("Ember with a sure burn: status = '%s'" % String(subject.status))
		"recoil":
			var foe: = _ensure_foe()
			var h: int = subject.hp
			moves.hit(subject, foe, _mv("double_edge"), Vector3.FORWARD)
			_note("Double-Edge: own HP %d -> %d (no recoil = Rock Head)" % [h, subject.hp])
		"thick_fat":
			var foe: = _ensure_foe()
			moves.hit(foe, subject, _mv("ember"), Vector3.BACK)
			_note("Ember: HP %d -> %d (halved)" % [hp0, subject.hp])
		"stab":
			var foe: = _ensure_foe()
			subject.types = ["normal"]
			var f0: int = foe.hp
			moves.hit(subject, foe, _mv("tackle"), Vector3.FORWARD)
			_note("same-type Tackle: foe HP %d -> %d (STAB x2)" % [f0, foe.hp])
		"intimidate":
			var foe: = _ensure_foe()
			foe.stages["atk"] = 0
			Abilities.on_enter(subject)
			_note("enters the field: foe Attack stage %d" % int(foe.stages.get("atk", 0)))
		"contact":
			var foe: = _ensure_foe()
			subject.mon.gender = "female"
			foe.mon.gender = "male"
			foe.combat.clear_status()
			var tries: = 0
			while String(foe.status) == "" and not foe.combat.is_infatuated() and tries < 40:
				subject.combat.contact_cast = 0
				moves.hit(foe, subject, _mv("tackle"), Vector3.BACK)
				tries += 1
			_note("the foe's contact Tackle (30%% per cast): %s after %d hits" % [String(foe.status) if String(foe.status) != "" else ("in love" if foe.combat.is_infatuated() else "nothing"), tries])
		"sync":
			var foe: = _ensure_foe()
			foe.combat.clear_status()
			subject.apply_status("poison", foe)
			_note("poisoned by the foe: the foe is now '%s'" % String(foe.status))
		"shed":
			subject.apply_status("burn", null)
			_note("burned: Shed Skin sheds it (1/3 every 2 s), wait...")
		"cure":
			subject.apply_status("poison", null)
			Abilities.on_switch_out(subject)
			_note("poisoned, then switched out: status '%s'" % String(subject.status))
		"sleep":
			subject.apply_status("sleep", null)
			_note("asleep: Early Bird halves it (%.1f s)" % subject.combat.status_t)
		"eyes":
			var mv: = _mv("tackle")
			_note("Tackle accuracy x1.3: %.0f%% -> %.0f%%" % [moves.hit_chance(_ensure_foe(), mv) * 100.0, moves.hit_chance(subject, mv) * 100.0])
		"serene":
			var foe: = _ensure_foe()
			var mv: = _mv("ember")
			mv["effect"] = {"status": "burn", "chance": 0.5}
			var n: = 0
			for i in 200:
				foe.combat.clear_status()
				moves.hit(subject, foe, mv, Vector3.FORWARD)
				if String(foe.status) == "burn":
					n += 1
			_note("a 50%% burn lands %d/200 times (about 100%%)" % n)
		"sturdy":
			var foe: = _ensure_foe()
			var mv: = _mv("fissure")
			moves.hit(foe, subject, mv, Vector3.BACK)
			_note("Fissure (one-hit KO): HP %d -> %d" % [hp0, subject.hp])
		"pressure":
			var foe: = _ensure_foe()
			Abilities.on_enter(subject)
			_note("foe move PP cost x%.1f" % Abilities.pressure_mult(foe))
		"ooze":
			var foe: = _ensure_foe()
			foe.hp = foe.max_hp / 2
			var f0: int = foe.hp
			moves.hit(foe, subject, _mv("giga_drain"), Vector3.BACK)
			_note("the foe's Giga Drain hurts it: HP %d -> %d" % [f0, foe.hp])
		"theft":
			var foe: = _ensure_foe()
			subject.mon.held = "leftovers"
			foe.mon.held = ""
			moves.hit(foe, subject, _mv("thief"), Vector3.BACK)
			_note("Thief: still holds '%s'" % String(subject.mon.held))
		"love":
			var foe: = _ensure_foe()
			subject.mon.gender = "female"
			foe.mon.gender = "male"
			var ok: bool = subject.combat.infatuate(foe)
			_note("Attract: %s" % ("LANDED (ability failed!)" if ok else "blocked"))
		"trap":
			var foe: = _ensure_foe()
			foe.mon.ability_override = _ability()
			subject.types = ["steel"] if _ability() == "magnet_pull" else ["normal"]
			var blocked: bool = get_node("/root/Battle").escape_blocked(subject)
			_note("the trainer tries to RUN: %s" % ("CAN'T ESCAPE!" if blocked else "free to go"))
	_refresh()


func _note(s: String) -> void :
	_log.append(s)
	if _log.size() > 6:
		_log.pop_front()


func _process(_delta: float) -> void :
	_refresh()


func _refresh() -> void :
	if _info == null or subject.mon == null:
		return
	var s: = "[b]ABILITY LAB[/b]   ↑/↓ ability · SPACE trigger · R reset · TAB species\n\n"
	for i in ROWS.size():
		var line: String = Abilities.ability_name(ROWS[i][0])
		s += ("[color=#ffd23a]> %s[/color]\n" % line) if i == _sel else ("   %s\n" % line)
	var ab: = _ability()
	s += "\n[b]%s[/b] on %s Lv%d: %s\n" % [Abilities.ability_name(ab), subject.species, subject.level, String(Dex.ability(ab).get("desc", ""))]
	s += "HP %d/%d  status '%s'  aura '%s'\n" % [subject.hp, subject.max_hp, String(subject.status), String(subject.combat.ability_aura)]
	for l in _log:
		s += "- %s\n" % l
	_info.text = s
