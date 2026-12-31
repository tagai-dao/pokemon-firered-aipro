extends "book.gd"
## Three cameras on the same physics tick. Compare the actual hero/ball
## meshes against the lit court both with and without the drifting petals.
## The marker is opaque and uses the same skinned geometry in each image.
const SIZE:=Vector2i(320,180)
const TICKS:=[0,18,24,28,32,36,40,49,62]
var play:Node3D
var vista:SubViewport
var proof:SubViewport
var eyes:Camera3D
var still:SubViewport
var still_cam:Camera3D
var full_flags:=0
var lowest_full:=1.
const PETAL_LAYER:=1<<18
var records:=[]
var failed:=0
var worst:=1.
var counts:=0
var control:=false

func _marker(node:Node3D)->void:
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color.MAGENTA
	for mesh:MeshInstance3D in load("res://scripts/world/props.gd").meshes(node):
		mesh.material_override=mat

func _sample(angle:int,mode:int,tick:int)->void:
	for lens:Camera3D in [eyes,still_cam]:
		lens.global_transform=play.camera.global_transform
		lens.h_offset=play.camera.h_offset
		lens.v_offset=play.camera.v_offset
		lens.fov=play.camera.fov
	await process_frame
	await RenderingServer.frame_post_draw
	var ref:=proof.get_texture().get_image()
	var full:=vista.get_texture().get_image()
	var view:=still.get_texture().get_image()
	var box:=ref.get_used_rect()
	var expected:=0
	var visible:=0
	var complete:=0
	for y in range(box.position.y,box.end.y):
		for x in range(box.position.x,box.end.x):
			var col:=ref.get_pixel(x,y)
			if col.a<.98 or col.r<.51 or col.b<.51 or col.g>.26:continue
			expected+=1
			var actual:=view.get_pixel(x,y)
			if actual.r>.51 and actual.b>.51 and actual.g<.26:visible+=1
			var decorated:=full.get_pixel(x,y)
			if decorated.r>.51 and decorated.b>.51 and decorated.g<.26:complete+=1
	var ratio:=float(visible)/maxi(1,expected)
	if expected<48 and errors==0:check(false,"empty reference")
	var decorated_ratio:=float(complete)/maxi(1,expected)
	if decorated_ratio<.995:full_flags+=1
	lowest_full=minf(lowest_full,decorated_ratio)
	var valid:=expected>=48 and ratio>=.995
	if not valid:
		failed+=1
		if failed<=8:
			print("BLOCKED bearing=",angle," mode=",mode," tick=",tick," seen=",visible," reference=",expected)
			view.save_png(out.path_join("blocked-%02d.png"%failed))
			ref.save_png(out.path_join("reference-%02d.png"%failed))
	if tick==32 and angle%3==0:
		full.save_png(out.path_join("view-%d-%02d.png"%[mode,angle]))
	worst=minf(worst,ratio)
	counts+=expected
	records.append([angle,mode,tick,expected,visible,complete])

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	control=args.has("control")
	game=root.get_node("Game")
	load("res://scripts/state/save_game.gd").enabled=false
	game._apply_checkpoint(game.CHECKPOINTS.pallet)
	seed(857)
	game.party[0]=load("res://scripts/stats/mon.gd").create("Pikachu",19)
	vista=SubViewport.new()
	vista.size=SIZE
	vista.world_3d=World3D.new()
	vista.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(vista)
	play=load("res://scripts/coast/garden_play.gd").new()
	vista.add_child(play)
	play.setup(0)
	play.set_process(false)
	play.camera.attributes=null
	play._sun.shadow_enabled=false
	play._env.adjustment_enabled=false
	play._env.tonemap_exposure=1.
	play._env.glow_enabled=false
	check(play.ready_for_play,"actor ready")
	if not play.ready_for_play:
		quit(1)
		return
	var shade:=play.rig.get_node_or_null("ContactShadow") as Node3D
	if shade:shade.hide()
	_marker(play.rig)
	_marker(play.orb)
	# Share the same animated world. Assign only the petal emitter a private
	# render layer so that its contribution can be counted independently.
	var clouds:=0
	for child in play.get_children():
		if child is MultiMeshInstance3D and child.material_override==play._petals:
			child.layers=PETAL_LAYER
			clouds+=1
	check(clouds==1,"petal emitter")
	still=SubViewport.new()
	still.size=SIZE
	still.world_3d=vista.world_3d
	still.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(still)
	still_cam=play.camera.duplicate() as Camera3D
	still_cam.cull_mask=play.camera.cull_mask & ~PETAL_LAYER
	still.add_child(still_cam)
	still_cam.make_current()
	proof=SubViewport.new()
	proof.size=SIZE
	proof.world_3d=vista.world_3d
	proof.transparent_bg=true
	proof.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(proof)
	eyes=play.camera.duplicate() as Camera3D
	eyes.cull_mask=play.HERO_MASK
	proof.add_child(eyes)
	eyes.make_current()
	await process_frame
	var choices:=[[.207,1.],[-.047,1.25],[.207,1.25],[.568,1.25],[1.201,1.25],[.207,.82]]
	var n:=24
	for mode in (1 if args.has("quick") else choices.size()):
		for angle in n:
			play.yaw=angle*TAU/n
			play.pose_mode(false)
			play.tosses=0
			play.pitch=choices[mode][0]
			play.zoom=choices[mode][1]
			play._orbit(2.)
			await _sample(angle,mode,0)
			play.launch(play.auto_aim())
			for tick in range(1,63):
				play._movement(1./24.)
				play._orbit(1./24.)
				if tick in TICKS:await _sample(angle,mode,tick)
		print("GARDEN_SWEEP mode=",mode," views=",records.size()," blocked=",failed," min=",worst)
	var log_file:=FileAccess.open(out.path_join("sweep.json"),FileAccess.WRITE)
	log_file.store_string(JSON.stringify({"rows":records,"views":records.size(),"reference":counts,"blocked":failed,"min":worst,"control":control,"full_flags":full_flags,"full_min":lowest_full,"settings":choices,"bearings":n})+"\n")
	log_file.close()
	proof.queue_free()
	still.queue_free()
	vista.queue_free()
	for i in 3:await process_frame
	print("GARDEN_ORBIT views=",records.size()," blocked=",failed," reference=",counts," min=",worst," control=",control," full_flags=",full_flags," full_min=",lowest_full)
	check(failed>0 and failed<records.size() if control else failed==0,"scenery coverage")
	quit(1 if errors else 0)
