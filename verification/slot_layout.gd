extends SceneTree
func _initialize():
	call_deferred("run")
func run():
	var menu = load("res://scripts/front/save_slots_menu.gd").new()
	root.add_child(menu)
	var failed := false
	for lang in ["zh_CN","en"]:
		TranslationServer.set_locale(lang)
		menu.open([{},{"location":"KANTO"},{}])
		for i in [0,1,3]:
			menu._refresh_slot_footer(i)
			await process_frame
			await process_frame
			var hint = menu._slot_hint
			var w = hint.get_theme_font("font").get_string_size(hint.text,HORIZONTAL_ALIGNMENT_LEFT,-1,20).x
			print("LAYOUT ",lang," ",i," ",w,"/",hint.size.x," end=",menu._win.position+menu._win.size)
			if w > hint.size.x + 1 or menu._win.position.x + menu._win.size.x > menu._side_win.position.x or menu._win.position.y + menu._win.size.y > 660:
				failed = true
		menu.close()
	menu.free()
	print("LAYOUT failed=",failed)
	quit(1 if failed else 0)
