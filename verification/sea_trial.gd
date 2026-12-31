extends SceneTree
## Direct shots of the track without affecting the player's position or save.
var out := ""
var scene: Node3D
var driver: Node3D
var route: RefCounted
const R := preload("res://scripts/coast/regatta.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.get_node("Debug").auto_test_party=false
	root.get_node("Debug").fps_on=false
	TranslationServer.set_locale("zh_CN")
	var set_script := load("res://scripts/coast/regatta_scenery.gd") as GDScript
	var rider_script := load("res://scripts/coast/regatta_rider.gd") as GDScript
	if not set_script or not rider_script or not set_script.can_instantiate() or not rider_script.can_instantiate():
		quit(1)
		return
	scene = set_script.new()
	root.add_child(scene)
	current_scene=scene
	route = R.new(0)
	var start := Time.get_ticks_msec()
	scene.build(route)
	driver = rider_script.new()
	scene.add_child(driver)
	driver.build(scene,route)
	print("COAST_TRACK_BUILT ",Time.get_ticks_msec()-start)
	var shots: Dictionary={
		"start":[0,0,0,1.],"road":[41,0,0,0.],"blossom":[226,1,0,0.],
		"drop":[352,2,0,0.],"leap":[402,2,0,0.],"surf":[458,2,0,0.],
		"bridge":[663,2,2,0.],"kite":[933,2,2,0.],"soar":[1006,2,1,0.],
		"evening":[1195,2,1,0.],"goal":[1294,2,0,0.]}
	for key in shots:
		if args.size()>1 and not args.has(key):continue
		var row: Array=shots[key]
		route.distance=row[0]
		route.stage=R.section(row[0])
		route.speed=30. if row[0]!=0 else .0
		route.form=row[1]
		route.team=row[2]
		route.turbo=1. if key in ["soar","blossom"] else 0.
		for j in 17:
			var t:float=row[0]*.031+j/24.
			driver.pose(route,t,1./15.,row[3])
			scene.update_view(route,t,1./15.)
			await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.save_png(out+"/"+key+".png")
		print("COAST_TRACK ",key," calls ",root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
	quit()
