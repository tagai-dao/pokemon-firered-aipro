extends "book.gd"
## Render the actual perspective camera with a transparent environment.
## Check a full turn and a return trip. No copy of a field asset is exported.
var args:PackedStringArray
var court:Node3D
var room:SubViewport
var report:={}
var physical:=0
var bad:=0
var poses:=0
var montage:Image
var largest:=.0
var tiniest:=1.
var index:=0
const VIEW:=Vector2i(384,216)
const THUMB:=Vector2i(212,119)
const COUNT:=20

func _run()->void:
	args=OS.get_cmdline_user_args()
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	game=root.get_node("Game")
	load("res://scripts/state/save_game.gd").enabled=false
	game._apply_checkpoint(game.CHECKPOINTS.pallet)
	TranslationServer.set_locale("zh_CN")
	seed(857)
	var dex=load("res://scripts/dex.gd")
	var species:={}
	for k in dex.all_species():
		var no:=int(dex.species(k).get("dex_no",0))
		if no>=1 and no<=151:species[no]=k
	room=SubViewport.new()
	room.transparent_bg=true
	room.size=VIEW
	room.own_world_3d=true
	room.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(room)
	court=load("res://scripts/coast/garden_play.gd").new()
	room.add_child(court)
	court.setup(0)
	court.set_process(false)
	court.measure=args.has("measure")
	court.camera.attributes=null
	court._env.background_mode=Environment.BG_COLOR
	court._env.background_color=Color.TRANSPARENT
	court._sun.shadow_enabled=false
	for child in court.get_children():
		if child is Node3D and not child is Light3D and not child is Camera3D:child.hide()
	var factory=load("res://scripts/stats/mon.gd")
	var steps:=8 if not args.has("fine") else 16
	var repeats:=4 if args.has("measure") else (2 if args.has("both") else 1)
	for id in range(1,152):
		if not args.has("all") and not args.has(str(id)):continue
		if not species.has(id):
			check(false,"index %d"%id)
			continue
		var sp:String=species[id]
		game.party[0]=factory.create(sp,24)
		court.home()
		court.select(0)
		if not court.ready_for_play:
			check(false,"show %d"%id)
			continue
		court.pose_mode(true)
		court.rig.expression.change(0)
		var shade:=court.rig.get_node_or_null("ContactShadow") as Node3D
		if shade:shade.hide()
		if index%COUNT==0:
			montage=Image.create(THUMB.x*4,THUMB.y*5,false,Image.FORMAT_RGBA8)
			montage.fill(Color("4a6f7a"))
		var sizes:=[]
		var clipped:=0
		for k in steps*repeats:
			if args.has("measure") and k==steps*2:court.rig.expression.change(3)
			if args.has("both") and k==steps:
				court.pose_mode(false)
				court.orb.hide()
				court.floor_shadow.hide()
			court.yaw=(k%steps)*TAU/steps
			court._orbit(2.33)
			court._movement(1./24.)
			await process_frame
			await RenderingServer.frame_post_draw
			var shot:=room.get_texture().get_image()
			shot.convert(Image.FORMAT_RGBA8)
			if args.has("inspect") and id==6 and k<16:
				shot.save_png(out.path_join("pose-%02d.png"%k))
			var box:=shot.get_used_rect()
			var cover:=float(box.size.y)/VIEW.y
			tiniest=minf(tiniest,cover)
			largest=maxf(largest,cover)
			if box.size.x<7 or box.size.y<7 or box.position.x<1 or box.position.y<1 or box.end.x>VIEW.x-1 or box.end.y>VIEW.y-1:
				clipped+=1
				print("CLIP ",id," ",k," rect=",box)
			sizes.append([box.position.x,box.position.y,box.size.x,box.size.y])
			if k==0:
				var corner:=Vector2i(index%4,index%COUNT/4)*THUMB
				shot.resize(THUMB.x,THUMB.y,Image.INTERPOLATE_LANCZOS)
				if index%2==0:montage.fill_rect(Rect2i(corner,THUMB),Color("355160"))
				montage.blend_rect(shot,Rect2i(Vector2i.ZERO,THUMB),corner)
			poses+=1
		if clipped:bad+=clipped
		court.home()
		court.pose_mode(false)
		var prev:int=court.score
		court.launch(court.auto_aim())
		for j in 153:
			court._movement(1./29.)
			court._orbit(1./29.)
			if court.state==court.State.READY:break
		if court.score!=prev+1 or court.state!=court.State.READY:
			check(false,"chase "+str(id))
		else:physical+=1
		report[sp]={"id":id,"count":steps,"boxes":sizes,"edge_hits":clipped,"scale":court.actor.scale.x,"height":court._altitude,"extent":court._extent}
		index+=1
		if index%COUNT==0:
			print("SERIES ",index," poses=",poses," clips=",bad)
			montage.save_png(out.path_join("check%03d.png"%index))
	if index%COUNT:montage.save_png(out.path_join("check%03d.png"%index))
	var journal:=FileAccess.open(out.path_join("report.json"),FileAccess.WRITE)
	journal.store_string(JSON.stringify(report,"\t")+"\n")
	journal.close()
	room.queue_free()
	for i in 3:await process_frame
	if args.has("all"):check(physical==151,"151 retrievals")
	print("COAST_COURT_LENS_DONE failures=",errors," views=",poses," clipped=",bad," returns=",physical," height=",tiniest," / ",largest)
	quit(1 if errors or bad else 0)
