@tool
extends Node3D
## Portal is the origin of the calibrated model. The map still owns the actual
## Area3D, its permissions, the sound, spawn and transition to the interior.
const Props := preload("res://scripts/world/props.gd")
const Districts := preload("res://scripts/coast/districts.gd")
const Arcade := preload("res://scripts/coast/arcade.gd")
const HOUSE := preload("res://shaders/coast_house.gdshader")
const ROOT := "res://assets/coast/"
const MODELS := {"player_house":"qing", "rival_house":"song", "lab":"observatory",
	"pokecenter":"clinic", "pokemart":"teahouse", "trainer_school":"academy",
	"gym":"arena", "museum":"museum"}

var _leaf_w: Node3D
var _leaf_e: Node3D
var _tint: ShaderMaterial
var _trim: ShaderMaterial
var _institute := false
var _paired := false
var _unit := 0
var _plaque := ""
var _rear_gate: Node3D
var _rear_door: Node3D
var _rear_time := 0.
var _rear_w: Node3D
var _rear_e: Node3D
var _rear_foyer: Node3D
var _shop := false
var landmark := ""
var _step := 0.0
var _width := 0.0
var _swing := false
var _joinery := false
var _requires_flag := ""
var _door: Node3D
var _parcel := false
var _town := ""
var _sealed:=false
var _lot := ""
var _address := ""
var _time := 0.0
var _approach := false
# TimeOfDay caps the number of active exterior lights on low settings.
var light: OmniLight3D
var _in_budget := true
var _lobby: OmniLight3D
var _first := true


# Read by the Studio pack planner as well as the actual scene builder.
static func plan(town:String,spec:Dictionary)->Dictionary:
	var parcel := town in Districts.EAST or town in Districts.GUARDED or (town=="pewter_city" and Districts.facades(town,spec)!="")
	var tag := Districts.facades(town,spec) if parcel else String(MODELS.get(spec.id, ""))
	var lot := String(spec.model).get_file()
	var small_home := not parcel and spec.has("door") and lot in ["house_1","house_2","house_3_large"]
	if small_home:
		tag = "qing" if lot == "house_2" else "song"
	return {"tag":tag,"lot":lot,"small_home":small_home,"parcel":parcel}


static func place(pivot: Node3D, anchor: Vector3, spec: Dictionary, town: String, size: Vector2, door: Node3D) -> bool:
	var layout:=plan(town,spec)
	var tag:String=layout.tag
	var parcel:bool=layout.parcel
	var small_home:bool=layout.small_home
	var lot:String=layout.lot
	if tag.is_empty() or not ResourceLoader.exists(ROOT + tag + ".glb") or not FileAccess.file_exists(ROOT+tag+".json"):
		return false
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROOT + tag + ".json"))
	var building := (load(ROOT + tag + ".glb") as PackedScene).instantiate() as Node3D
	var facade = new()
	facade.name = "HighDetailBuilding"
	facade.position = anchor
	facade._parcel = parcel
	facade._town = town
	facade._sealed=spec.has("message") and not spec.has("door")
	facade._lot = lot
	facade._address = String(spec.id)
	if tag.begins_with("row_"):
		facade._unit = int(String(spec.id).get_slice("_",1)) if String(spec.id).begins_with("shop_") else 0
		facade._plaque = String(spec.get("plaque",{}).get("name",""))
	if tag=="watchgate" and door:
		facade._rear_door = door.get_parent().get_node_or_null("Door_"+String(spec.id)+"_back")
		var rear: Node3D = facade._rear_door
		if rear:
			size.y = door.global_position.distance_to(rear.global_position)-.30
		else:
			size.y = absf(anchor.z)*2.
	if tag.begins_with("row_") and spec.has("footprint"):
		size = Vector2(float(spec.footprint[2]),float(spec.footprint[3]))
	facade._door = door
	facade._requires_flag = String(spec.get("door", {}).get("requires_flag", ""))
	if parcel:
		var f: Array = data.footprint
		var width := float(f[1])-float(f[0])
		var scale_x := size.x / width
		if tag=="song":
			scale_x = minf(scale_x,(size.x*.5+.13)/float(f[1]))
		var scale_y := clampf(1.+(scale_x-1.)*.21,.954,1.114)
		if tag in ["pagoda","crane","emporium"]:
			scale_y = clampf(sqrt(scale_x),.886,1.128)
		var clear_height := float(data.opening[3])-float(data.opening[2])
		scale_y = maxf(1.936/clear_height,scale_y)
		facade.scale = Vector3(scale_x,scale_y,size.y/-float(f[2]))
	elif small_home:
		var reverse := String(spec.id).ends_with("_1") and float(spec.get("door_dx",0.)) >= 0.
		facade.scale = Vector3(-.78 if reverse else .78,.96,.77)
	pivot.add_child(facade)
	facade.add_child(building)
	facade._install(building,data,tag,pivot.get_parent())
	return true


func _install(model: Node3D, plan: Dictionary, tag: String, prop: Node3D) -> void:
	_leaf_w = model.find_child("ScreenWest", true, false)
	_leaf_e = model.find_child("ScreenEast", true, false)
	var wall := model.find_child("Court", true, false) as MeshInstance3D
	_width = float(plan.opening[1])
	_swing = tag == "qing"
	_institute = tag == "observatory"
	landmark = tag
	_paired = tag in ["teahouse","arena","academy","museum","loggia","guildhall","pagoda","watchgate","skywatch","ranger","posthouse","dawnmarket","twilightmarket","herbmarket"] or tag.begins_with("row_")
	_shop = tag in ["clinic","teahouse"]
	_step = float(plan.opening[2])
	_trim = ShaderMaterial.new()
	_trim.shader = preload("res://shaders/coast_joinery.gdshader")
	if wall == null or _leaf_w == null or _leaf_e == null:
		push_warning("Missing Blender portal nodes in " + tag)
		set_process(false)
		return
	_tint = ShaderMaterial.new()
	_joinery = plan.get("paint", "") == "joinery"
	if _joinery:
		_tint.shader = Arcade.PAINT
		_tint.set_shader_parameter("cloudbook", preload("res://assets/coast/cloudbook.png"))
		_tint.set_shader_parameter("tile_tint", _roof_tone())
	else:
		_paint_scan(wall, plan, tag)
	for mesh: MeshInstance3D in Props.meshes(model):
		mesh.material_override = _tint
		mesh.lod_bias = 1.3
	_add_kit(tag + "_porch")
	if not _parcel and tag in ["qing","song","observatory","academy","museum","arena"] and is_equal_approx(absf(scale.x), 1.):
		_plantings(tag)
	if tag == "qing" and is_equal_approx(absf(scale.x),1.):
		_add_kit("courier",Vector3(2.32,.013,2.0))
		Props.wall(self, to_global(Vector3(2.32,.43,2.0)), Vector3(1.69,.86,.29))
	if tag == "observatory":
		_add_kit("meridian")
		var nameplate := Label3D.new()
		nameplate.text = "大 木 研 究 所" if TranslationServer.get_locale().begins_with("zh") else "OAK LABORATORY"
		if _town=="cinnabar_island":
			nameplate.text = "红 莲 研 究 所" if TranslationServer.get_locale().begins_with("zh") else "CINNABAR LAB"
		nameplate.position = Vector3(0.,2.56,1.262)
		nameplate.font_size = 64
		nameplate.pixel_size = .00234
		nameplate.outline_size = 0
		nameplate.modulate = Color("#ffe4ae")
		add_child(nameplate)
		prop.set_meta("coast_label",nameplate)
	elif _parcel:
		_identity(prop,plan)
	var foyer := _add_kit("vestibule", Vector3(0.,float(plan.opening[2]),-.06))
	if _parcel and foyer:
		var plot: Array = plan.footprint
		foyer.scale.x = minf(1.,minf(-float(plot[0]),float(plot[1]))/1.68)
		foyer.scale.z = minf(1.,(-float(plot[2])-.24)/2.7)
	if plan.get("gate",false):
		_back_portal(float(plan.footprint[2]))
	var extent := wall.get_aabb()
	var f: Array = plan.footprint
	var rect := AABB(Vector3(float(f[0]), 0., float(f[2])),
			Vector3(float(f[1])-float(f[0]), extent.size.y, -float(f[2])))
	var bounds: AABB = global_transform * rect
	var box := Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z)
	var collision := prop.get_meta("wall_body", null) as StaticBody3D
	if collision:collision.set_meta("coast_cutaway",true)
	if collision and collision.get_child_count() == 1 and not _town in Districts.GUARDED:
		var holder := collision.get_child(0) as CollisionShape3D
		if holder and holder.shape is BoxShape3D:
			holder.shape.size = bounds.size
			collision.global_position = bounds.get_center()
	# Preserve the street entrance and keep the overhanging roof out of collision.
	prop.set_meta("geoms", Props.meshes(self))
	prop.set_meta("rect", box)
	prop.set_meta("height", bounds.size.y)
	prop.set_meta("back_z", bounds.position.z)
	prop.set_meta("wall_bounds", bounds)
	if _town in Districts.GUARDED:prop.set_meta("coast_eave",.348)
	Props.register_fader(prop, box)
	if Engine.is_editor_hint():
		set_process(false)
		return
	light = _bulb(Vector3(-.8 if _swing else 0., 2.32, .64), 3.9)
	_lobby = _bulb(Vector3(0., 1.68, -.77), 2.5)
	add_to_group("night_lights")
	add_to_group("coast_entrances")
	var clock := get_tree().get_first_node_in_group("time_of_day")
	if clock:
		var state: Dictionary = clock.night_mult()
		set_period_mult(state.lamps, state.windows)
	_pose(0.0)


func _roof_tone()->Color:
	if Districts.REGION.has(_town):return Districts.REGION[_town][2]
	return Districts.Wayside.glaze(_address)


func _paint_scan(wall: MeshInstance3D, plan: Dictionary, tag: String) -> void:
	var original := wall.get_active_material(0) as BaseMaterial3D
	_tint.shader = HOUSE
	_tint.set_shader_parameter("ink", original.albedo_texture)
	_tint.set_shader_parameter("detail", original.normal_texture)
	_tint.set_shader_parameter("orm", original.roughness_texture)
	_tint.set_shader_parameter("vaulted", tag == "observatory")
	if _parcel:
		_tint.set_shader_parameter("tile_tint", _roof_tone())
		_tint.set_shader_parameter("tower",tag in ["crane","emporium"])
	_tint.set_shader_parameter("windows", _regions(plan.glass, 4))
	_tint.set_shader_parameter("lanterns", _regions(plan.lights, 2))


static func _regions(data: Array, count: int) -> PackedVector4Array:
	var result := PackedVector4Array()
	result.resize(count)
	for i in mini(count, data.size()):
		var r: Array = data[i]
		result[i] = Vector4(r[0], r[1], r[2], r[3])
	return result


func _identity(prop: Node3D, plan: Dictionary) -> void:
	var desc: Array = Districts.TITLES.get(_lot, [])
	var local_sign:=Districts.Wayside.sign_for(_address,_lot) if _town in Districts.GUARDED else []
	if local_sign.size()==3:
		desc=local_sign
	elif Districts.GATES.has(_address):
		desc = Districts.GATES[_address]
	elif _unit>0 and _unit<Districts.UNITS.size():
		desc = [Districts.UNITS[_unit], _plaque, ["indigo","red","plum","jade"][_unit%4]]
		if plan.has("display"):
			var shelf: Array = plan.display
			var showpiece := _add_kit("exhibit_%02d"%_unit, Vector3(shelf[0],shelf[1],shelf[2]))
			if showpiece:
				var factor := minf(1.37,float(shelf[3])*.84)
				showpiece.scale = Vector3(factor,minf(factor,1.28),.74)
				for part in Props.meshes(showpiece):
					part.visibility_range_end = 19.
					part.visibility_range_end_margin = 3.
	if desc.is_empty():return
	var cn := TranslationServer.get_locale().begins_with("zh")
	var title := String(desc[0 if cn else 1])
	var finish := String(desc[2])
	if _lot=="gym":
		if cn: title = Districts.REGION[_town][0]+" 道 馆"
		finish = Districts.REGION[_town][1]
	var plate := _add_kit("lintel_"+finish)
	if plate:
		# Clear the seam when both leaves open. A horizontal brass bracket
		# carries the sign, even on the most inset shop fronts.
		var mount := float(plan.opening[3])+.211/scale.y
		plate.scale = Vector3(1./scale.x,1./scale.y,1./scale.z)
		plate.position = Vector3(0.,mount-2.264/scale.y,.072/scale.z)
		if landmark=="row_twin":plate.scale.x*=.862
		prop.set_meta("coast_label",Arcade.label_on(plate,title))
	if _lot=="bike_shop":
		var cycle := _add_kit("courier")
		if cycle:
			cycle.position = Vector3(1.375/scale.x,.029,.771/scale.z)
			cycle.rotation.y = -.29
			cycle.scale = Vector3(.84/scale.x,.84/scale.y,.84/scale.z)


func _add_kit(key: String, at := Vector3.ZERO) -> Node3D:
	var path := ROOT + key + ".glb"
	if ResourceLoader.exists(path):
		var part := (load(path) as PackedScene).instantiate() as Node3D
		add_child(part)
		part.position = at
		Props.coat_joinery(part,_trim)
		return part
	return null


func _bulb(at: Vector3, reach: float) -> OmniLight3D:
	var bulb := OmniLight3D.new()
	bulb.position = at
	bulb.light_color = Color("#ffbf7b")
	bulb.light_energy = 0.0
	bulb.omni_range = reach
	bulb.distance_fade_enabled = true
	bulb.distance_fade_begin = 16.0
	bulb.distance_fade_length = 6.0
	add_child(bulb)
	return bulb


func set_period_mult(lamps: float, windows: float) -> void:
	if not _tint:
		return
	_trim.set_shader_parameter("lamps", lamps)
	_tint.set_shader_parameter("windows" if _joinery else "lit", clampf(windows,0.,1.))
	_tint.set_shader_parameter("lamps", clampf(lamps,0.,1.))
	light.light_energy = lamps * 1.35
	light.visible = _in_budget and lamps > .015


func set_budget(enabled: bool) -> void:
	_in_budget = enabled
	light.visible = enabled and light.light_energy > .02


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or not _leaf_w:
		return
	var player := Game.get_player()
	if not is_instance_valid(player):
		return
	if _rear_gate and _rear_door:
		var back := _rear_gate.to_local(player.global_position)
		var can: bool = absf(back.x)<_width+.44 and absf(back.y)<1.15 and back.z>-.17 and back.z*scale.z<1.65 and _rear_door.can_open()
		var amount := 1. if can else 0.
		if amount!=_rear_time or _first:
			_rear_time = amount if _first else move_toward(_rear_time,amount,delta*3.2)
			_fold(_rear_w,_rear_e,smoothstep(0.,1.,_rear_time))
	var p := to_local(player.global_position)
	var threshold := 1.75 if _approach else 1.55
	var unlocked := not _sealed
	if is_instance_valid(_door) and _door.has_method("can_open"):
		unlocked = _door.can_open()
	else:
		for key in _requires_flag.split(",",false):
			unlocked = unlocked and bool(Game.flags.get(key.strip_edges(),false))
	if _parcel:
		threshold /= scale.z
	_approach = unlocked and absf(p.x) < _width + (.56 if _approach else .32) \
			and p.z > -.17 and p.z < threshold and absf(p.y) < 1.22
	var goal := 1.0 if _approach else 0.0
	if _first or _time != goal:
		_time = goal if _first else move_toward(_time, goal, delta * (3.7 if _approach else 2.35))
		_pose(smoothstep(0.,1.,_time))
		_first = false


func _back_portal(z: float) -> void:
	_rear_gate = Node3D.new()
	_rear_gate.name = "ReturnPortal"
	add_child(_rear_gate)
	_rear_gate.transform = Transform3D(Basis(Vector3.UP,PI),Vector3(0.,0.,z))
	_rear_w = _leaf_w.duplicate()
	_rear_e = _leaf_e.duplicate()
	_rear_gate.add_child(_rear_w)
	_rear_gate.add_child(_rear_e)
	if _rear_door:
		_rear_foyer = _add_kit("vestibule")
		_rear_foyer.reparent(_rear_gate,false)
		_rear_foyer.position=Vector3(0.,_step,-.06)
		var plate:=_add_kit("lintel_jade")
		if plate:
			plate.reparent(_rear_gate,false)
			plate.position.y=.63
			var back_name:Array=Districts.Wayside.GATES.get(_address,["浅 红 市","FUCHSIA CITY"])
			Arcade.label_on(plate,back_name[0 if TranslationServer.get_locale().begins_with("zh") else 1])


func _fold(west: Node3D, east: Node3D, amount: float) -> void:
	var hinge := Vector3(-_width, 0., 0.)
	var spin := Basis(Vector3.UP, amount * 1.48)
	west.transform = Transform3D(spin, hinge - spin * hinge)
	east.transform = Transform3D(spin.inverse(), spin.inverse()*hinge-hinge)


func _pose(amount: float) -> void:
	if _paired:
		_fold(_leaf_w,_leaf_e,amount)
	elif _swing:
		var hinge := Vector3(-_width, 0., 0.)
		var spin := Basis(Vector3.UP, amount * 1.48)
		_leaf_w.transform = Transform3D(spin, hinge - spin * hinge)
		_leaf_e.transform = _leaf_w.transform
	else:
		_leaf_w.position = Vector3(-_width * .945, 0., .105) * amount
		_leaf_e.position = Vector3( _width * .945, 0., .105) * amount
	_lobby.light_energy = amount * 1.22
	_lobby.visible = amount > .02

## Keep full petal geometry only for flowers within a few metres of the lens.
## The low mesh has its own UV projection baked in Blender for the middle distance.
static var _flower_meshes: Array[Mesh] = []

func _plantings(tag: String) -> void:
	if _flower_meshes.is_empty():
		for key in ["ajisai_near", "ajisai"]:
			var src := ROOT + String(key) + ".glb"
			if not ResourceLoader.exists(src):
				_flower_meshes.clear()
				return
			var scene := (load(src) as PackedScene).instantiate()
			var first := Props.meshes(scene).front() as MeshInstance3D
			var part := first.mesh.duplicate() as Mesh
			var color := (first.get_active_material(0) as BaseMaterial3D).albedo_texture
			var bush := ShaderMaterial.new()
			bush.shader = preload("res://shaders/coast_bloom.gdshader")
			bush.set_shader_parameter("petals", color)
			part.surface_set_material(0,bush)
			_flower_meshes.append(part)
			scene.free()
	var positions := {
		"museum":[[-4.24,.52,1.1],[-3.34,.66,.91],[4.18,.54,1.04],[3.34,.71,.92]],
		"academy":[[-2.05,.42,.84],[-2.68,.67,1.01],[1.83,.49,.93],[2.50,.68,.98]],
		"arena":[[-2.28,.54,.75],[2.29,.49,.83]],
		"qing":[[-1.07,.49,.79],[1.35,.93,.89],[2.11,.96,1.03],[3.04,.97,.81],[3.73,.65,1.13]],
		"song":[[-1.45,.63,.9],[-2.04,.45,.96],[2.17,1.,.86],[2.97,.95,.99],[3.61,.53,1.03]],
		"observatory":[[-2.09,.68,1.07],[-2.84,.77,1.2],[-3.42,.31,1.],[-3.78,-.44,.88],
			[1.96,.77,.9],[2.62,.53,1.11],[3.24,.88,1.25],[3.61,.16,.9],[3.69,-.72,1.2]]
	}
	# The full flower mesh has almost five times as many triangles.
	# Keep it for close shots on Web and use the existing baked variant
	# at normal walking distance. Both levels need the same switch point.
	var close := 4.5 if OS.has_feature("web") else 6.45
	var bounds := _flower_meshes[0].get_aabb().merge(_flower_meshes[1].get_aabb())
	for placement in positions[tag]:
		var x := float(placement[0])
		var scale_factor := float(placement[2])
		for i in 2:
			var m := MeshInstance3D.new()
			m.mesh = _flower_meshes[i]
			m.position = Vector3(x,-.03,float(placement[1]))
			m.rotation.y = x * 4.71
			m.scale = Vector3(scale_factor,scale_factor*(.95+.16*sin(x*5.81)),scale_factor)
			if OS.has_feature("web"):
				m.custom_aabb = bounds
			m.visibility_range_begin = 0. if i == 0 else close
			m.visibility_range_end = close if i == 0 else 35.
			m.extra_cull_margin = .09
			m.name = "Hydrangea" if i == 0 else "HydrangeaMid"
			add_child(m)

## Visual steps keep the original level floor for the player controller and the
## authored door Area3D. The final sill heights come from architecture.py.
func tread(at: Vector3) -> float:
	var p := to_local(at)
	if p.z < 0. or p.z > 1.47 or absf(p.y) > .35:
		return 0.
	if _parcel and not _institute:
		var radius := maxf(_width+.13,.64/scale.x)
		var rise := clampf(global_position.y+_step*scale.y-at.y,.0,.38)
		return rise*(1.-smoothstep(radius-.065,radius+.03,absf(p.x)))*(1.-smoothstep(.14,.56,p.z*scale.z))
	var span := 1.59 if _institute else (.76 if _swing else 1.09)
	var side := 1. - smoothstep(span - .06, span + .05, absf(p.x))
	if _shop or landmark in ["academy","arena","museum"]:
		return side * _step * (1.-smoothstep(.18,.43,p.z))
	if _institute:
		return side * (.15 * (1.-smoothstep(1.275,1.411,p.z)) + .12 * (1.-smoothstep(1.04,1.215,p.z)) + .141 * (1.-smoothstep(.83,.979,p.z)))
	return side * (.126 * (1.-smoothstep(.746,.887,p.z)) + .106 * (1.-smoothstep(.56,.72,p.z)))
