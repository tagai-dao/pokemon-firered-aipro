extends SceneTree
func _initialize():
	call_deferred("run")
func run():
	var rig = load("res://scripts/camera_rig.gd").new()
	var cam = Camera3D.new()
	cam.name = "Camera3D"
	rig.add_child(cam)
	root.add_child(rig)
	cam.position = Vector3(0,2,10)
	var buddy = Node3D.new()
	root.add_child(buddy)
	buddy.add_to_group("companion")
	buddy.position = Vector3(4,0,0)
	var cards = load("res://scripts/world/tree_cards.gd")
	var id = JSON.parse_string(FileAccess.get_file_as_string(cards.MANIFEST)).trees[0].id
	var tree = cards.place(rig, Vector3.ZERO, {"tree_card":id, "height_m":2.5, "cover":true})
	if not tree.has_meta("solid_tree"):
		push_error("3D tree missing camera registration")
		quit(1)
		return
	var mesh = tree.get_meta("solid_tree")
	# Camera inside crown, player only, companion only, then clear.
	for point in [Vector3(0,2,10), Vector3(0,1,5), Vector3(2,1,5), Vector3(9,1,5)]:
		tree.position = point - mesh.transform * mesh.get_aabb().get_center()
		rig._fade_buildings(0.016)
		var hidden = mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		if hidden != (point.x < 9):
			push_error("Unexpected tree visibility at " + str(point))
			quit(1)
			return
	for model in ["pallet_kit/town_sign", "hgss/route_1/sign_route"]:
		cam.position.x = 0
		var post = load("res://scripts/world/sign_post.gd").new()
		post.model = model
		post.position = Vector3(0,0,4)
		rig.add_child(post)
		var registered := false
		for node in post.get_children():
			if node.has_meta("sight_bounds"):
				registered = true
				rig._fade_buildings(0.016)
				if node.visible or not post.visible:
					printerr("Sign did not yield to player")
					quit(1)
					return
				cam.position.x = 14
				rig._fade_buildings(0.016)
				if not node.visible:
					printerr("Sign missing after camera moved")
					quit(1)
					return
		if not registered:
			printerr("Sign missing bounds")
			quit(1)
			return
		post.free()
	print("PASS tree occlusion and recovery, sign visibility")
	quit()
