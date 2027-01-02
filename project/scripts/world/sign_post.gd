extends Node3D


const Props: = preload("res://scripts/world/props.gd")

@export var title: = "Sign"

@export var inscription: = "WELCOME TO\nPALLET TOWN"
@export var lines: PackedStringArray = PackedStringArray(["..."])
@export var model: = "nature/sign"

@export var board_texts: PackedStringArray = PackedStringArray()
@export var model_scale: = 2.2


@export var model_rot: = 180.0


@export var model_billboard: = false
@export var model_tint: = Color.WHITE

@export var town_colour: = ""

@export var hidden_by_flag: = ""


@export var sets_flag: = ""

@export var story_event: = ""

@export var verb: = ""

@export var done_lines: PackedStringArray = PackedStringArray()

var _town_label: Label3D

var npc_name: String:
	get:
		return title


static func coast_detail(sign_name: StringName, sign_model: String) -> String:
	if sign_name == &"LabSign" and sign_model == "hgss/common/sign_a":
		return "lab_board"
	if sign_name in [&"PlayerMailbox", &"RivalMailbox"] and sign_model == "hgss/common/mailbox":
		return "letterbox"
	if sign_model == "pallet_kit/town_sign":
		return "town_board"
	return ""


func _ready() -> void :
	if hidden_by_flag != "" and Game.flags.get(hidden_by_flag, false):
		queue_free()
		return
	add_to_group("npc")
	if model != "":

		var opts: = {"scale": model_scale, "collide": "box", "rot": model_rot, "tint": model_tint}
		var detail := coast_detail(name, model)
		if detail != "":
			opts["coast_detail"] = detail
			opts["rot"] = 0.
		if model == "hgss/route_1/sign_route":
			opts["tint"] = model_tint * Color("a9b2ab")
		if model_billboard:
			opts["billboard"] = true
		if town_colour != "":
			opts["town_colour"] = town_colour
		var inst: = Props.place(self, model, global_position, opts)
		if model == "pewter_kit/signpost" and board_texts.size() == 2:
			for i in 2:
				var board: = Label3D.new()
				board.text = board_texts[i]
				board.font_size = 32
				board.pixel_size = 0.0013
				board.modulate = Color("593a20")
				board.outline_size = 0
				board.position = Vector3(-0.075 if i == 0 else 0.08, 0.665 if i == 0 else 0.42, 0.09)
				inst.add_child(board)
				Props.pallet_decor(board)
		if inst.get_meta("coast_detail", "") in ["town_board", "lab_board"]:
			var town := model == "pallet_kit/town_sign"
			var crest := Label3D.new()
			crest.font_size = 68 if town else 48
			crest.position = Vector3(0.,1.13,.113) if town else Vector3(.097,.797,.104)
			crest.outline_size = 0
			crest.modulate = Color("ffe2a4")
			crest.shaded = true
			inst.add_child(crest)
			Props.pallet_decor(crest)
			if town:
				_town_label = crest
				_update_town_label()
			else:
				crest.text = "大木\n研究所" if TranslationServer.get_locale().begins_with("zh") else "OAK\nLAB"
				crest.pixel_size = .00234
		elif model == "pallet_kit/town_sign":
			var label: = Label3D.new()
			label.font_size = 40
			label.modulate = Color("593a20")
			label.outline_size = 0
			label.position = Vector3(0, 0.59, 0.1)
			inst.add_child(label)
			Props.pallet_decor(label)
			_town_label = label
			_update_town_label()
		if is_instance_valid(inst) and ("sign" in model.get_file() or "notice_board" in model.get_file() or inst.has_meta("coast_detail")):
			# Register the visual only. The collider and interaction remain live.
			Props.register_sight_prop(inst)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_instance_valid(_town_label):
		_update_town_label()


func _update_town_label() -> void:
	# Each board owns its heading. Nearby zones can be loaded together,
	# and Cerulean's training camp shares the city entrance model.
	if _town_label.get_parent().get_meta("coast_detail", "") != "town_board":
		_town_label.text = tr(inscription)
		_town_label.pixel_size = .002
		return
	var heading := lines[0].get_slice("\n", 0) if not lines.is_empty() else ""
	if heading.is_empty() or heading == "...":
		heading = inscription.replace("\n", " ")
	var caption := tr(heading)
	var zh := TranslationServer.get_locale().begins_with("zh")
	if zh and caption.length() == 3:
		caption = "  ".join(caption.split(""))
	elif caption.length() > 16:
		caption = tr(inscription)
	_town_label.text = caption
	var font := _town_label.font if _town_label.font else ThemeDB.fallback_font
	var width := font.get_multiline_string_size(caption, HORIZONTAL_ALIGNMENT_CENTER, -1, _town_label.font_size).x
	_town_label.pixel_size = minf(.00347 if zh else .0025, 1.29 / maxf(1., width))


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
