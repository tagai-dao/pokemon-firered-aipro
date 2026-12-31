extends RefCounted

const MODELS := {
	"beauty": "beauty", "bird_keeper": "bird_keeper", "black_belt": "black_belt",
	"bug_catcher": "bug_catcher", "burglar": "burglar", "camper": "camper",
	"channeler": "channeler", "engineer": "engineer", "fisherman": "fisherman",
	"gamer": "gamer", "gentleman": "gentleman", "hiker": "hiker", "juggler": "juggler",
	"lass": "lass", "picnicker": "picnicker", "poke_maniac": "poke_maniac",
	"psychic": "psychic", "punk_guy": "punk_guy", "rocker": "rocker",
	"roughneck": "roughneck", "sailor": "sailor", "scientist": "scientist_trainer",
	"super_nerd": "super_nerd", "tamer": "tamer",
}

const SHEETS := {
	"npc_lorelei": "lorelei", "npc_bruno": "bruno", "npc_agatha": "agatha", "npc_lance": "lance",
	"NPC_009_Battle_Girl": "ace_trainer_female", "NPC_026_Lass": "lass", "NPC_015_Camper": "camper",
	"npc_youngster": "youngster", "NPC_023_Youngster": "youngster",
	"npc_lass": "lass", "NPC_025_Lass": "lass",
	"npc_bug_catcher": "bug_catcher", "npc_camper": "camper", "npc_hiker": "hiker",
	"npc_super_nerd": "super_nerd", "npc_scientist": "scientist_trainer",
	"npc_channeler": "channeler", "npc_rocket_m": "team_rocket_grunt_male",
	"npc_rocket_f": "team_rocket_grunt_female",
	"npc_swimmer_m": "swimmer_male", "npc_swimmer_m_land": "swimmer_male",
	"npc_swimmer_f": "swimmer_female",
	"npc_black_belt": "black_belt", "npc_black_belt_alt": "black_belt",
	"npc_gentleman": "gentleman", "NPC_036_Gentleman": "gentleman",
	"NPC_037_Gentleman": "gentleman", "NPC_033_Sailor": "sailor",
	"npc_cooltrainer_m": "ace_trainer_male", "npc_cooltrainer_f": "ace_trainer_female",
	"NPC_016_Picnicker": "picnicker", "NPC_017_Roughneck": "roughneck",
	"NPC_044_Beauty": "beauty", "NPC_068_Fisherman": "fisherman",
	"NPC_084_Poke_Maniac": "poke_maniac", "NPC_085_Burglar": "burglar",
	"NPC_089": "bird_keeper", "npc_rocker": "rocker",
}


static func for_trainer(definition: Dictionary, sheet: String) -> String:
	var cls := String(definition.get("class", ""))
	# The Vermilion encounter uses the alternate playable trainer. Keep
	# this separate from the user's named rival on Route 22 and the Anne.
	if cls == "rival" and sheet in ["trainer","trainer_green"]:
		return "lets_go_red" if sheet=="trainer" else "lets_go_green"
	if cls == "team_rocket":
		# The Proton sheet also serves a named boss encounter.
		return for_sheet(sheet)
	if cls == "swimmer":
		return "lets_go_swimmer_female" if sheet == "npc_swimmer_f" else "lets_go_swimmer_male"
	if cls == "cooltrainer":
		return "lets_go_ace_trainer_female" if sheet.ends_with("_f") or sheet.ends_with("_F") else "lets_go_ace_trainer_male"
	if cls == "youngster":
		return "lets_go_youngster"
	return "lets_go_" + String(MODELS[cls]) if MODELS.has(cls) else ""


static func for_sheet(sheet: String) -> String:
	if sheet.ends_with("_Ace_Trainer_M") or sheet == "npc_cooltrainer_m":
		return "lets_go_ace_trainer_male"
	if sheet.ends_with("_Ace_Trainer_F") or sheet == "npc_cooltrainer_f":
		return "lets_go_ace_trainer_female"
	if SHEETS.has(sheet):
		return "lets_go_" + String(SHEETS[sheet])
	# New upstream NPC sheets reuse AIPRO's established character silhouettes.
	var roles := {"Nurse": "field_nurse", "Scientist": "field_aide", "Worker": "field_worker",
		"Police": "field_guard", "Guard": "field_guard", "Old_Man": "field_elder",
		"Gentleman": "field_elder", "Youngster": "field_kid", "Girl": "field_resident",
		"Lass": "field_resident", "Swimmer_M": "field_swimmer_m", "Swimmer_F": "field_swimmer_f"}
	for role in roles:
		if sheet.contains(role):
			return roles[role]
	return ""
