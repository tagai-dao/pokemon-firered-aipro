extends "live_activities.gd"
## A streamed room can exit before the inventory viewport has rendered,
## after its first process tick or between the two collision sync ticks.
const PLACE:="res://scenes/interiors/fuchsia_interiors.tscn"
var marts:=0

func _watch(node:Node)->void:
	if node.name=="MartStock":marts+=1

func _run()->void:
	_boot()
	node_added.connect(_watch)
	await motion.go_to(PLACE,"fc_safari_in",true,.06)
	_time(14)
	var rooms:Node=current_scene
	check(rooms._holding=="FuchsiaSafariEntrance" and marts==0,"no transient shop at origin")
	print("ENTRY holding=",rooms._holding," stock=",marts)
	for stage in 3:
		var visit:Node=rooms.ensure_room("PokeMart")
		var stock:Node=visit.get_node("MartStock")
		if stage>0:await process_frame
		if stage>1:await physics_frame
		var freed:WeakRef=weakref(stock)
		rooms._free_room("PokeMart")
		await process_frame
		await process_frame
		check(freed.get_ref()==null,"released shop "+str(stage))
		check(not rooms.built.has("PokeMart"),"discarded arrival "+str(stage))
		print("REMOVED stage ",stage," disposed=",freed.get_ref()==null)
	for index in 2:
		await motion.go_to(PLACE,"fc_mart_in",true,.07)
		rooms=current_scene
		for tick in 8:await physics_frame
		var shop:Node=rooms.built["PokeMart"]
		var stock:Node=shop.get_node("MartStock")
		var count:int=stock.get_meta("stock_count",-1)
		var sprites:=stock.find_children("*","Sprite3D",false,false)
		print("STOCK ",index," icons=",count," sprites=",sprites.size())
		check(count>0 and count==sprites.size(),"stock fully rebuilt")
		if DisplayServer.get_name()!="headless":await shot("shelves-"+str(index),.46)
		await motion.go_to(PLACE,"fc_safari_back_in",true,.07)
		check(current_scene._holding=="FuchsiaSafariEntrance" and not current_scene.built.has("PokeMart"),"back gate")
	check(marts==5,"only requested stores")
	node_added.disconnect(_watch)
	print("SHOP_RETURN visits=",marts," failures=",errors)
	await _end()
