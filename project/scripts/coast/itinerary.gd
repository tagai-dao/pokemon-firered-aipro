extends RefCounted
## Start with the zone's native streaming marker and then move to the view.
## Distances are in metres, yaw/pitch in degrees. Only used by local previews.
const STOPS := [
	["home","真新镇","温室与木屋","沿小路看看两层木屋，再去玻璃穹顶的研究所。","start",Vector3(-.82,.02,5.35),0.,0.,3],
	["cape","听澜岬","风里的三枚印","按 ↑ 穿过月洞门，沿山脊跑。靠近印台按 S。","start",Vector3(14.17,.036,-2.),-90.,0.,2],
	["juice","听澜岬","山海果汁铺","靠近果汁车按 S。选口味，踩准三次节拍。","cape_gate",Vector3(114.18,1.491,-1.214),-62.,-3.,2],
	["race","海上赛道","潮汐接力","陆地、海面和天空。穿环蓄力，带着伙伴冲线。","start",Vector3(-.82,.02,5.35),0.,0.,3],
	["trail","一号道路","林间散步","沿林道往北走，按 Z 和跟随的伙伴打招呼。","r1_south",Vector3.INF,0.,0.,3],
	["garden","常青市","市集与花圃","逛一逛摊位，看看果篮和食材，再去北面的学校。","vc_center",Vector3(10.25,.04,-133.2),0.,-4.,3],
	["museum","深灰市","石阶与展馆","走到博物馆的门廊下，看看木梁和高窗。","pw_south",Vector3(-15.28,1.075,-440.26),17.,-13.,3],
	["cycle","华蓝市","蓝檐车行","车行就在前面。沿街往东走能找到友好商店。","ce_center",Vector3(455.52,.08,-418.29),3.,-5.,3],
	["port","枯叶市","定潮楼","沿栈道直走，到塔前按 S 引航。夜里灯光最美。","vm_north",Vector3(458.5,.06,-67.3),180.,-20.,0],
	["lotus","紫苑镇","塔下听风","抬头看层叠的飞檐。按 P 可以调整合影构图。","lv_north",Vector3(751.9,.08,-257.83),33.,-22.,3],
	["arcade","玉虹市","百货大街","按 X 选一家店。进门后在左侧展台按 S，转动模型，寻找红印。","cc_east",Vector3(290.,.2,-278.25),0.,-12.,3],
	["lane","金黄市","沿街的灯火","看看橱窗里的货物。靠近店门按 S 读卡片。","sf_plaza",Vector3(490.81,.185,-280.96),-33.,-7.,3],
	["safari","浅红市","林荫园路","沿白石栏走到原野区办事处，远处是林带。","fc_west",Vector3(363.8,.058,95.9),-10.,-9.,3],
	["island","红莲岛","岛上研究所","穿过木柱廊走进研究所，顺着小路探索岛屿。","cn_center",Vector3(59.51,.09,238.51),0.,-6.,3],
]
const Trails:=preload("res://scripts/coast/excursions.gd")
const ARCADE := 10
const FIELD_START:=14

static func stop_at(index:int)->Array:
	if index>=FIELD_START:return Trails.passage(index-FIELD_START)
	return STOPS[index]

static func card_path(index:int)->String:
	var id:=String(stop_at(index)[0])
	return "res://assets/coast/postcards/"+("atlas/" if index>=FIELD_START else "")+id+".webp"

const STORES := ["","toys","café","flowers","boutique","coffee","games","bakery","books","sports",
	"teas","photo","music","sweets","gifts","candy","crafts","pizza","linen"]
const AVATARS := ["red","green","chase","elaine"]
const NAMES := ["赤红","小绿","小驱","小步"]
const PERIODS := [["正午",12,0,"midday"],["日落",18,16,"sunset"],["夜晚",20,27,"night"]]
const WORLD := "res://scenes/world/overworld.tscn"

static func prepare_party() -> void:
	Game.flags["has_pokedex"] = true
	Game.state.add_item("town_map", 1)
	Game.state.add_item("poke_ball", 5)
	for species in ["Charmander", "Bulbasaur", "Pikachu", "Eevee", "Dragonite"]:
		if Game.party.size() >= 6:
			break
		var mon = preload("res://scripts/stats/mon.gd").create(species, 55 if species == "Dragonite" else 9)
		mon.owner = "player"
		Game.party.append(mon)
	Game.party_changed.emit()

static func selected_avatar() -> int:
	var ident := String(Game.flags.get("aipro_preview_trainer","red"))
	return maxi(0,AVATARS.find("green" if ident=="lets_go_green" else ident))

static func select_avatar(i: int) -> void:
	var avatar: String = AVATARS[i]
	Game.state.player_gender = "green" if avatar in ["elaine","green"] else "red"
	Game.flags["aipro_preview_trainer"] = "lets_go_green" if avatar == "green" else avatar

static func set_hour(index: int) -> void:
	var phase: Array = PERIODS[index]
	var tree := Engine.get_main_loop() as SceneTree
	Clock.set_time(0,phase[1],phase[2])
	var sundial := tree.current_scene.get_node_or_null("TimeOfDay")
	if sundial:
		sundial.apply_period(phase[3],0.)

static func shop_marker(unit:int)->String:
	return "cb_shop_%d_%s_door"%[unit,STORES[unit]]

static func stage(index: int, hour: int, workshop:=0) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var stop: Array = stop_at(index)
	var player := Game.get_player()
	if not is_instance_valid(player):
		return
	var at: Vector3 = stop[5]
	if index==ARCADE and workshop>0 and workshop<STORES.size():
		var node:=tree.get_first_node_in_group("zone_streamer")
		var city:Node3D=node.loaded.get("celadon_city") if node else null
		if city:
			var marker:=city.get_node_or_null("Doors/"+shop_marker(workshop)) as Marker3D
			if marker:
				at=marker.global_position+Vector3(0.,.2,1.882)
	if at.is_finite():
		player.global_position = at
	player.velocity = Vector3.ZERO
	player.row = stop[8]
	Transitions.reset_interp(player)
	var rig := Game.get_camera_rig()
	rig._user_zoom = .74 if index>=FIELD_START else 0.
	rig._user_yaw = float(stop[6])
	rig._user_pitch = float(stop[7])
	rig.snap()
	set_hour(hour)
	await tree.physics_frame
	if not Game.party.is_empty() and not Game.is_out(0) and Game.companions.is_empty():
		await Game.send_out(0,player.global_position + Vector3.LEFT*1.1)
	var j := 0
	for slot in Game.companions:
		if not Game.is_out(slot): continue
		var follower: Node3D = Game.companions[slot]
		var side := Vector3(-1.04,.04,.4+.39*j).rotated(Vector3.UP,deg_to_rad(float(stop[6])))
		if stop[0] == "cape":
			side = Vector3(-1.04,.055,-.846-.54*j)
		elif stop[0] == "juice":
			side = Vector3(.122,.055,1.117+.61*j)
		follower.global_position = player.global_position + side
		Transitions.reset_interp(follower)
		j+=1
	rig.snap()
	await tree.process_frame
	set_hour(hour)
