extends RefCounted
## The 12 underground maps close the tops of inaccessible rock with flat
## black quads. Reuse exactly that footprint. Interior seams share vertices,
## the outer lip stays at its original elevation and no colliders are added.
const FACETS := preload("res://shaders/outcrop.gdshader")
const STEP := .9
const CORNERS := [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.ONE, Vector2i.DOWN]

var _inputs: Array[MeshInstance3D] = []
var _grid: Dictionary = {}
var _base: Vector3
var _squares: int
var _layers: int
var _valid := true

func collect(piece: MeshInstance3D, local: Transform3D) -> void:
	var bounds := local * piece.mesh.get_aabb()
	if _inputs.is_empty():
		_base = bounds.position
		_layers = piece.layers
	var rel := (bounds.position - _base) / STEP
	var shape := bounds.size / STEP
	if rel.distance_to(rel.round())>.005 or shape.distance_to(shape.round())>.005 \
			or absf(rel.y)>.005 or shape.y>.005 or shape.x<.99 or shape.z<.99 or piece.layers!=_layers:
		_valid = false
		return
	_inputs.append(piece)
	for z in range(roundi(rel.z),roundi(rel.z+shape.z)):
		for x in range(roundi(rel.x),roundi(rel.x+shape.x)):
			_grid[Vector2i(x,z)] = true
			_squares += 1

func mount(parent: Node3D, kind: int) -> void:
	if not _valid or _grid.is_empty():return
	var knots := {}
	var counts := {}
	for tile: Vector2i in _grid:
		for step: Vector2i in CORNERS:
			var corner := tile + step
			counts[corner] = counts.get(corner,0) + 1
	var points := PackedVector3Array()
	var values := PackedVector2Array()
	var indices := PackedInt32Array()
	# Use a private stream so the roof has no effect on encounters or drops.
	var rng := RandomNumberGenerator.new()
	rng.seed = 541 + _grid.size()
	for corner: Vector2i in counts:
		var inner: bool = counts[corner]==4
		var offset := Vector3(corner.x * STEP,0.,corner.y * STEP)
		if inner:
			offset += Vector3(rng.randf_range(-.121,.121),rng.randf_range(.011,.128),rng.randf_range(-.121,.121))
		knots[corner] = points.size()
		points.append(_base+offset)
		values.append(Vector2(float(inner),rng.randf()))
	for tile: Vector2i in _grid:
		var center := points.size()
		var offset := Vector3(tile.x*STEP+rng.randf_range(.306,.594),
			rng.randf_range(.022,.186),tile.y*STEP+rng.randf_range(.306,.594))
		points.append(_base+offset)
		values.append(Vector2(.783,rng.randf()))
		for i in 4:
			indices.append(center)
			indices.append(knots[tile+CORNERS[i]])
			indices.append(knots[tile+CORNERS[(i+1)%4]])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = values
	arrays[Mesh.ARRAY_INDEX] = indices
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if surface.get_surface_count()!=1:return
	var finish := ShaderMaterial.new()
	finish.shader = FACETS
	finish.set_shader_parameter("kind",kind)
	var ceiling := MeshInstance3D.new()
	ceiling.name = "Outcrop"
	ceiling.mesh = surface
	ceiling.material_override = finish
	ceiling.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ceiling.layers = _layers
	parent.add_child(ceiling)
	for mask in _inputs:mask.hide()
	parent.set_meta("outcrop",{"tiles":_grid.size(),"covered":_squares,"masks":_inputs.size()})
