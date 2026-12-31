extends RefCounted
## Only the preview book calls these stops. The story atlas uses its own
## visited flags, travel guards and destinations.
const PIN_DATA:=preload("res://scripts/coast/atlas_points.gd").PINS
const SEA:=["rt_19","rt_20","rt_21","seafoam_islands"]
# Map ID, label, chapter, tip, native spawn, camera yaw, pitch, facing.
const LIST:=[
	["rt_21","21 号水道","风过椰林","沿着海灯往南，穿过双排礁石","r21_isle",179.0,-4.0,0],
	["rt_20","20 号水道","落日航标","跟着夕阳的倒影，去看海上石窟","r20_roger",-80.0,-6.0,2],
	["seafoam_islands","双子岛","石窟下的灯","沿沙滩绕过石灯，走近洞口","r20_entrance",73.0,-6.0,1],
	["rt_19","19 号水道","浅滩出海","朝海面前进，靠岸后按 W 下骑","r19_start",168.0,-5.0,0],
	["sea_cottage","海角小屋","风铃天台","沿着蓝檐小屋走到河边","r25_cottage",-18.0,-13.0,3],
	["rt_25","25 号道路","海角旌旗","沿着蓝旗穿过林间小道","r25_rest",-74.0,-5.0,2],
	["rt_24","24 号道路","金珠桥","走到桥心，回望对岸的石山","r24_south",-66.0,-4.0,2],
	["rock_tunnel","岩山隧道","石崖入口","灯下拍张照，再从岩壁下穿行","r10_plaza",-12.0,-6.0,3],
	["rt_10","10 号道路","河湾电厂","沿水岸逛一逛发电站","r10_power_plant",14.0,-8.0,3],
	["rt_9","9 号道路","岩野踏青","绕过碎石，去草地上和伙伴玩","r9_meadow",77.0,-4.0,1],
	["rt_4","4 号道路","石坡营地","穿过石坡，去草地看远山","r4_camp",-82.0,-7.0,2],
	["mt_moon","月见山","西麓洞门","顺着山路，走到石拱门下","r4_east",-8.0,-6.0,3],
	["rt_3","3 号道路","山路岔口","找一段石径，拍下山间的路灯","r3_fork",76.0,-4.0,1],
	["rt_2","2 号道路","林前花圃","从小花园出发，沿林缘前行","r2_square",174.0,-5.0,0],
	["viridian_forest","常青森林","林中光斑","慢慢转身，看树影落在伙伴身上","vf_mid",76.0,-6.0,1],
	["rt_22","22 号道路","湖畔漫步","沿着林荫路，绕到湖边合影","r22_lake",-73.0,-5.0,2],
	["rt_23","23 号道路","北岸暮色","在石岸边，等倒影染红河面","r23_river_north",78.0,-4.0,1],
	["victory_road","冠军之路","白石山门","沿长路走向石门，仰看崖顶树影","r23_vr_mouth",-9.0,-7.0,3],
	["indigo_plateau","石英高原","高台市集","从牌坊前出发，逛逛高原小铺","ip_arch",177.0,-5.0,0],
	["rt_5","5 号道路","路边人家","走到屋檐下，试试木门","r5_daycare",-18.0,-10.0,3],
	["rt_6","6 号道路","池边暮色","沿小径看水面上的光带","r6_pond",-73.0,-6.0,2],
	["rt_7","7 号道路","石隙花田","从白石旁的小路望向草丛","r7_grass",176.0,-5.0,0],
	["rt_8","8 号道路","丘陵林道","在树下停一停，招呼同行伙伴","r8_mid",-71.0,-5.0,2],
	["rt_11","11 号道路","港外驿道","沿着石墙，去看驿站的木门","r11_gate",-22.0,-6.5,3],
	["rt_12","12 号道路","灯下渔栈","沿着栈道，去湖心看看灯影","r12_deck",82.0,-5.0,1],
	["rt_13","13 号道路","临水木道","顺着栏边的路灯往前走","r13_plank",74.0,-5.0,1],
	["rt_14","14 号道路","金色草海","在长草里找一处落日机位","r14_bend",-72.0,-5.0,2],
	["rt_15","15 号道路","层岩晚照","绕过山脚，看落日把石头染红","r15_terrace",89.0,-6.0,1],
	["safari_zone","原野区","林间小筑","先逛休息屋，再去林边看花草","sz_rest_center_door",-14.0,-11.0,3],
	["rt_16","16 号道路","西门石径","沿石径，去城外散散步","r16_east",-79.0,-5.0,2],
	["rt_17","17 号道路","海风长堤","沿长堤向前，看看两边的水面","r17_causeway",3.0,-5.0,3],
	["rt_18","18 号道路","水岸坡道","沿河岸小路，看看远处的山","r18_road",-73.0,-5.0,2],
]

static func coordinates()->Array:
	var out:=[]
	for row in LIST:out.append(PIN_DATA[row[0]])
	return out

## A projected point may be reached on foot, by water or already mounted.
## Choose the prompt from the active travel mode, even on a water route.
static func ride_hint(mode:int,short_form:=false)->String:
	var button:=Controls.key_label(&"ride")
	var photo:="LS" if Controls.is_pad() else "P"
	if mode==1:
		if button.is_empty():return "快龙 · 请在空旷的陆地降落"
		if short_form:return "快龙 · 飞到陆地按 %s 降落"%button
		return "起飞后，按 %s 留影。飞到陆地按 %s 降落。"%[photo,button]
	if mode==2:
		if button.is_empty():return "风速狗 · 沿小路探索"
		if short_form:return "风速狗 · 按 %s 下骑"%button
		return "骑着风速狗探索。按 %s 留影，按 %s 下骑。"%[photo,button]
	return ""


static func map_tip(i:int,mode:int)->String:
	if mode:return ride_hint(mode,true)
	var hint:=String(LIST[i][3])
	if LIST[i][0]=="rt_19":
		var button:=Controls.key_label(&"ride")
		return "乘龙 · 靠近后按 %s 骑乘"%button if not button.is_empty() else "和乘龙从沙滩出发"
	return hint


static func passage(i:int)->Array:
	var entry:Array=LIST[i]
	var hint:=String(entry[3])+"。"
	if entry[0] in SEA:
		hint="乘龙同行  ·  靠近按 W 骑乘，近岸再按 W 下骑。"
		if entry[0]=="rt_19":hint="骑乘龙从沙滩出发。面向海前行，靠岸按 W 下骑。"
		if entry[0]=="seafoam_islands":hint="走近洞口看山灯，也可靠近乘龙按 W 出海。"
		var button:=Controls.key_label(&"ride")
		hint=hint.replace(" W "," "+button+" ") if not button.is_empty() else "和乘龙从海滩出发，临近海岸可以下骑。"
	return [entry[0],entry[1],entry[2],hint,entry[4],Vector3.INF,entry[5],entry[6],entry[7]]
