extends SceneTree
## Touch cancellation, mixed input and focus loss must never commit a tap.

var failures := 0

func _initialize() -> void:
	ProjectSettings.set_setting("aipro/league_online_enabled", false)
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL input recovery ", label)


func _key(event_type: String) -> void:
	# Use the normal canvas binding, including Godot's physical-key state.
	JavaScriptBridge.eval("""
	window.setTimeout(() => {
		const canvas = document.querySelector('canvas')
		canvas.focus()
		canvas.dispatchEvent(new KeyboardEvent('%s', {key:'ArrowRight', code:'ArrowRight',
			bubbles:true, cancelable:true, keyCode:39, which:39}))
	}, 0)
	""" % event_type)
	for frame in 4:
		await process_frame


func _run() -> void:
	var touch = root.get_node("Touch")
	touch.forced = true
	touch._refresh()
	touch._roles[4] = {"kind":"stick"}
	touch._apply_stick(Vector2.UP)
	touch._press_role(5, "run")
	check(Input.is_action_pressed("move_up") and Input.is_action_pressed("run"), "two fingers")
	var cancel := InputEventScreenTouch.new()
	cancel.canceled = true
	cancel.index = 4
	touch._input(cancel)
	check(not Input.is_action_pressed("move_up") and Input.is_action_pressed("run"), "cancel just stick")
	touch._end(5)
	touch._press_role(5, "run")
	touch._press_role(6, "run")
	touch._end(5, true)
	check(Input.is_action_pressed("run"), "other finger holds action")
	touch._begin(6, Vector2(45, 70))
	check(not Input.is_action_pressed("run"), "reused identifier")
	if OS.has_feature("web"):
		# Fire an actual DOM cancel, followed by the template's ordinary
		# touchend. The other identifier must remain pressed until blur.
		touch._release_all()
		touch._roles[12] = {"kind":"move_wait", "action":"move_1", "t":0.0}
		touch._press_role(13, "run")
		print("INPUT_DOM_CANCEL")
		JavaScriptBridge.eval("""
		window.setTimeout(() => {
			const canvas = document.querySelector('canvas')
			const contact = {identifier:12, target:canvas, clientX:130, clientY:50}
			let cancelEvent
			try {
				cancelEvent = new TouchEvent('touchcancel',{changedTouches:[new Touch(contact)],bubbles:true})
			} catch {
				// Desktop WebKit exposes Touch but disallows its constructor.
				cancelEvent = new Event('touchcancel',{bubbles:true})
				const changed = [contact]
				changed.item = i => changed[i]
				Object.defineProperty(cancelEvent,'changedTouches',{value:changed})
			}
			canvas.dispatchEvent(cancelEvent)
		}, 0)
		""")
		for frame in 10:
			await process_frame
			if not touch._roles.has(12):
				break
		check(not touch._roles.has(12) and touch._roles.has(13), "DOM cancel one finger")
		check(not Input.is_action_pressed("move_1") and touch._pulses.is_empty(), "DOM cancel skips tap")
		print("INPUT_DOM_BLUR")
		JavaScriptBridge.eval("window.setTimeout(() => window.dispatchEvent(new Event('blur')), 0)")
		for frame in 10:
			await process_frame
			if touch._roles.is_empty():
				break
		check(touch._roles.is_empty() and not Input.is_action_pressed("run"), "browser blur releases remaining finger")
		await _key("keydown")
		check(Input.is_action_pressed("move_right"), "canvas accepts keyboard")
		JavaScriptBridge.eval("window.setTimeout(() => window.dispatchEvent(new Event('blur')), 0)")
		for frame in 4:
			await process_frame
		check(not Input.is_action_pressed("move_right") and not Input.is_key_pressed(KEY_RIGHT),
			"losing focus clears a missing keyup")
		await _key("keydown")
		check(Input.is_action_pressed("move_right"), "keyboard recovers after blur")
		await _key("keyup")
		check(not Input.is_action_pressed("move_right"), "fresh keyup")
		await _key("keydown")
		JavaScriptBridge.eval("window.setTimeout(() => document.querySelector('canvas').blur(), 0)")
		for frame in 4:
			await process_frame
		check(not Input.is_action_pressed("move_right") and not Input.is_key_pressed(KEY_RIGHT),
			"key release when a page element takes focus")
		print("INPUT_DOM_KEYBOARD")
	var ring = load("res://scripts/ui/kit/pk_party_ring.gd").new()
	var picked := []
	ring.picked.connect(func(slot): picked.append(slot))
	ring.press_slot(1)
	touch._roles[7] = {"kind":"ring", "ring":ring}
	touch._roles[8] = {"kind":"move_wait", "action":"move_1", "t":0.0}
	touch._tap_cand[8] = {"p":Vector2.ZERO, "t":Time.get_ticks_msec(), "moved":0.0}
	touch._press_dpad(9, "pk_down")
	touch._pulses.append({"action":"move_3", "until":Time.get_ticks_msec() + 500})
	touch._fire_event("move_3", true)
	var controls = load("res://scripts/controls.gd")
	controls._party_down[1] = Time.get_ticks_msec()
	controls._party_held[1] = false
	touch._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	Input.flush_buffered_events()
	check(controls._party_down.is_empty() and controls._party_held.is_empty(), "party shortcut cancelled")
	check(touch._roles.is_empty() and touch._tap_cand.is_empty() and touch._pulses.is_empty(), "stale contacts")
	check(ring._hold_slot == -1 and picked.is_empty(), "no slot activated")
	check(touch._repeat_action.is_empty() and not Input.is_action_pressed("pk_down"), "stale repeat")
	check(not Input.is_action_pressed("move_1") and not Input.is_action_pressed("move_3"), "stale skill")
	touch._end(7)
	check(picked.is_empty(), "late touchend")
	touch._roles[10] = {"kind":"ring", "ring":ring}
	ring.free()
	touch._release_all()
	var transitions = root.get_node("Transitions")
	var menu := Node.new()
	root.add_child(menu)
	menu.add_to_group("touch_menu")
	touch._roles[11] = {"kind":"move_wait", "action":"move_2", "t":0.0}
	Input.action_press("move_up")
	transitions._transitioning = true
	touch._process(1.0)
	touch._begin(12, touch.a_rect().get_center())
	check(touch._roles.is_empty() and not Input.is_action_pressed("move_2"), "no taps during map loading")
	check(Input.is_action_pressed("move_up"), "scene change keeps unrelated keyboard direction")
	transitions._transitioning = false
	Input.action_release("move_up")
	menu.add_to_group("web_world_loading")
	touch._begin(12, touch.a_rect().get_center())
	check(touch._roles.is_empty(), "world download keeps virtual buttons inactive")
	menu.remove_from_group("web_world_loading")
	touch._begin(12, touch.a_rect().get_center())
	check(touch._roles.has(12), "fresh contact on arrival")
	touch._end(12, true)
	menu.free()
	touch._apply_stick(Vector2.RIGHT)
	check(Input.is_action_pressed("move_right"), "fresh gesture")
	touch._release_all()
	print("INPUT_RECOVERY failures=", failures)
	quit(int(failures != 0))
