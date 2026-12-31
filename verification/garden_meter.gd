extends "garden_court.gd"

func _run()->void:
	args=OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	game=root.get_node("Game")
	load("res://scripts/state/save_game.gd").enabled=false
	TranslationServer.set_locale("zh_CN")
	game._apply_checkpoint(game.CHECKPOINTS.pallet)
	load("res://scripts/coast/itinerary.gd").prepare_party()
	viewport=SubViewport.new()
	viewport.own_world_3d=true
	viewport.msaa_3d=Viewport.MSAA_2X
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	viewport.size=Vector2i(1088,612)
	root.add_child(viewport)
	court=load("res://scripts/coast/garden_play.gd").new()
	viewport.add_child(court)
	court.setup(3)
	court.rig.expression.change(0)
	var e:Environment=court._env
	for k in 5:await process_frame
	for k in 3:
		court.change_period(k)
		court._light(10.)
		var ambient:float=e.ambient_light_energy
		var edge:float=court._edge.light_energy
		var sun:float=court._sun.light_energy
		var fill:float=court._front.light_energy
		for i in 8:
			e.tonemap_mode=[3,0,2,3,3,0,3,0][i]
			e.ambient_light_energy=ambient*[1.,.52,.54,.586,.362,.486,.434,.57][i]
			e.tonemap_exposure=[.983,.84,.972,.86,.804,.824,.82,.914][i]
			e.adjustment_enabled=i>1
			e.adjustment_saturation=1.239 if i!=6 else 1.347
			e.adjustment_contrast=1.133 if i!=6 else 1.203
			court._edge.light_energy=edge*(.72 if i>2 else 1.)
			court._sun.light_energy=sun*(.871 if i>2 else 1.)
			court._front.light_energy=fill*(.814 if i>2 else 1.)
			for t in 3:await process_frame
			await image("grade%d_%d"%[k,i])
	for j in 3:
		court.rig.expression.change(3)
		court.pitch=[.121,-.04,.385][j]
		court._distance=2.08
		court.zoom=.65
		court.portrait=true
		for p in 4:await process_frame
		await image("glance%d"%j)
	print("COAST_METER_DONE failures=", errors)
	quit(1 if errors else 0)
