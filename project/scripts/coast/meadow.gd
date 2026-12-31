extends RefCounted
## Instanced three-dimensional verge. Seeded by zone, sampled away from roads,
## water, terraces and doorsteps. The prescribed encounter rectangles remain intact.
const PathMask := preload("res://scripts/world/terrain/path_mask.gd")
const Props := preload("res://scripts/world/props.gd")
const PAINT := preload("res://shaders/coast_sward.gdshader")
const CELL := 8.0
const MOWER := 0.375
const TURF := 0
const BORDER := 1
const BLOOM := 2
const SHRUB := 3
static var _kit: Array[Mesh] = []
static var _paint: ShaderMaterial

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, bottom: Color, top: Color) -> void:
	st.set_normal((c - a).cross(b - a).normalized())
	st.set_color(bottom)
	st.add_vertex(a)
	st.add_vertex(b)
	st.set_color(top)
	st.add_vertex(c)

static func _make(kind: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 174 + kind
	var count: int = [14, 12, 9, 28][kind]
	var dark := Color("547432").srgb_to_linear()
	var cool := Color("50913b").srgb_to_linear()
	var light := Color("aecf42").srgb_to_linear()
	if kind == SHRUB:
		dark = Color("1a452e").srgb_to_linear()
		cool = Color("428238").srgb_to_linear()
		light = Color("8fc039").srgb_to_linear()
	for i in count:
		var a := 2.399963 * i
		var s := sqrt(float(i) / count)
		var out := Vector3(cos(a), 0., sin(a))
		var at := out * s * (.23 if kind == SHRUB else .79) - Vector3.UP * .05
		var side := out.cross(Vector3.UP).rotated(Vector3.UP, rng.randf_range(-1.05,1.05))
		side *= rng.randf_range(.041,.093) * (1.42 if kind == SHRUB else 1.0)
		var stem := Vector3.UP * (rng.randf_range(.68,1.16) - s * .27)
		var bend := out * rng.randf_range(.14,.54)
		var tint := cool.lerp(light, rng.randf_range(.18,.97))
		if kind == TURF:
			_tri(st, at - side, at + side, at + stem + bend, dark, tint)
		else:
			var base := at + stem*.38 + bend*.24
			var tip := at + stem + bend
			_tri(st, at, base + side, base - side, dark, cool)
			_tri(st, base - side, base + side, tip, cool, tint)
	if kind == BLOOM:
		for j in 3:
			var a := 2.4*j
			var center := Vector3(cos(a)*.31, .79+.135*j, sin(a)*.31)
			var base := Vector3(center.x*.6, 0., center.z*.6)
			_tri(st,base+Vector3.LEFT*.034,base+Vector3.RIGHT*.034,center, dark,cool)
			var axis := Vector3(.39*sin(a),.75,.56*cos(a)).normalized()
			var offset := axis.cross(Vector3.RIGHT).normalized()*.132
			var white := Color("fff5d4").srgb_to_linear() if j != 1 else Color("ffb25a").srgb_to_linear()
			for k in 6:
				var radial := offset.rotated(axis, TAU*k/6.)
				var side := radial.cross(axis)*.355
				var petal := center+radial+axis*.036
				_tri(st, petal-side, petal+side, center, white, Color("f4a42a").srgb_to_linear())
				_tri(st, petal+side, petal-side, petal+radial*.23, white, white)
	st.index()
	return st.commit()

static func _register(regions: Dictionary, box: Rect2) -> void:
	var lower := Vector2i((box.position / CELL).floor())
	var upper := Vector2i((box.end / CELL).floor())
	for u in range(lower.x,upper.x+1):
		for v in range(lower.y,upper.y+1):
			var address := Vector2i(u,v)
			if not regions.has(address):
				regions[address] = []
			regions[address].append(box)

static func _beds(data: Dictionary) -> Dictionary:
	var regions := {}
	if data.get("id","")=="pallet_town":
		_register(regions,Rect2(11.45,-3.42,10.71,2.82))
	for r in data.get("paths",[]):
		_register(regions, Rect2(r[0], r[1], r[2], r[3]).grow(-.04))
	for kind in ["water","paving","bridges","courts"]:
		for b in data.get(kind,[]):
			var r: Array = b.get("rect",[]) if b is Dictionary else b
			if r.size() >= 4:
				_register(regions, Rect2(r[0],r[1],r[2],r[3]).grow(.09))
	for b in data.get("buildings",[]):
		var f: Array = b.get("footprint",[])
		if f.size()==4:
			_register(regions,Rect2(f[0],f[1],f[2],f[3]).grow(.12))
			_register(regions,Rect2(b.pos[0]+b.get("door_dx",0.)-1.,f[1]+f[3]-.06,2.,1.32))
		else:
			_register(regions,Rect2(b.pos[0]-2.4,b.pos[1]-2.0,4.8,4.1))
	for b in data.get("tall_grass",[]):
		if b.has("pos") and b.has("size"):
			var size := Vector2(b.size[0],b.size[1])
			_register(regions,Rect2(Vector2(b.pos[0],b.pos[1])-size*.5,size))
	return regions

static func _add(rows: Dictionary, kind: int, p: Vector3, width: float, height: float, a: float) -> void:
	var key := Vector3i(floori(p.x / CELL),kind,floori(p.z / CELL))
	if not rows.has(key):
		rows[key] = []
	var c := cos(a) * width
	var s := sin(a) * width
	rows[key].append_array([c,0.,s,p.x-(key.x+.5)*CELL, 0.,height,0.,p.y, -s,0.,c,p.z-(key.z+.5)*CELL])

static func sample(data: Dictionary, small: bool) -> Dictionary:
	var rows := {}
	var r: Array = data.rect
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(data.id)+"/coast/plants")
	var patch := FastNoiseLite.new()
	patch.seed = 9532
	patch.frequency = .27
	patch.fractal_octaves = 2
	var regions := _beds(data)
	# Reuse hand-planted patches. Thin these dense drifts before adding grass
	# between them, to avoid turning the ground plane into a wall of flowers.
	var flowers := 0
	var beds := 0
	for item in data.get("foliage_cards",[]):
		var x := float(item.pos[0])
		var z := float(item.pos[1])
		var h := float(item.height)
		if data.id=="pallet_town" and x>=11.45 and absf(z+2.0)<1.28:continue
		var wall := bool(item.get("wall_cover",false))
		var planter := bool(item.get("planter",false))
		var bloom := int(item.frame) >= 4 and not wall
		var zone := patch.get_noise_2d(x,z)
		if not planter and not wall and rng.randf() > (.35 if small else .69) + zone*.33:
			continue
		var kind := SHRUB if wall else (BLOOM if bloom and (planter or zone > .13) else BORDER)
		h = clampf(h, .12, .69) * (.83 if kind == BORDER else 1.)
		if kind == BLOOM:
			flowers += 1
			beds += int(planter)
		_add(rows,kind,Vector3(x,float(item.y)+.005,z), h * (1.4 if wall else 1.13), h, rng.randf()*TAU)
	var step := MOWER * (1.58 if small else 1.)
	if data.id in ["viridian_city", "route_2", "pewter_city", "route_22", "viridian_forest"]:
		step *= 1.6 if data.id == "route_2" else 1.34
	elif data.id in preload("res://scripts/coast/districts.gd").EAST:
		step *= 1.72 if data.id=="fuchsia_city" else 1.46
	var terrain: Array = data.get("plateaus", [])
	for u in ceili(float(r[2]) / step):
		for v in ceili(float(r[3]) / step):
			var pt := Vector2(float(r[0])+step*(u+rng.randf()),float(r[1])+step*(v+rng.randf()))
			var blocked := false
			for box: Rect2 in regions.get(Vector2i((pt/CELL).floor()),[]):
				if box.has_point(pt):
					blocked = true
					break
			if blocked:
				continue
			var density := patch.get_noise_2d(pt.x,pt.y)
			if density < -.46:
				continue
			var h := rng.randf_range(.088,.196) * (1. + density*.52)
			var y := 0.0 if terrain.is_empty() else PathMask.height_at(data,pt.x,pt.y)
			_add(rows,TURF,Vector3(pt.x,y,pt.y),rng.randf_range(.19,.32),h,rng.randf()*TAU)
	for k in rows:
		rows[k] = PackedFloat32Array(rows[k])
	return {"rows": rows, "flowers": flowers, "beds": beds}

static func display(host: Node3D, sampled: Dictionary, tick: Callable) -> int:
	if _kit.is_empty():
		_paint = ShaderMaterial.new()
		_paint.shader = PAINT
		for i in 4:
			_kit.append(_make(i))
	var amount := 0
	host.set_meta("flower_sprites", sampled.flowers)
	host.set_meta("planter_flower_sprites",sampled.beds)
	for k in sampled.rows:
		var values: PackedFloat32Array = sampled.rows[k]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _kit[k.y]
		mm.instance_count = values.size()/12
		mm.buffer = values
		var field := MultiMeshInstance3D.new()
		field.name = "Meadow_%d_%d_%d" % [k.x,k.y,k.z]
		field.multimesh = mm
		field.material_override = _paint
		field.position = Vector3((k.x+.5)*CELL,0.,(k.z+.5)*CELL)
		field.extra_cull_margin = .28
		field.visibility_range_end = 28. if k.y == TURF else 36.
		field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Props.pallet_decor(field,true)
		host.add_child(field)
		amount += mm.instance_count
		if tick.is_valid() and not await tick.call():
			return amount
	return amount
