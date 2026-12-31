extends "res://scripts/world/sign_post.gd"
## Normal NPC focus and dialogue ownership, so the same action works with
## controller, keyboard and touch. Nothing is added to the bag or team.
var scene:Control
var room:Node3D
var unit:=0

static func key(n:int)->String:
	return "coast_workshop_%02d"%n

static func progress()->int:
	var n:=0
	for i in range(1,19):
		n+=int(bool(Game.flags.get(key(i),false)))
	return n

func setup(host:Node3D, number:int, label:String)->void:
	unit=number
	room=host
	name="Workshop"
	title=label
	model=""
	verb="寻印" if TranslationServer.get_locale().begins_with("zh") else "Inspect"
	position=Vector3(-3.125,0,1.875)

func focus_reach()->float:
	return 2.16

func prompt_anchor()->Vector3:
	return to_global(Vector3(0.,1.976,0.))

func interact(player:Node3D)->void:
	if is_instance_valid(scene) or not is_instance_valid(player) or not Game.get_hud():
		return
	scene=load("res://scripts/coast/curio_view.gd").new()
	scene.inn=room
	scene.unit=unit
	scene.title=title
	Game.get_hud().add_child(scene)
	await scene.finished
	scene=null
