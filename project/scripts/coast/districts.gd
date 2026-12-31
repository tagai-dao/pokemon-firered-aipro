extends RefCounted
## Map ids are shared across the streaming, camera, architecture and planting passes.
const EAST := ["cerulean_city","vermilion_city","lavender_town","celadon_city","saffron_city","fuchsia_city","cinnabar_island"]
const TOWNS := ["pallet_town","viridian_city","pewter_city"] + EAST
const GREEN := ["pallet_town","route_1","viridian_city","route_2","pewter_city","route_22","viridian_forest",
	"cerulean_city","vermilion_city","lavender_town","fuchsia_city","celadon_city","safari_zone"]
# The same shoulder camera follows transitions on both sides of a gate.
# Interiors, battles and locked cinematics keep their own camera rules.
const CROSSINGS := ["pallet_woods","indigo_plateau","route_3","route_4","route_5","route_6",
	"route_7","route_8","route_9","route_10","route_11","route_12","route_13","route_14",
	"route_15","route_16","route_17","route_18","route_19","route_20","route_21",
	"route_23","route_24","route_25"]
const GUARDED := CROSSINGS + ["safari_zone","viridian_forest","route_2","route_22"]
const CAMERA := GREEN + ["windward_cape","saffron_city","cinnabar_island"] + CROSSINGS

## The same unit names are used in the plaques and the residents' dialogue.
const UNITS := ["", "皮卡之家","玫瑰公寓","丁香之家","常春藤公寓","橡树公馆","像素公寓",
	"树果公寓","雪松公寓","阳光公寓","翡翠之家","珍珠公寓","旋律公寓","蜂蜜之家",
	"琥珀之家","糖果公寓","兰花公寓","橄榄之家","枫树公寓"]
const GATES := {
	"sf_north_gate":["金 黄 北 门","NORTH GATE","jade"], "sf_south_gate":["金 黄 南 门","SOUTH GATE","red"],
	"sf_west_gate":["金 黄 西 门","WEST GATE","indigo"], "sf_east_gate":["金 黄 东 门","EAST GATE","jade"],
	"fc_safari_gate":["原 野 区","SAFARI ZONE","jade"]
}
const BLOCKS := {"block_cafe":"row_rose", "block_corner":"row_court","block_flowers":"row_jade",
	"block_bakery":"row_wheat","block_wide_pair":"row_twin"}

const LOTS := {
	"gym":"arena", "pokecenter":"clinic", "bike_shop":"apricot", "lab":"observatory",
	"fan_club":"guildhall","battle_tower":"crane", "safari_office":"academy",
	"department_store":"emporium", "game_corner":"apricot","prize":"guildhall",
	"restaurant":"loggia","hotel":"loggia","trainers_tower":"crane","rocket_block":"emporium",
	"pokemon_tower":"pagoda","memorial_house":"guildhall","copycat":"loggia","dojo":"arena",
	"house_b":"guildhall","silph":"crane","mr_psychic":"guildhall"
}
const TITLES := {
	"gym":["道 馆","GYM","indigo"], "pokecenter":["精 灵 中 心","CARE CENTRE","red"],
	"bike_shop":["自 行 车 行","BICYCLES","indigo"], "pokemart":["友 好 商 店","MART","indigo"],
	"fan_club":["同 好 会","FAN CLUB","plum"], "battle_tower":["对 战 塔","BATTLE TOWER","indigo"],
	"safari_office":["原 野 事 务 所","SAFARI OFFICE","jade"], "department_store":["玉 虹 百 货","CELADON DEPT.","jade"],
	"game_corner":["游 戏 厅","ARCADE","red"], "prize":["兑 奖 处","PRIZES","plum"],
	"restaurant":["食 堂","DINER","red"], "hotel":["旅 店","HOTEL","jade"],
	"trainers_tower":["训 练 家 会 馆","TRAINER CLUB","jade"], "rocket_block":["公 寓","APARTMENTS","plum"],
	"pokemon_tower":["宝 可 梦 塔","TOWER","plum"], "memorial_house":["志 愿 者 之 家","VOLUNTEERS","plum"],
	"dojo":["格 斗 道 场","FIGHTING DOJO","red"], "silph":["西 尔 佛 公 司","SILPH CO.","indigo"]
}
const REGION := {
	"pewter_city":["深 灰","indigo", Color(.84,.97,1.126)],
	"cerulean_city":["华 蓝","indigo", Color(.74,1.06,1.38)],
	"vermilion_city":["枯 叶","red", Color(1.31,1.02,.78)],
	"fuchsia_city":["浅 红","plum", Color(1.24,.80,1.07)],
	"celadon_city":["玉 虹","jade", Color(.78,1.22,.87)],
	"lavender_town":["紫 苑","plum", Color(1.18,.93,1.31)],
	"saffron_city":["金 黄","jade", Color(1.21,1.06,.82)],
	"cinnabar_island":["红 莲","red", Color(1.30,.83,.70)]
}

const Wayside:=preload("res://scripts/coast/wayside.gd")


static func facades(town: String, spec: Dictionary) -> String:
	if town in GUARDED:
		return Wayside.model(spec)
	if town=="pewter_city" and spec.has("door"):
		return {"house_1":"guildhall","house_2":"loggia","house_3_large":"song"}.get(String(spec.model).get_file(),"")
	if not town in EAST or not spec.has("door"):
		return ""
	var source := String(spec.model).get_file()
	if GATES.has(spec.id):return "watchgate"
	if town=="celadon_city" and BLOCKS.has(source):
		if spec.id in ["shop_8_books","shop_12_music","house"]: return "row_book"
		return BLOCKS[source]
	if source=="pokemart":
		return "teahouse" if float(spec.get("door_dx",0.))<-.72 else "apricot"
	if source.begins_with("house_1"):
		return "guildhall"
	if source.begins_with("house_2"):
		return "loggia"
	if source.begins_with("house_3"):
		return "song"
	if spec.id=="mansion":
		return "emporium"
	return LOTS.get(source,"")

static func available(town: String, spec: Dictionary) -> bool:
	var choice:=facades(town,spec)
	return not choice.is_empty() and ResourceLoader.exists("res://assets/coast/"+choice+".glb") and FileAccess.file_exists("res://assets/coast/"+choice+".json")
