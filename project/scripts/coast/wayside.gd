extends RefCounted
## The key is the existing plot ID. The original door remains authoritative.
const STATIONS:={
	"battle_gear":["dawnmarket","对战装备","BATTLE GEAR","red"],
	"tm_house":["twilightmarket","招式学习器","TM HOUSE","indigo"],
	"balls":["dawnmarket","精灵球铺","CAPSULES","red"],
	"berries":["herbmarket","树果小铺","BERRIES","jade"],
	"stones":["twilightmarket","奇石屋","STONES","plum"],
	"ingredients":["herbmarket","食材铺","PANTRY","jade"],
	"sz_rest_center":["ranger","林间驿站","REST HOUSE","jade"],
	"sz_rest_north":["ranger","北林驿站","NORTH LODGE","indigo"],
	"sz_rest_east":["ranger","东林驿站","EAST LODGE","plum"],
	"sz_rest_west":["ranger","西林驿站","WEST LODGE","red"],
	"sz_secret":["guildhall","隐庐","RETREAT","jade"],
	"route2_house":["posthouse","山居","LODGE","jade"],
	"day_care":["guildhall","培育屋","DAY CARE","plum"],
	"r12_fishing_house":["posthouse","垂钓小屋","ANGLERS","indigo"],
	"r16_fly_house":["posthouse","风之屋","SKY HOUSE","plum"],
	"sea_cottage":["skywatch","海角小屋","SEA COTTAGE","indigo"]
}
const GATES:={
	"forest_gate":["森林南门","FOREST GATE","jade"],
	"r2n_gate":["森林北门","FOREST GATE","jade"],
	"east_gate":["东关","EAST GATE","indigo"],
	"league_gate":["联盟关","LEAGUE GATE","indigo"],
	"r23_league_gate":["联盟关","LEAGUE GATE","indigo"],
	"saffron_gate":["金黄北门","NORTH GATE","jade"],
	"r6_saffron_gate":["金黄南门","SOUTH GATE","red"],
	"r7_saffron_gate":["金黄西门","WEST GATE","indigo"],
	"r8_saffron_gate":["金黄东门","EAST GATE","jade"],
	"r11_gate":["东海关","EAST PASS","jade"],
	"r12_north_gate":["海堤关","SEAWALL","indigo"],
	"r15_west_gate":["浅红东门","EAST GATE","plum"],
	"r16_gate_north":["北驿关","NORTH PASS","indigo"],
	"r16_gate_south":["单车北门","CYCLE GATE","red"],
	"r18_cycling_gate":["单车南门","CYCLE GATE","jade"]
}


static func model(spec:Dictionary)->String:
	var address:=String(spec.id)
	if STATIONS.has(address):return STATIONS[address][0]
	if GATES.has(address):return "watchgate"
	if not spec.has("door"):return ""
	match String(spec.model).get_file():
		"underground_house":return "underpass"
		"pokemart":return "apricot"
		"pokecenter":return "clinic"
	return ""


static func sign_for(address:String,kind:String)->Array:
	if GATES.has(address):return GATES[address]
	if STATIONS.has(address):return STATIONS[address].slice(1)
	if kind=="underground_house":return ["地下通道","UNDERPASS","indigo"]
	return []


static func glaze(address:String)->Color:
	var record:=sign_for(address,"")
	if record.is_empty():return Color.WHITE
	return {"jade":Color(.82,1.203,.978),"red":Color(1.3,.946,.741),"plum":Color(1.236,.842,1.037),
		"indigo":Color(.828,.97,1.362)}.get(record[2],Color.WHITE)
