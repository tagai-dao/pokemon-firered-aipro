extends RefCounted




const Dex: = preload("res://scripts/dex.gd")


const PINCH: = {"overgrow": "grass", "blaze": "fire", "torrent": "water", "swarm": "bug"}
const PINCH_MULT: = 1.5
const GUTS_MULT: = 1.5

const IMMUNE: = {"limber": "paralysis", "insomnia": "sleep", "vital_spirit": "sleep", 
	"water_veil": "burn", "own_tempo": "confusion", "inner_focus": "flinch"}


const ABSORB: = {"water_absorb": "water", "volt_absorb": "electric", "flash_fire": "fire"}
const NO_CRIT: = ["shell_armor", "battle_armor"]
const SOUND_MOVES: = ["growl", "roar", "sing", "supersonic", "screech", "snore", "uproar", 
	"metal_sound", "grass_whistle", "perish_song"]


const CONTACT_KINDS: = ["dash", "arc", "multi_arc", "whip"]
const CONTACT_CHANCE: = 0.3
const CONTACT: = {"static": ["paralysis"], "poison_point": ["poison"], "flame_body": ["burn"], 
	"effect_spore": ["poison", "paralysis", "sleep"], "cute_charm": ["love"]}
const CONTACT_TYPE: = {"static": "electric", "poison_point": "poison", "flame_body": "fire", 
	"effect_spore": "grass", "cute_charm": "normal"}
const STATUS_WORDS: = {"burn": "BURNED!", "poison": "POISONED!", "paralysis": "PARALYZED!", "sleep": "ASLEEP!"}
const SHED_SKIN_EVERY: = 2.0
const SHED_SKIN_CHANCE: = 1.0 / 3.0
const EARLY_BIRD_SLEEP: = 0.5
const COMPOUND_EYES_ACC: = 1.3
const SERENE_GRACE_CHANCE: = 2.0
const PRESSURE_PP: = 1.5
const THICK_FAT_MULT: = 0.5
const ADAPTABILITY_STAB: = 2.0 / 1.5


static func id(c) -> String:
	if c == null or not is_instance_valid(c) or c.get("mon") == null or c.mon == null:
		return ""
	return String(c.mon.ability)


static func ability_name(ability_id: String) -> String:
	return String(Dex.ability(ability_id).get("name", ability_id.to_upper()))



static func live(c) -> bool:
	return is_instance_valid(c) and Battle.in_battle


static func in_pinch(c) -> bool:
	return c.hp > 0 and c.hp * 3 <= c.max_hp


static func has_status(c) -> bool:
	return c.mon != null and c.mon.PERSIST_STATUS.has(String(c.status))



static func glow(c) -> Dictionary:
	if not live(c) or c.hp <= 0:
		return {}
	var a: = id(c)
	if PINCH.has(a) and in_pinch(c):
		return {"key": "pinch", "text": "PINCH!", "type": PINCH[a]}
	if a == "guts" and has_status(c):
		return {"key": "guts", "text": "GUTS!", "type": "fighting"}
	if a == "flash_fire" and c.combat.flash_fire:
		return {"key": "flash_fire", "text": "FLASH FIRE!", "type": "fire"}
	return {}



static func power_mult(user, type: String) -> float:
	var g: = glow(user)
	if g.is_empty():
		return 1.0
	if g.key == "pinch" or g.key == "flash_fire":
		return PINCH_MULT if g.type == type else 1.0
	return 1.0



static func atk_mult(c) -> float:
	return GUTS_MULT if id(c) == "guts" and live(c) and has_status(c) else 1.0


static func ignores_burn(c) -> bool:
	return id(c) == "guts"



static func damage_cue(user, target, type: String, stab: bool) -> void :
	if id(target) == "thick_fat" and (type == "fire" or type == "ice"):
		show(target, "THICK FAT!", type)
	if stab and id(user) == "adaptability":
		show(user, "ADAPTABILITY!", type)


static func damage_mult(user, target, type: String, stab: bool) -> float:
	var m: = 1.0
	if id(target) == "thick_fat" and (type == "fire" or type == "ice"):
		m *= THICK_FAT_MULT
	if stab and id(user) == "adaptability":
		m *= ADAPTABILITY_STAB
	return m



static func absorbs(target, type: String) -> bool:
	return ABSORB.get(id(target), "") == type and type != ""



static func absorb(target, type: String) -> bool:
	var a: = id(target)
	if not absorbs(target, type):
		return false
	match a:
		"water_absorb", "volt_absorb":
			var gain: = mini(maxi(1, target.max_hp / 4), target.max_hp - target.hp)
			if gain > 0:
				target.heal(gain, {"kind": "ability", "popup_text": "+%d" % gain})
		"flash_fire":
			target.combat.flash_fire = true
	show(target, ability_name(a), type)
	return true


static func blocks_status(c, s: String) -> bool:
	return IMMUNE.get(id(c), "") == s


static func blocks_crit(c) -> bool:
	return id(c) in NO_CRIT



static func blocks_drop(c, stat: String) -> bool:
	match id(c):
		"clear_body":
			return true
		"hyper_cutter":
			return stat == "atk"
		"keen_eye":
			return stat == "acc"
	return false


static func blocks_sound(c, move_id: String) -> bool:
	return id(c) == "soundproof" and move_id in SOUND_MOVES


static func blocks_recoil(c) -> bool:
	return id(c) == "rock_head"


static func blocks_effect(c) -> bool:
	return id(c) == "shield_dust"



static func show(c, text: String, type: = "normal") -> void :
	if not is_instance_valid(c):
		return
	var vfx: Node = c._vfx()
	vfx.popup(c.head_pos(0.7), text, Dex.type_color(type) if type != "normal" else Color.WHITE, 1.0, "status", 1, "", "", c.get_instance_id())
	vfx.endeavor_aura(c, 0.7, false, type)



static func on_enter(c) -> void :
	if id(c) == "pressure" and live(c):
		show(c, "PRESSURE!", "normal")
		return
	if id(c) != "intimidate" or not live(c):
		return
	show(c, "INTIMIDATE!", "normal")
	for n in c.get_tree().get_nodes_in_group("combatant"):
		if is_instance_valid(n) and n != c and n.side != c.side and n.alive():
			Moves._change_stage(n, "atk", -1, "intimidate", c)



static func on_contact(user, target, mv: Dictionary) -> void :
	var a: = id(target)
	if not CONTACT.has(a) or not is_instance_valid(user) or user == target or not user.alive():
		return
	if not String(mv.get("kind", "")) in CONTACT_KINDS:
		return
	var cast_id: = int(mv.get("_cast_id", 0))
	if cast_id != 0:
		if int(target.combat.contact_cast) == cast_id:
			return
		target.combat.contact_cast = cast_id
	if randf() >= CONTACT_CHANCE:
		return
	var options: Array = CONTACT[a]
	var pick: String = options[randi() % options.size()]
	if pick == "love":
		if user.combat.infatuate(target):
			show(target, ability_name(a) + "!", "normal")
			Vfx.popup(user.head_pos(0.3), "INFATUATED!", Color("f2a9cc"), 1.0, "status", 1, "", "", user.get_instance_id())
		return
	if user.status == "" and user.apply_status(pick, target):
		show(target, ability_name(a) + "!", CONTACT_TYPE[a])
		Vfx.popup(user.head_pos(0.3), STATUS_WORDS.get(pick, pick.to_upper() + "!"), Dex.type_color(CONTACT_TYPE[a]), 1.0, "status", 1, "", "", user.get_instance_id())



static func on_status(c, s: String, source) -> void :
	if id(c) != "synchronize" or not s in ["burn", "poison", "paralysis"]:
		return
	if not is_instance_valid(source) or source == c or source.side == c.side or not source.alive() or source.status != "":
		return
	if source.apply_status(s, c):
		show(c, "SYNCHRONIZE!", "psychic")
		Vfx.popup(source.head_pos(0.3), STATUS_WORDS.get(s, s.to_upper() + "!"), Dex.type_color("psychic"), 1.0, "status", 1, "", "", source.get_instance_id())



static func sleep_mult(c) -> float:
	return EARLY_BIRD_SLEEP if id(c) == "early_bird" else 1.0



static func on_switch_out(c) -> void :
	if id(c) == "natural_cure" and c.status != "":
		c.combat.clear_status()
		show(c, "NATURAL CURE!", "grass")



static func shed_skin(c, delta: float) -> void :
	if id(c) != "shed_skin" or not live(c) or c.status == "":
		c.combat.shed_t = 0.0
		return
	c.combat.shed_t += delta
	if c.combat.shed_t < SHED_SKIN_EVERY:
		return
	c.combat.shed_t = 0.0
	if randf() < SHED_SKIN_CHANCE:
		c.combat.clear_status()
		show(c, "SHED SKIN!", "normal")


static func acc_mult(c) -> float:
	return COMPOUND_EYES_ACC if id(c) == "compound_eyes" else 1.0


static func chance_mult(c) -> float:
	return SERENE_GRACE_CHANCE if id(c) == "serene_grace" else 1.0



static func blocks_ohko(c) -> bool:
	return id(c) == "sturdy"


static func blocks_theft(c) -> bool:
	return id(c) == "sticky_hold"


static func blocks_love(c) -> bool:
	return id(c) == "oblivious"



static func ooze(c) -> bool:
	return id(c) == "liquid_ooze"



static func pressure_mult(user) -> float:
	if not live(user):
		return 1.0
	for n in user.get_tree().get_nodes_in_group("combatant"):
		if is_instance_valid(n) and n.side != user.side and n.alive() and id(n) == "pressure":
			return PRESSURE_PP
	return 1.0



static func trapper(fighter):
	if not is_instance_valid(fighter):
		return null
	for n in fighter.get_tree().get_nodes_in_group("combatant"):
		if not is_instance_valid(n) or n == fighter or n.side == fighter.side or not n.alive():
			continue
		var a: = id(n)
		if a == "arena_trap" and not fighter.combat.floats():
			return n
		if a == "magnet_pull" and "steel" in fighter.types:
			return n
	return null
