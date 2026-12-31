extends "res://scripts/coast/study.gd"
## The spatial triggers remain children of the original room. Only the holding
## room can claim the camera. The next floor streams into the same SceneTree.
const NAMES := [
	["原野接待处","Safari reception"], ["风帆玩具屋","Model boats"], ["玫瑰咖啡","Rose café"],
	["丁香花房","Lilacs"], ["常春藤裁缝铺","Ivy tailor"], ["橡树焙房","Oak coffee"],
	["霓虹游戏厅","Pixel arcade"], ["树果面包房","Berry bakery"], ["雪松书屋","Cedar books"],
	["晴日球社","Sun court"], ["翡翠茶寮","Jade tea room"], ["珍珠照相馆","Pearl studio"],
	["弦月乐器行","Crescent music"], ["花蜜点心铺","Honey pastry"], ["琥珀礼舍","Amber gifts"],
	["糖果工坊","Candy makers"], ["兰花手作","Orchid crafts"], ["橄榄披萨","Olive pizza"],
	["枫染织坊","Maple linen"]]
const CLOTH := ["216258","b44830","a04254","764d83","39586a","566735","345d85",
	"9b4428","384e6b","287475","1a6051","40536f","8f3842","a05b22","855133",
	"b23947","765289","a84835","3c6479"]
var unit := 0
var wheel: Node3D
var _accent: Color
var _inside := false
var inspecting := false
var _spin := .0
var _demo: Node3D

static func install(live:Node3D, path:String) -> void:
	if live.get_script() != null or not live.has_node("Room") or not live.has_node("Props"):
		return
	var id := -1
	if path == "res://scenes/interiors/fuchsia/FuchsiaSafariEntrance.tscn":
		id = 0
	elif path.begins_with("res://scenes/interiors/celadon_blocks/Block_b") and path.ends_with("_1F.tscn"):
		id = int(path.get_file().substr(7,2))
		if id < 1 or id > 18:
			return
	if id < 0 or not ResourceLoader.exists(ASSETS+("park_hall" if id==0 else "shop_hall")+".glb"):
		return
	live.set_script(load("res://scripts/coast/salon.gd"))
	live.set("unit", id)
	if id>0:
		live.set_meta("music","music/workshop_ledger")

func _kit() -> String:
	return "shop_hall" if unit>0 else "park_hall"

func _fitout(_key:String, fit:Node3D) -> void:
	_accent=Color(CLOTH[unit])
	for part:MeshInstance3D in Props.meshes(fit):
		if String(part.name).begins_with("Brocade"):
			part.material_override.set_shader_parameter("fabric",_accent)
	var sign_text:=_word(NAMES[unit])
	if unit==0:
		_letter(sign_text,Vector3(0.,2.927,-3.055),.284)
		return
	_letter(sign_text,Vector3(-3.649,2.989,-3.622),.292)
	_letter(_word(["住 户\n二 层 ↗","Flats\n2F ↗"]),Vector3(4.78,1.842,-4.145),.215)
	var model:="exhibit_%02d"%unit
	_item(model,Vector3(1.731,.914,-3.966),1.74)
	# Re-use a shelf of cloth or gift boxes only if it suits this street.
	var stock:=[0,18,13,18,18,13,8,13,18,18,13,8,8,7,18,13,18,7,4]
	_item("exhibit_%02d"%stock[unit],Vector3(-5.118,1.517,-4.108),.913)
	_item("exhibit_08",Vector3(-2.187,1.517,-4.108),1.053)
	_item("curio_%02d"%([3,10,16,15][unit%4]),Vector3(-1.935,.894,-1.891),.486)
	wheel=_item("shop_dais",Vector3(-3.125,.842,1.875))
	_demo=_item("curio_%02d"%unit,Vector3(0,.075,0),.949,wheel)
	var stand:=preload("res://scripts/coast/curio_station.gd").new()
	stand.setup(self,unit,sign_text)
	add_child(stand)
	_demo.set_meta("catalogue",unit)
	var down:=OmniLight3D.new()
	down.position=Vector3(-3.02,2.482,2.165)
	down.omni_range=2.786
	down.light_color=Color("ffebc2")
	down.light_energy=.76
	down.light_size=.33
	down.shadow_enabled=false
	add_child(down)

func _process(delta:float) -> void:
	if not is_instance_valid(_player):
		_player=get_tree().get_first_node_in_group("player") as Node3D
		if not _player:
			return
	var pt:=to_local(_player.global_position)
	var near:=absf(pt.x)<13. and absf(pt.z)<11.
	_sync_camera(near)
	if not near:
		_inside=false
		return
	if not _inside:
		_hour=-1
		_inside=true
	super(delta)
	if inspecting:
		for paint in _materials:
			paint.set_shader_parameter("guide",_player.global_position+Vector3.DOWN*30.)
	if wheel and not inspecting:
		wheel.rotation.y+=delta*(.225+_spin)
		_spin=move_toward(_spin,0.,delta*1.43)
