extends Node3D


const Props: = preload("res://scripts/world/props.gd")

@export var title: = "Sign"
@export var lines: PackedStringArray = PackedStringArray(["..."])
@export var model: = "nature/sign"
@export var model_scale: = 2.2


@export var model_rot: = 180.0


@export var model_billboard: = false
@export var model_tint: = Color.WHITE

@export var hidden_by_flag: = ""


@export var sets_flag: = ""

@export var story_event: = ""

@export var verb: = ""

@export var done_lines: PackedStringArray = PackedStringArray()

var npc_name: String:
	get:
		return title


func _ready() -> void :
	if hidden_by_flag != "" and Game.flags.get(hidden_by_flag, false):
		queue_free()
		return
	add_to_group("npc")
	if model != "":

		var opts: = {"scale": model_scale, "collide": "box", "rot": model_rot, "tint": model_tint}
		if model_billboard:
			opts["billboard"] = true
		Props.place(self, model, global_position, opts)


func prompt_verb() -> String:
	return verb if verb != "" and not _done() else "Read"


func _done() -> bool:
	return sets_flag != "" and Game.flags.get(sets_flag, false)



func prompt_anchor() -> Vector3:
	return global_position + Vector3(0, 2.2, 0)


func talk_to(_player: Node3D) -> PackedStringArray:
	return done_lines if _done() and not done_lines.is_empty() else lines


func finish_talk() -> void :
	if story_event != "" and not Game.flags.get(sets_flag, false):
		var st: = get_node_or_null("/root/Story")
		if st:
			st.trigger(story_event, self)
	if sets_flag == "" or Game.flags.get(sets_flag, false):
		return
	Game.flags[sets_flag] = true
	Audio.play("sfx/world/door")
	for n in get_parent().find_children("*", "Node3D", true, false):
		if n.get("requires_flag") == sets_flag and n.has_method("_rebuild"):
			n._rebuild()
		elif n != self and n.get("hidden_by_flag") == sets_flag:
			n.queue_free()
