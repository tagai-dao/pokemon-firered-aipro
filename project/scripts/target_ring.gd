extends MeshInstance3D




const BodySize: = preload("res://scripts/combat/body_size.gd")
const COLOR: = Color(1.0, 0.83, 0.24)
const INNER_COLOR: = Color(1.0, 0.96, 0.76)
const MIN_R: = 0.5
const MAX_R: = 1.8
const BAND: = 0.085
const SNAP_SECS: = 0.15

var _t: = 0.0
var _body: Node3D



static func make(body: Node3D) -> MeshInstance3D:
	var ring: MeshInstance3D = load("res://scripts/target_ring.gd").new()
	ring.name = "TargetRing"
	var outer: = clampf(BodySize.radius(String(body.get("species"))) * 1.35, MIN_R, MAX_R)
	var torus: = TorusMesh.new()
	torus.inner_radius = outer - BAND
	torus.outer_radius = outer
	torus.rings = 44
	torus.ring_segments = 8
	ring.mesh = torus
	var mat: = StandardMaterial3D.new()
	mat.albedo_color = COLOR
	mat.emission_enabled = true
	mat.emission = COLOR
	mat.emission_energy_multiplier = 1.25
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = Vector3(0, 0.055, 0)

	# Dark grounding contrast halo so the gold reticle reads crisply over bright terrain
	var halo: = MeshInstance3D.new()
	var halo_torus: = TorusMesh.new()
	halo_torus.inner_radius = outer - BAND - 0.03
	halo_torus.outer_radius = outer + 0.04
	halo_torus.rings = 44
	halo_torus.ring_segments = 6
	halo.mesh = halo_torus
	var halo_mat: = StandardMaterial3D.new()
	halo_mat.albedo_color = Color(0.03, 0.05, 0.1, 0.48)
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo.material_override = halo_mat
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.position = Vector3(0, -0.015, 0)
	ring.add_child(halo)

	# Sleek inner accent ring for Switch-era precision lock-on feel
	var inner: = MeshInstance3D.new()
	var inner_torus: = TorusMesh.new()
	inner_torus.inner_radius = maxf(outer * 0.80 - 0.028, 0.16)
	inner_torus.outer_radius = maxf(outer * 0.80, 0.19)
	inner_torus.rings = 40
	inner_torus.ring_segments = 6
	inner.mesh = inner_torus
	var inner_mat: = StandardMaterial3D.new()
	inner_mat.albedo_color = Color(INNER_COLOR.r, INNER_COLOR.g, INNER_COLOR.b, 0.78)
	inner_mat.emission_enabled = true
	inner_mat.emission = INNER_COLOR
	inner_mat.emission_energy_multiplier = 0.85
	inner_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	inner_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inner.material_override = inner_mat
	inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inner.position = Vector3(0, 0.005, 0)
	ring.add_child(inner)

	ring._body = body
	ring.add_to_group("target_ring")
	body.add_child(ring)
	ring._sync_xz()
	return ring


func _sync_xz() -> void :
	if not is_instance_valid(_body) or not _body.is_inside_tree():
		return
	var sprite := _body.get("sprite") as Node3D
	if sprite == null:
		sprite = _body.get_node_or_null("Sprite3D") as Node3D
	var target_x := 0.0
	var target_z := 0.0
	if sprite != null:
		target_x = sprite.position.x
		target_z = sprite.position.z
		var model := sprite.get_node_or_null("AIPROModel") as Node3D
		if model != null and model.visible:
			var motion := model.get_node_or_null("Motion") as Node3D
			var track: Node3D = motion if (motion != null and motion.is_inside_tree()) else model
			if track.is_inside_tree():
				var local_pos := _body.to_local(track.global_position)
				target_x = local_pos.x
				target_z = local_pos.z
	position = Vector3(target_x, 0.055, target_z)


func _process(delta: float) -> void :
	_sync_xz()
	_t += delta
	var pulse: = 1.0 + 0.045 * sin(_t * 5.0)
	var snap: = 1.0 + 0.45 * maxf(0.0, 1.0 - _t / SNAP_SECS)
	scale = Vector3(pulse * snap, 1.0, pulse * snap)
	rotation.y += delta * 0.65
