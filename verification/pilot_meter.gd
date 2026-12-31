extends "pilot.gd"
## Compare exposure on the same white sail without advancing the mission.
func _run()->void:
	args=OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	game=root.get_node("Game")
	tour=load("res://scripts/coast/itinerary.gd")
	save=load("res://scripts/state/save_game.gd")
	save.enabled=false
	TranslationServer.set_locale("zh_CN")
	var debug:=root.get_node("Debug")
	debug.no_encounters=true
	debug.no_trainers=true
	debug.fps_on=false
	seed(1993)
	game._apply_checkpoint(game.CHECKPOINTS.pallet)
	tour.prepare_party()
	await root.get_node("Transitions").go_to(tour.WORLD,"vm_north",true,.178)
	await tour.stage(8,0)
	visitor=game.get_player()
	visitor.global_position=Vector3(458.5,.026,-55.466)
	visitor.velocity=Vector3.ZERO
	root.get_node("Transitions").reset_interp(visitor)
	game.get_camera_rig().snap()
	await create_timer(1.44).timeout
	shipyard=get_first_node_in_group("coast_station")
	beam=get_first_node_in_group("harbour_light")
	base=root.get_camera_3d()
	await board()
	if not dial:
		await done()
		return
	dial._search()
	await process_frame
	await capture("field")
	dial.position_on_sea=dial._boats[0].position
	dial._steer(.04)
	dial._signal()
	dial._stage=1.515
	dial._process(.01)
	dial.set_process(false)
	var cam:Camera3D=dial._camera
	var light:=current_scene.get_node("Sun") as DirectionalLight3D
	var old_base:float=light.energy_scale
	var sky:Environment=base.environment if base.environment else base.get_world_3d().environment
	print("METER light=",light.light_energy," scale=",old_base," sky=",sky," ambient=",sky.ambient_light_energy," tonemap=",sky.tonemap_mode," exposure=",sky.tonemap_exposure)
	await capture("graded")
	cam.environment=sky
	await capture("sail0")
	for i in 5:
		var attrs:=CameraAttributesPractical.new()
		cam.attributes=attrs
		cam.environment=sky.duplicate()
		match i:
			0:cam.environment.tonemap_exposure=.619
			1:attrs.exposure_multiplier=.576
			2:
				cam.environment.tonemap_mode=Environment.TONE_MAPPER_FILMIC
				cam.environment.tonemap_exposure=.741
				cam.environment.tonemap_white=5.9
			3,4:
				light.energy_scale=old_base*(.643 if i==3 else .425)
				cam.environment.ambient_light_energy*=.81
		await capture("sail"+str(i+1))
		print("METER ",i," energy=",light.light_energy)
	light.energy_scale=old_base
	cam.attributes=null
	cam.environment=base.environment
	dial.set_process(true)
	await done()
