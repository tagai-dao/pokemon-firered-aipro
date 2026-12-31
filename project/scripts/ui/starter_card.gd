extends "res://scripts/coast/glass_canvas.gd"
## Keep the model in the room visible during the professor's choice prompt.
const Dex := preload("res://scripts/dex.gd")
const Preview := preload("res://scripts/coast/projection.gd")
const NOTES := {
	"Bulbasaur": ["背上的种子从出生起就陪着它。\n一起沐浴阳光，嫩芽会慢慢长大。","The seed on its back grows with it.\nLook for new leaves in the sun."],
	"Charmander": ["小火龙喜欢暖洋洋的地方。\n下雨时，尾尖会冒出一缕白烟。","A friend for warm days. Rain raises\na curl of steam from its tail."],
	"Squirtle": ["杰尼龟的背甲会一天天变硬。\n它能从嘴里喷出强劲的泡沫。","Its shell hardens as it grows. It can\nsend out a powerful jet of bubbles."]
}
const TYPE_ZH := {"fire":"火","water":"水","grass":"草","poison":"毒"}
const TYPE_INK := {"fire":"bb4a29","water":"2272a3","grass":"237350","poison":"824287"}
var _portrait: Control
var _species := ""
var _closing := false
var _show := .0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	fit()
	get_viewport().size_changed.connect(fit)
	visible = false
	_portrait = Preview.new()
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait.size = Vector2(116.,116.)
	_portrait.position = Vector2(903.,37.)
	add_child(_portrait)

func show_species(species: String) -> void:
	_species = species
	_portrait.show_model(species)
	visible = true
	modulate.a = 0.
	_portrait.modulate.a = 0.
	create_tween().tween_property(self,"modulate:a",1.,.17)
	create_tween().tween_property(_portrait,"modulate:a",1.,.24)
	queue_redraw()

func close() -> void:
	if _closing:
		return
	_closing = true
	var tw := create_tween()
	tw.tween_property(self,"modulate:a",0.,.134)
	tw.tween_callback(queue_free)

func _draw() -> void:
	if _species=="":
		return
	var datum: Dictionary = Dex.species(_species)
	var kind: Array = datum.get("types",["normal"])
	var accent := Color(TYPE_INK.get(kind[0],"465f45"))
	pill(Vector2(1072,127),Vector2(366,211),Color("fff9eafa"),Color("205260"),25,true,3)
	pill(Vector2(1072,193),Vector2(346,60),Color("e7ecdf"),Color.TRANSPARENT,17)
	var at := Vector2(960,94)
	draw_circle(at,53.,accent.lightened(.7),true,-1.,true)
	orbit(at,55.,55.,accent,2.,0.,TAU)
	orbit(at,59.,59.,Color("cca05d"),2.,-.95,PI*.74,40)
	jewel(at+Vector2(-52.,-27.),6.,Color("c08037"))
	caption("NO. %03d    /    %s" % [int(datum.get("dex_no",0)),"最初的伙伴" if zh else "PARTNER"],Vector2(1120.,51.),15,Color("55817a"),199.,false)
	caption(LocalLanguage.text(_species),Vector2(1120.,89.),29,INK,199.,false)
	var i := 0
	for type in kind:
		var here := Vector2(1120.+(i-(kind.size()-1)*.5)*82.,132.)
		pill(here,Vector2(75.,28.),Color(TYPE_INK.get(type,"465f45")))
		caption(String(TYPE_ZH.get(type,type)) if zh else String(type).capitalize(),here,16,MILK,70.,false)
		i+=1
	i=0
	for line in String(NOTES.get(_species,["",""])[0 if zh else 1]).split("\n"):
		caption(line,Vector2(1072.,181.+i*24.),17,INK,324.,false,false)
		i+=1
