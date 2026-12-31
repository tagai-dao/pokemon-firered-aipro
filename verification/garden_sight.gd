extends "companions_reel.gd"
## Replay the actual toss, including the moving scenery. A control run can
## isolate the pavilion's foliage without moving the camera or the actor.
func _take()->void:
	var last:=reel_frame
	super._take()
	if last==reel_frame or not moments.has("throw") or moments.has("exit"):return
	var frame:=reel_frame-int(moments.throw)
	var garden:=get_first_node_in_group("coast_garden")
	if not garden:return
	var play:Node3D=garden.court
	if frame==1 and "no_leaves" in args:
		var leaf:=play.find_child("Foliage",true,false) as MeshInstance3D
		if check(is_instance_valid(leaf),"foliage control"):
			leaf.hide()
			print("FOLIAGE OFF ",leaf.get_path())
	if frame in [1,18,22,24,26,28,30,31,32,33,34,35,36,37,38,39,40,41,42,44,48,51,57,68,76]:
		var path:=out.path_join("toss-%03d.png"%frame)
		check(root.get_texture().get_image().save_png(path)==OK,path)
		print("TOSS ",frame," eye=",play.camera.global_position," focus=",play._eye_pos," actor=",play.actor.position," ball=",play.orb.position)
