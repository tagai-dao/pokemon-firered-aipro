extends "interior_rooms.gd"
## Room coverage independent of checkpoint locations. Use a scratch HOME.
## The main game batches eligible walls just after adding the room to its parent.

var totals := {"rooms":0,"fitted":0,"custom":0,"instances":0,"pieces":0,"stone":0,"grouped":0,"chunks":0,"roofs":0,"stacks":0,"masks":0,"tiles":0}
var modules := {}
var records := []

func _assert(ok: bool, path: String, reason: String) -> void:
	if not ok:
		printerr("CHECK FAILED ",path," ",reason)
		_failed += 1

func _run() -> void:
	ProjectSettings.set_setting("aipro/league_online_enabled",false)
	var world := Node3D.new()
	root.add_child(world)
	root.get_node("Game").flags["daily_profile"] = true
	var rock = load("res://scripts/coast/stone_pass.gd")
	for path in _scan("res://scenes/interiors"):
		var packed := load(path) as PackedScene
		var scene := packed.instantiate() if packed else null
		_assert(scene!=null,path,"failed to load")
		if not scene: continue
		world.add_child(scene)
		await process_frame
		_count += 1
		var room := scene.get_node_or_null("Room")
		if room and room.get_script() and room.get_script().resource_path=="res://scripts/room.gd":
			var info := {"name":str(scene.name),"path":path,"pieces":{},"reason":""}
			totals.rooms += 1
			if room.layout_quarter_turns: info.reason="rotated"
			elif room.sea_outside: info.reason="deck"
			elif scene.name==&"LeagueArena": info.reason="arena"
			var feature := room.get_node_or_null("_Generated/Threshold")
			_assert((feature!=null)==info.reason.is_empty(),path,"threshold coverage")
			if feature:
				totals.fitted += 1
				_assert(feature.find_children("*","CollisionObject3D",true,false).is_empty(),path,"collision added")
				_assert(feature.has_node("Forecourt"),path,"missing apron")
				_assert(not room.has_node("_Generated/CaveBridge") or feature.has_node("Underpass"),path,"missing cave exit")
				for part in feature.get_children():
					var n := 1
					if part is MultiMeshInstance3D:
						_assert(part.multimesh!=null and part.multimesh.mesh!=null,path,"mesh")
						n=part.multimesh.instance_count
						for i in n:
							var t: Transform3D=part.multimesh.get_instance_transform(i)
							_assert(t.is_finite() and absf(t.basis.determinant())>.0001,path,"invalid transform "+str(part.name))
					_assert(n>0 and part.material_override!=null and part.visible,path,str(part.name))
					info.pieces[str(part.name)]=n
					modules[str(part.name)]=modules.get(str(part.name),0)+n
					totals.instances+=n
					totals.pieces+=1
			else: totals.custom += 1
			var count := scene.find_children("*","CollisionObject3D",true,false).size()
			rock.install(scene,path)
			rock.install(scene,path)
			_assert(count==scene.find_children("*","CollisionObject3D",true,false).size(),path,"collision changed")
			var props := scene.get_node_or_null("Props")
			if props and props.has_meta("cavern_batches"):
				info.rock=props.get_meta("cavern_batches")
				for key in info.rock: totals[key]+=info.rock[key]
				_assert(info.rock.chunks==props.find_children("StoneCourse*","MeshInstance3D",false,false).size(),path,"duplicate course")
				var expect := 0
				var cards := 0
				for prop in props.get_children():
					if str(prop.get("model")).ends_with("/void"):expect+=1
					if str(prop.get("model")).get_file() in ["rock_card","rock_card_small"]:cards+=1
				if cards>0:
					var stacks:=props.get_node_or_null("MineralClusters") as MultiMeshInstance3D
					_assert(stacks!=null and stacks.multimesh.instance_count==cards,path,"mineral clusters")
					if stacks:
						info.stacks=stacks.multimesh.instance_count
						totals.stacks+=info.stacks
				if expect>0:
					_assert(props.has_meta("outcrop") and props.has_node("Outcrop"),path,"empty roof")
					if props.has_meta("outcrop"):
						info.roof=props.get_meta("outcrop")
						_assert(info.roof.masks==expect and info.roof.tiles>0,path,"roof masks")
						_assert(props.get_node("Outcrop").mesh.surface_get_array_index_len(0)==info.roof.tiles*12,path,"roof indices")
						totals.roofs+=1
						totals.masks+=info.roof.masks
						totals.tiles+=info.roof.tiles
			print("ROOM ",JSON.stringify(info))
			records.append(info)
		# Flush deferred shader updates before disposing an entire room. In a
		# headless scan there is no automatic draw between these two events.
		if DisplayServer.get_name()=="headless":
			RenderingServer.force_draw(false)
		scene.queue_free()
		await process_frame
	_assert(totals.fitted>0 and totals.grouped>totals.chunks and modules.size()>=11,"summary","missing module")
	_assert(totals.stacks>=49,"summary","incomplete stacks")
	_assert(totals.masks>=247 and totals.roofs>=12,"summary","incomplete outcrops")
	print("SHELLS ",JSON.stringify(totals)," ",JSON.stringify(modules))
	print("LOADED ",_count," failures=",_failed)
	quit(1 if _failed>0 else 0)
