extends SceneTree
## A scripted group is used for targeting, without running normal herd AI.
## Both leaving the room early and completing the event must release it.

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	load("res://scripts/state/save_game.gd").enabled=false
	root.get_node("Debug").fps_on=false
	var event_script=load("res://scripts/world/rescue_event.gd")
	var herd_script=load("res://scripts/world/herd.gd")
	var failures:=0
	for route in ["leave", "rescue", "lose"]:
		var host:=Node3D.new()
		root.add_child(host)
		var event=event_script.spawn_scripted(host,Vector3.ZERO,{"boss":"Kakuna","others":["Weedle","Weedle"]})
		var swarm:Node=event._swarm
		var grouped:bool=is_instance_valid(swarm) and swarm.get_parent()==event and not swarm.can_process()
		for attacker in event.attackers:
			grouped=grouped and herd_script.of(attacker)==swarm
		if route!="leave":
			event.resolve(route=="rescue")
			await process_frame
		host.free()
		await process_frame
		var gone:bool=not is_instance_valid(swarm) and not is_instance_valid(event)
		if not grouped or not gone:
			failures+=1
			push_error(route+" swarm did not retire correctly")
		print("SWARM ",route," grouped=",grouped," gone=",gone)
	await preload("compact.gd").settle(self)
	quit(0 if failures==0 else 1)
