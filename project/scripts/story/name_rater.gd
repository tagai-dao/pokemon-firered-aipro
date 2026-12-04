extends RefCounted



const NicknameFlow: = preload("res://scripts/ui/nickname_flow.gd")
const WHO: = "Name Rater"


static func run(story: Node, _npc: Node3D) -> void :
	await story.begin(false)
	if not await story.ask(WHO, "Want me to rate the nicknames of\nyour POKéMON?"):
		await _bye(story)
		return
	var choices: Array = []
	for i in Game.party.size():
		var mon = Game.party[i]
		choices.append({"id": str(i), "label": "%s  Lv %d" % [mon.display_name, mon.level]})
	choices.append({"id": "back", "label": "CANCEL"})
	var picked: String = await story.ask_choice(WHO, "Which POKéMON's nickname should\nI critique?", choices)
	if picked == "" or picked == "back":
		await _bye(story)
		return
	var mon = Game.party[int(picked)]
	if mon.egg:
		await story.say(WHO, ["Now, now.\nThat is merely an EGG!"])
		story.end()
		return
	var name: = String(mon.display_name).to_upper()
	if not mon.can_rename(Game.state.trainer_id, Game.state.player_name):
		await story.say(WHO, ["%s, is it?\nThat is a truly impeccable name!" % name, "Take good care of %s!" % name])
		story.end()
		return
	await story.say(WHO, ["%s, is it?\nThat is a decent nickname!" % name, "But, would you like me to give it\na nicer name?"])
	if not await story.ask(WHO, "How about it?"):
		await _bye(story)
		return
	await story.say(WHO, ["Ah, good. Then, what shall the new\nnickname be?"])
	var changed: bool = await NicknameFlow.rename(mon)
	var now: = String(mon.display_name).to_upper()
	if changed:
		await story.say(WHO, ["Done! From now on, this POKéMON\nshall be known as %s!" % now, 
			"It is a better name than before!\nHow fortunate for you!"])
	else:
		await story.say(WHO, ["Done! From now on, this POKéMON\nshall be known as %s!" % now, 
			"It looks no different from before,\nand yet, this is vastly superior!", "How fortunate for you!"])
	story.end()


static func _bye(story: Node) -> void :
	await story.say(WHO, ["I see.\nDo come visit again."])
	story.end()
