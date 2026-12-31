extends "metro.gd"
## Compare the tile and stone branches on identical geometry. The CPU and
## presentation time recorded here include all rendering in the scene.
const LOOKS:={
	"pewter":[[Vector3(-15.28,1.075,-440.26),17.,-13.],[Vector3(-15.28,1.075,-440.26),-30.,17.]],
	"viridian":[[Vector3(10.25,.04,-133.2),0.,-4.],[Vector3(9.25,.04,-134.31),-21.,18.]],
	"saffron_city":[[Vector3(490.81,.05,-280.96),-33.,-8.],[Vector3(489.44,.05,-280.15),-24.,18.]],
	"vermilion":[[Vector3(458.5,.06,-67.3),180.,-15.],[Vector3(458.5,.06,-67.3),144.,17.]],
	"celadon_city":[[Vector3(301.,.04,-281.),4.,6.],[Vector3(301.,.04,-281.),-27.,19.]],
}

func _run()->void:
	args=OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	TranslationServer.set_locale("zh_CN")
	game=root.get_node("Game")
	clock_node=root.get_node("Clock")
	load("res://scripts/state/save_game.gd").enabled=false
	var dbg:=root.get_node("Debug")
	dbg.no_trainers=true
	dbg.no_encounters=true
	dbg.fps_on=false
	seed(1703)
	var keep:=load("res://scenes/world/overworld.tscn")
	var tested:={}
	for checkpoint:String in LOOKS:
		if not args.has("all") and not args.has(checkpoint):continue
		await game.start_checkpoint(checkpoint)
		player=game.get_player()
		rig=game.get_camera_rig()
		_time(true)
		await create_timer(1.52).timeout
		var materials:={}
		var patch:Node=get_first_node_in_group("zone_streamer").loaded[TOWNS[checkpoint]]
		var merged:=0
		var pieces:=0
		var area:=0.
		for item:MeshInstance3D in patch.find_children("*","MeshInstance3D",true,false):
			if item.has_meta("paving_rects"):
				merged+=1
				var count:int=item.get_meta("paving_rects")
				pieces+=count
				var arrays:=item.mesh.surface_get_arrays(0)
				var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
				var tris:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
				check(verts.size()==4*count and tris.size()==6*count,"vertices")
				for t in range(0,tris.size(),3):
					var a:=verts[tris[t]]
					var b:=verts[tris[t+1]]
					var c:=verts[tris[t+2]]
					area+=(c-a).cross(b-a).y*.5
			var mat:=item.get_active_material(0) as ShaderMaterial if item.mesh and item.mesh.get_surface_count()>0 else null
			if not mat or not mat.shader or not mat.shader.resource_path.ends_with("/paving.gdshader"):continue
			var factor:float=mat.get_shader_parameter("stone_scale")
			if factor>.0:
				var tex:Texture2D=mat.get_shader_parameter("stone_map")
				check(tex and tex.get_width()==512,"map")
				materials[mat]=factor
				tested[tex.resource_path.get_file()]=true
		check(not materials.is_empty(),checkpoint+" paving")
		var data:Dictionary=patch.get_node("World").data
		var expected:=0
		var surface:=.0
		for e in load("res://scripts/world/terrain/path_mask.gd").paving_surfaces(data):
			if e.tex in ["asphalt","herringbone","slabs","flagstone"] and e.round_radius==0:
				expected+=1
				surface+=e.bounds.get_area()
		for f in data.get("floor",[]):
			if f.get("tex","slabs") in ["asphalt","herringbone","slabs","flagstone"] and f.get("soft",0.)<=0.:
				expected+=1
				surface+=float(f.rect[2])*float(f.rect[3])
		check(expected==pieces and absf(surface-area)<.002*surface,"coverage")
		print("STONE_AREA ",checkpoint," rects=",pieces," patches=",merged," area=",area," original=",surface)
		print("PAVING ",checkpoint," materials=",materials.size()," layers=",tested.keys())
		for j in 2:
			var shot:Array=LOOKS[checkpoint][j]
			player.global_position=shot[0]
			player.reset_physics_interpolation()
			player.row=0
			rig._user_yaw=shot[1]
			rig._user_pitch=shot[2]
			rig.snap()
			await create_timer(1.18).timeout
			var label:=checkpoint+str(j)
			var repeats:=2 if args.has("profile") else 1
			for r in repeats:
				for active in ([false,true] if r==0 else [true,false]):
					for mat:ShaderMaterial in materials:mat.set_shader_parameter("stone_scale",materials[mat] if active else 0.)
					for f in 5:await process_frame
					var times:=[]
					for n in (20 if args.has("profile") else 3):
						var start:=Time.get_ticks_usec()
						await process_frame
						times.append((Time.get_ticks_usec()-start)*.001)
					times.sort()
					var stem:=("new_" if active else "old_")+label
					if r==0:
						await RenderingServer.frame_post_draw
						var img:=root.get_texture().get_image()
						check(img.save_png(out.path_join(stem+".png"))==OK,"save "+stem)
					print("QUARRY ",stem," ms=",times[floori(times.size()*.5)]," calls=",int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))," vertices=",int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
			for mat:ShaderMaterial in materials:mat.set_shader_parameter("stone_scale",materials[mat])
	if args.has("all"):check(tested.size()==4,"every stone")
	keep=null
	var audio:=root.get_node("Audio")
	audio.stop_music(.1)
	audio.set_ambience("",.1)
	await create_timer(.52).timeout
	print("COAST_QUARRY_DONE failures=",errors)
	await preload("compact.gd").settle(self)
	quit(errors)
