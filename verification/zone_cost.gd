extends RefCounted
## Stop movement briefly and measure the visible passes for one group at a
## time. Does not guess at draw calls from the number of nodes in a scene.
var tree:SceneTree
var viewport:Viewport
var station:String

func counters()->Vector2i:
	return Vector2i(
		viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
	)

func run(scene:SceneTree,name:String)->void:
	tree=scene
	viewport=scene.root
	station=name
	var loader:=tree.get_first_node_in_group("zone_streamer")
	var old:=tree.paused
	tree.paused=true
	await RenderingServer.frame_post_draw
	print("COST_TOTAL ",station," ",counters())
	for key in loader.loaded.keys():
		var zone:Node3D=loader.loaded[key]
		if not is_instance_valid(zone) or not zone.is_visible_in_tree():continue
		var size:=await isolate(zone)
		print("COST_ZONE ",station," ",key," ",size," decorated=",zone.is_decorated)
		if size.x < 46 and size.y<95000:continue
		var root:=zone.get_node_or_null("World/_Generated") as Node3D
		if not root:continue
		for item in root.get_children():
			if not is_instance_valid(item) or not item is Node3D or not item.is_visible_in_tree():continue
			if item.get_child_count()==0:continue
			var part:=await isolate(item)
			if OS.get_cmdline_user_args().has("props") and item.name=="Props" and part.x>=150:
				await samples(item,key)
			if part.x>20 or part.y>30000:
				print("COST_PART ",station," ",key," ",item.name," ",part," ",item.get_child_count())
	tree.paused=old

func isolate(group:Node3D)->Vector2i:
	var before:=counters()
	group.hide()
	await RenderingServer.frame_post_draw
	var delta:=before-counters()
	group.show()
	await RenderingServer.frame_post_draw
	return delta

func samples(group:Node3D,key:String)->void:
	var packets:={}
	var low:={}
	var high:={}
	var lens:=viewport.get_camera_3d().global_position
	for part in group.get_children():
		if not part is Node3D or not part.is_visible_in_tree():continue
		var label:String=part.get_class()
		if not part.scene_file_path.is_empty():label=part.scene_file_path.get_file()
		if not packets.has(label):packets[label]=[]
		packets[label].append(part)
		var d:float=part.global_position.distance_to(lens)
		low[label]=minf(d,low.get(label,999999.))
		high[label]=maxf(d,high.get(label,.0))
	for label:String in packets:
		if packets[label].size()<2:continue
		var before:=counters()
		for part in packets[label]:part.visible=false
		await RenderingServer.frame_post_draw
		var delta:=before-counters()
		for part in packets[label]:part.visible=true
		await RenderingServer.frame_post_draw
		if delta.x>10:print("COST_OBJECT ",key," ",label," ",delta," ",packets[label].size()," range ",int(low[label])," to ",int(high[label]))
