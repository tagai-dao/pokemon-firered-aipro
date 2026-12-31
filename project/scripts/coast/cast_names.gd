extends RefCounted
## Roles on a battle card have their own vocabulary. A move and a trainer
## can both be called "Psychic". User-provided names stay literal.
static var _roles:Dictionary={}
static var _names:Dictionary={}
const TITLES := {
	"trainer":"训练家", "rival":"劲敌", "gym_leader":"道馆馆主", "elite_four":"四天王",
	"champion":"冠军", "rocket_executive":"火箭队干部", "rocket_boss":"火箭队首领",
	"team_rocket":"火箭队", "grunt":"队员", "swimmer":"游泳者", "biker":"暴走族",
	"cue_ball":"光头男", "cooltrainer":"精英训练家", "twins":"双胞胎", "pokemaniac":"怪兽迷",
	"young_couple":"年轻情侣", "crush_girl":"格斗少女", "challenger":"挑战者",
	"ariana":"雅典娜", "proton":"兰斯", "lt_surge":"马志士"
}

static func _key(label:String)->String:
	return label.strip_edges().to_lower().replace(".","").replace(" ","_").replace("é","e")

static func local(label:String)->String:
	if label.is_empty() or TranslationServer.get_locale()!="zh_CN":return label
	var key:=_key(label)
	if TITLES.has(key):return TITLES[key]
	if _roles.is_empty():
		_roles=JSON.parse_string(FileAccess.get_file_as_string("res://data/trainer_roles_zh.json"))
	if _roles.has(key):return _roles[key]
	return LocalLanguage.text(label)

static func rival(card:Dictionary,foe:String)->bool:
	return card.get("foe_model","") in ["field_blue","lets_go_blue"] and foe.to_upper()==String(Game.state.rival_name).to_upper()

static func _trainer_name(foe:String)->String:
	if _names.is_empty():
		_names=JSON.parse_string(FileAccess.get_file_as_string("res://data/trainer_names_zh.json"))
	return _names.get(foe.to_upper(),"")

static func opponent(card:Dictionary,foe:String)->String:
	if rival(card,foe):return String(Game.state.rival_name)
	if TranslationServer.get_locale()=="zh_CN" and card.has("trainer_id"):
		var trainer:=_trainer_name(foe)
		if not trainer.is_empty():return trainer
	return local(foe)

# Decode Trainers.display_name only at the UI boundary. Leave the canonical
# English labels available to the story, including its exact-string checks.
static func speaker(label:String)->String:
	if TranslationServer.get_locale()!="zh_CN":return label
	if label.contains(" ") and label==label.to_upper():
		for i in range(1,mini(4,label.get_slice_count(" "))):
			var cut:=label.find(" ")
			for j in range(1,i):cut=label.find(" ",cut+1)
			var role:=label.left(cut)
			var person:=label.substr(cut+1)
			var nm:=_trainer_name(person)
			if nm.is_empty():continue
			var caption:=local(role)
			if not TITLES.has(_key(role)) and not _roles.has(_key(role)):continue
			if role=="RIVAL" and person=="BLUE":nm=String(Game.state.rival_name)
			return nm if caption==nm else caption+" "+nm
	return LocalLanguage.text(label)
