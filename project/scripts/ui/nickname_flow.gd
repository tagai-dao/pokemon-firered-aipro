extends RefCounted




const NameEntry: = preload("res://scripts/ui/kit/pk_name_entry.gd")
const MonScript: = preload("res://scripts/stats/mon.gd")




static func after_catch(mon: RefCounted, first: bool) -> void :
	var hud = Game.get_hud()
	if hud == null or mon == null or not hud.has_method("ask_yes_no"):
		return
	var sp: = String(mon.species).to_upper()
	var p: = Game.get_player()
	var had_controls: bool = p != null and p.controls_enabled
	if p:
		p.controls_enabled = false
	if first and hud.has_method("dex_register"):
		hud.open_dialog("", PackedStringArray(["%s's data was\nadded to the POKéDEX." % sp]))
		await hud.dialog_closed
		await hud.dex_register(String(mon.species))
		if p and is_instance_valid(p):
			p.controls_enabled = false
	if await hud.ask_yes_no("", "Give a nickname to the\ncaptured %s?" % sp):
		await rename(mon)
	if p and is_instance_valid(p) and had_controls:
		p.controls_enabled = true




static func rename(mon: RefCounted) -> bool:
	var hud = Game.get_hud()
	if hud == null or mon == null:
		return false
	var entry: = NameEntry.new()
	hud.add_child(entry)
	entry.reset_size()
	entry.position = (entry.get_viewport_rect().size - entry.size) * 0.5
	var was_menu: bool = Game.menu_open
	Game.menu_open = true


	var p: = Game.get_player()
	var had_controls: bool = p != null and p.controls_enabled
	if p:
		p.controls_enabled = false
	var typed: String = await entry.ask("%s's NICKNAME?" % String(mon.species).to_upper(), 
		String(mon.nickname).to_upper(), MonScript.NICK_LEN)
	Game.menu_open = was_menu
	if p and is_instance_valid(p) and had_controls:
		p.controls_enabled = true
	entry.queue_free()
	var old: = String(mon.nickname)
	mon.nickname = MonScript.clean_nickname(typed, String(mon.species))
	Game.party_changed.emit()
	return mon.nickname != old
