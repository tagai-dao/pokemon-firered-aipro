extends RefCounted
## Shared captions for the two views of the same place IDs.
const TOWNS:={
	"pallet_town":"真新镇","viridian_city":"常青市","pewter_city":"深灰市",
	"cerulean_city":"华蓝市","lavender_town":"紫苑镇","vermilion_city":"枯叶市",
	"celadon_city":"玉虹市","saffron_city":"金黄市","fuchsia_city":"浅红市","cinnabar_island":"红莲岛",
	"indigo_plateau":"石英高原","victory_road":"冠军之路","viridian_forest":"常青森林",
	"mt_moon":"月见山","sea_cottage":"海角小屋","rock_tunnel":"岩山隧道",
	"safari_zone":"原野区","seafoam_islands":"双子岛"}
const ROUTE_NOTES:=["","真新镇  ·  常青市","常青市  ·  深灰市","深灰市  ·  月见山","月见山  ·  华蓝市",
	"华蓝市  ·  金黄市","金黄市  ·  枯叶市","金黄市  ·  玉虹市","金黄市  ·  紫苑镇","华蓝市  ·  岩山隧道",
	"岩山隧道  ·  紫苑镇","枯叶市以东","紫苑镇以南","浅红市以东","浅红市以东","浅红市以东","玉虹市以西",
	"自行车道","自行车道  ·  浅红市","浅红市  ·  海域","海域  ·  双子岛","真新镇  ·  红莲岛",
	"常青市  ·  联盟入口","冠军之路入口","金珠桥","华蓝海角  ·  海角小屋"]
const PLACES:={"pallet_town":"木屋与玻璃研究所","viridian_city":"长青的花圃与市集","pewter_city":"石阶上的博物馆",
	"cerulean_city":"蓝檐车行和北边的桥","lavender_town":"层层飞檐下的钟声","vermilion_city":"定潮楼与远航的船",
	"celadon_city":"百货大街的十八间小店","saffron_city":"穿过灯火闪亮的商街","fuchsia_city":"林荫路通向原野区",
	"cinnabar_island":"海岛上的研究楼","indigo_plateau":"训练师的联盟会场","victory_road":"23 号道路以北",
	"viridian_forest":"2 号道路旁的林地","mt_moon":"3 号道路与 4 号道路之间","sea_cottage":"25 号道路尽头",
	"rock_tunnel":"10 号道路两端之间","safari_zone":"浅红市以北","seafoam_islands":"20 号道路海域"}


static func name_of(row:Dictionary)->String:
	if String(row.id).begins_with("rt_"):return String(row.id).trim_prefix("rt_")+" 号道路"
	return TOWNS.get(row.id,row.name)


static func note_of(code:String)->String:
	if code.begins_with("rt_"):
		var number:=int(code.trim_prefix("rt_"))
		if number>0 and number<ROUTE_NOTES.size():return ROUTE_NOTES[number]
	return PLACES.get(code,"沿途风景")
