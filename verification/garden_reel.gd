extends "album_reel.gd"
## A one-minute continuous path from the actual map, via the watch, to the
## courtyard and back. The player camera is driven smoothly for recording.
var court:Node3D
var garden:Control
var wrist:Node

func scenery()->void:
	await rest(3.01)
	var pos:Vector3=avatar.global_position
	cue("start")
	await pan(Vector3(-15.8,-3.,.07),44)
	cue("watch")
	tap(KEY_I)
	await hold(33)
	for n in 3:
		cue("swap")
		tap(KEY_RIGHT)
		await hold(17)
	wrist=get_first_node_in_group("wrist_launcher")
	check(wrist and wrist.dial and wrist.dial.selected==3,"open watch")
	await hold(14)
	cue("enter")
	tap(KEY_C)
	await hold(14)
	garden=get_first_node_in_group("coast_garden")
	check(is_instance_valid(garden),"enter garden")
	if not garden:return
	garden.album=out.path_join("album")
	court=garden.court
	court.heard.connect(_sound)
	court.returned.connect(_score)
	court.celebrated.connect(_salute)
	await _travel(210,.0,.172,.949)
	cue("call")
	tap(KEY_Z)
	await hold(35)
	cue("toss")
	tap(KEY_S)
	for n in 3:
		for i in 100:
			if court.state==court.State.PASS and court.window()>.755:break
			await _next()
		check(court.state==court.State.PASS,"ball coming back")
		if n<2:tap(KEY_S)
		await hold(3)
	await hold(22)
	check(court.score==3 and court.best>=2 and game.flags.get("coast_garden",false),"reward")
	await _travel(465,.456,.22,1.02)
	cue("swap")
	tap(KEY_E)
	await hold(26)
	cue("portrait")
	tap(KEY_P)
	await hold(19)
	tap(KEY_H)
	await _travel(628,-.92,.07,.956)
	tap(KEY_Z)
	await _travel(690,-.793,.125,.881)
	cue("dusk")
	tap(KEY_T)
	await _travel(741,-.642,.119,1.063)
	cue("swap")
	tap(KEY_E)
	await _travel(858,.443,.305,.956)
	tap(KEY_Z)
	await _travel(895,.366,.203,1.)
	cue("swap")
	tap(KEY_E)
	await _travel(944,-.327,.337,1.041)
	tap(KEY_Z)
	tap(KEY_T)
	cue("lanterns")
	await _travel(1014,-.14,.094,.908)
	cue("swap")
	tap(KEY_E)
	await _travel(1061,.419,.055,.984)
	tap(KEY_Z)
	await _travel(1095,.258,.206,.962)
	cue("swap")
	tap(KEY_E)
	await _travel(1147,-.202,.146,1.079)
	tap(KEY_H)
	await hold(11)
	cue("frame")
	tap(KEY_F)
	await hold(17)
	tap(KEY_Z)
	await hold(15)
	cue("press")
	tap(KEY_S)
	await hold(46)
	check(not garden.last_path.is_empty() and FileAccess.file_exists(garden.last_path),"printed souvenir")
	tap(KEY_H)
	await _travel(1307,.184,.062,.942)
	cue("exit")
	tap(KEY_H)
	await hold(4)
	tap(KEY_P)
	await hold(16)
	tap(KEY_A)
	await hold(33)
	check(wrist.dial and wrist.dial.selected==2,"selected member at wrist")
	tap(KEY_A)
	await hold(13)
	cue("home")
	await pan(Vector3(7.,-8.,.654),1440-frame)
	check(frame==1440 and avatar.controls_enabled,"release")
	check(avatar.global_position.distance_to(pos)<.027,"no displacement")
	for k in ["AudioStreamPlayer","AudioStreamPlayer3D"]:
		for node in root.find_children("*",k,true,false):node.stop()
	mixer.stop_music(.08)
	mixer.set_ambience("",.08)
	await rest(.515)


func _travel(end:int,bearing:float,altitude:float,magnification:float)->void:
	check(frame<end,"inside time for "+str(end))
	var start:=Vector3(court.yaw,court.pitch,court.zoom)
	var dest:=Vector3(bearing,altitude,magnification)
	var steps:=end-frame
	for i in steps:
		var p:=start.lerp(dest,smoothstep(0.,1.,float(i+1)/steps))
		court.orbit(Vector2(p.x-court.yaw,p.y-court.pitch))
		court.zoom=p.z
		await _next()


func _sound(fx:String,amplitude:float)->void:
	cue("fx_%s_%.4f"%[fx,amplitude])


func _score(number:int)->void:
	cue("score"+str(number))


func _salute(quick:bool)->void:
	cue("volley" if quick else "hello")
