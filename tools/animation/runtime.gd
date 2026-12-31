extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var ids = ["Pikachu", "Arcanine", "Dragonite"]
	var temp_dir = ""
	for id in ids:
		if not FileAccess.file_exists("res://out/" + id + ".glb"):
			var output = []
			if OS.execute("mktemp", ["-d", OS.get_temp_dir().path_join("animation-runtime-XXXXXXXX")], output) != 0 or output.is_empty():
				printerr("Could not create temporary bake directory")
				quit(1)
				return
			temp_dir = output[0].strip_edges()
			var blender = "blender"
			if FileAccess.file_exists("/Applications/Blender.app/Contents/MacOS/Blender"):
				blender = "/Applications/Blender.app/Contents/MacOS/Blender"
			var args = ["ANIMATION_BAKE_OUT=" + temp_dir, "BLENDER_USER_CONFIG=" + temp_dir.path_join("config"), blender, "-b", "-t", "4", "--python-exit-code", "1", "-P", ProjectSettings.globalize_path("res://bake.py")]
			if OS.execute("env", args, [], true) != 0:
				printerr("Animation bake failed")
				remove_tree(temp_dir)
				quit(1)
				return
			break
	var ok = validate_models(ids, temp_dir)
	if not temp_dir.is_empty():
		remove_tree(temp_dir)
	quit(0 if ok else 1)

func remove_tree(path):
	var dir = DirAccess.open(path)
	if dir == null:
		printerr("Could not open temporary directory: ", path)
		return
	dir.include_hidden = true
	dir.include_navigational = false
	dir.list_dir_begin()
	var name = dir.get_next()
	while not name.is_empty():
		var child = path.path_join(name)
		if dir.current_is_dir() and not dir.is_link(name):
			remove_tree(child)
		else:
			DirAccess.remove_absolute(child)
		name = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(path)

func validate_models(ids, temp_dir):
	var ok = true
	for id in ids:
		var doc = GLTFDocument.new()
		var state = GLTFState.new()
		var path = ProjectSettings.globalize_path("res://out/" + id + ".glb")
		if not FileAccess.file_exists(path):
			path = temp_dir.path_join(id + ".glb")
		if doc.append_from_file(path, state) != OK:
			return false
		var model = doc.generate_scene(state,30,true)
		root.add_child(model)
		var players = model.find_children("*","AnimationPlayer",true,false)
		if players.size()!=1:
			print(id,players)
			model.free()
			return false
		var player = players[0]
		var targets = {"Pikachu":"Head LEar1 REar1 Tail1","Arcanine":"Neck Head Tail1 Tail2","Dragonite":"Wing_L Wing_R"}[id].split(" ")
		if not check(player,targets):
			print("FAIL ",id)
			ok = false
		else:
			print("PASS ",id)
		model.free()
	return ok

func check(player,targets):
	var merged = Animation.new()
	merged.length = 2
	var paths = {}
	for key in player.get_animation_list():
		var clip = player.get_animation(key)
		if abs(clip.length-2) > .0001:
			return false
		for i in clip.get_track_count():
			clip.copy_track(i,merged)
			if clip.track_get_type(i)!=Animation.TYPE_ROTATION_3D:
				continue
			var path = clip.track_get_path(i)
			var label = str(path).get_slice(":",1) if path.get_subname_count() else str(path.get_name(path.get_name_count()-1))
			if label in targets:
				if paths.has(label):
					return false
				paths[label] = path
	if paths.size()!=targets.size():
		return false
	var lib = AnimationLibrary.new()
	lib.add_animation("sample",merged)
	player.add_animation_library("qa",lib)
	player.play("qa/sample")
	var samples = {}
	for label in targets:
		samples[label] = []
	for frame in 61:
		player.seek(frame/30.0,true)
		for label in targets:
			var path = paths[label]
			var node = player.get_node(player.root_node).get_node_or_null(NodePath(path.get_concatenated_names()))
			if not node:
				return false
			if path.get_subname_count():
				var bone = node.find_bone(label)
				if bone < 0:
					return false
				samples[label].append(node.get_bone_pose_rotation(bone))
			else:
				samples[label].append(node.quaternion)
	for label in targets:
		var q = samples[label]
		var peak = 0.0
		for rot in q:
			peak = max(peak,q[0].angle_to(rot))
		var seam = q[0].angle_to(q[60])
		var incoming = q[59].inverse()*q[60]
		var outgoing = q[0].inverse()*q[1]
		var jump = incoming.angle_to(outgoing)*30
		print(label," excursion_deg=",rad_to_deg(peak)," seam_deg=",rad_to_deg(seam)," velocity_delta_rad_s=",jump)
		if not is_finite(peak+seam+jump) or peak < .02 or seam > .002 or jump > .25:
			return false
	return true
