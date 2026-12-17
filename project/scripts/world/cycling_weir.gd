extends Node3D
## A visible breakwater along the existing impassable seam between the two canals.
func _ready() -> void:
	var stone := SphereMesh.new()
	stone.radial_segments = 7
	stone.rings = 3
	var batch := SurfaceTool.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1617
	for i in 14:
		var h := rng.randf_range(0.51, 0.91)
		var scale_v := Vector3(rng.randf_range(0.70, 1.01), h, rng.randf_range(0.91, 1.31))
		var axes := Basis(Vector3.UP, rng.randf_range(-0.28, 0.28)) * Basis.from_scale(scale_v)
		var offset := Vector3(i * 0.43, -0.16, rng.randf_range(-0.10, 0.10))
		batch.append_from(stone, 0, Transform3D(axes, offset))
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("485558")
	material.roughness = 0.94
	batch.set_material(material)
	var rocks := MeshInstance3D.new()
	rocks.mesh = batch.commit()
	add_child(rocks)
