extends "field_kit.gd"
## Dispatch real action bindings inside an isolated game tree. Never send OS keys.
func _shot(label:String)->void:
	if DisplayServer.get_name()!="headless":await super(label)

func _test_dial(launcher:Node)->void:
	var order=game.party.duplicate()
	var before=game.companions.keys()
	var controls=load("res://scripts/controls.gd")
	var old=controls._context_overrides.duplicate(true)
	controls._context_overrides.overworld={"wrist":[{"key":KEY_TAB},{"button":JOY_BUTTON_LEFT_STICK}],"photo":[{"key":KEY_I}]}
	controls._migrate_watch_binding()
	var migrated=controls._context_overrides.overworld.wrist
	_check(migrated==[{"key":KEY_F},{"button":JOY_BUTTON_LEFT_STICK}],"legacy Tab migration avoids occupied I")
	controls._context_overrides=old
	await _key(KEY_TAB)
	_check(not is_instance_valid(launcher.dial) and not game.menu_open,"Tab leaves field free")
	await _key(KEY_I)
	await create_timer(.7).timeout
	var dial=launcher.dial
	_check(is_instance_valid(dial) and game.menu_open and not player.controls_enabled,"I opens watch")
	if not is_instance_valid(dial):return
	await _key(KEY_TAB)
	_check(dial==launcher.dial and not dial._closing,"Tab cannot close the watch")
	for i in [0,1,2,3,4,5,0]:
		await _key(KEY_1+i)
		_check(dial.selected==i and dial._cursor==-1,"direct slot "+str(i+1))
	await _key(KEY_LEFT)
	_check(dial.selected==5,"left wraps")
	await _key(KEY_RIGHT)
	_check(dial.selected==0,"right wraps")
	await _key(KEY_E)
	_check(dial.selected==1,"next")
	await _key(KEY_Q)
	_check(dial.selected==0,"previous")
	await _key(KEY_DOWN)
	_check(dial._cursor==0,"menu navigation")
	await _key(KEY_4)
	_check(dial.selected==3 and dial._cursor==-1,"shortcut leaves menu")
	await create_timer(.7).timeout
	await _shot("selected-four")
	await _key(KEY_S)
	await create_timer(.8).timeout
	var panel=game.get_hud().sub_panel("pokemon")
	_check(is_instance_valid(panel) and panel.visible and panel.sel==3 and panel.mode=="slots","S carries fourth selection to party")
	if not is_instance_valid(panel) or not panel.visible:return
	await _shot("party-four")
	for i in [0,1,2,3]:
		await _key(KEY_1+i)
		_check(panel.sel==i and panel.mode=="slots","party direct slot "+str(i+1))
	await _key(KEY_KP_2)
	_check(panel.sel==1,"keypad")
	await _key(KEY_S)
	_check(panel.mode=="actions" and panel.sel==1,"S opens selected actions")
	await _key(KEY_4)
	_check(panel.mode=="actions" and panel.sel==1,"actions keep selection")
	await _key(KEY_A)
	await _key(KEY_A)
	await create_timer(.7).timeout
	dial=launcher.dial
	_check(is_instance_valid(dial) and dial.selected==1,"back retains party selection")
	if not is_instance_valid(dial):return
	await _touch_portrait(dial,3)
	_check(dial.selected==3,"touch selects fourth partner")
	await create_timer(.55).timeout
	await _touch_portrait(dial,0)
	_check(dial.selected==0,"touch returns to first partner")
	await create_timer(.55).timeout
	await _key(KEY_Z)
	_check(dial._play<.7,"greeting")
	await _key(KEY_I)
	await create_timer(.6).timeout
	_check(not game.menu_open and player.controls_enabled,"field controls restored")
	_check(before==game.companions.keys() and order==game.party,"party and field unchanged")
	game.party.resize(1)
	game.party_changed.emit()
	await _key(KEY_I)
	await create_timer(.5).timeout
	dial=launcher.dial
	if not is_instance_valid(dial):
		_check(false,"reopen")
		return
	await _key(KEY_4)
	_check(dial.selected==0 and dial._noted>0. and not dial._closing,"empty slot ignored")
	await _key(KEY_ESCAPE)
	await create_timer(.5).timeout
	game.party.clear()
	game.party_changed.emit()
	await _key(KEY_I)
	await create_timer(.55).timeout
	dial=launcher.dial
	if is_instance_valid(dial):
		await _key(KEY_1)
		await _key(KEY_S)
		_check(dial._noted>0. and not dial._closing,"empty party is safe")
		await _key(KEY_A)
		await create_timer(.55).timeout
	else:
		_check(false,"watch accessible without companions")
	game.party.assign(order)
	game.party_changed.emit()
	_check(not game.menu_open and player.controls_enabled,"Esc closes watch")


func _touch_portrait(dial:Control,index:int)->void:
	var local:Vector2=dial._positions[index]-Vector2(0.,.38*dial._diameters[index])
	for down in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=1
		event.pressed=down
		event.position=dial.position+local*dial.frame_ratio
		root.push_input(event,true)
		await process_frame
