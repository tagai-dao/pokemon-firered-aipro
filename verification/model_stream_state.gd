extends SceneTree
## Exercise the production loader with only its Web pack transport replaced.
## A one-frame delay lets a battle, story fade or outfit swap update the rig
## while the original sprite is still responsible for rendering.

var failures := 0

func _initialize() -> void:
	ProjectSettings.set_setting("aipro/league_online_enabled", false)
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL model stream ", label)

func _run() -> void:
	var actor := GDScript.new()
	var source := FileAccess.get_file_as_string("res://scripts/aipro_model_visual.gd")
	actor.source_code = source.replace("WebRegion.", "DelayedPack.") + """
class DelayedPack:
	static var mounted := {}
	static func available(_key: String) -> bool:
		return true
	static func ensure(_key: String, _optional: bool) -> bool:
		await Engine.get_main_loop().process_frame
		return true
"""
	if actor.reload() != OK:
		quit(1)
		return
	var owner := Node3D.new()
	root.add_child(owner)
	var sprite := Sprite3D.new()
	sprite.layers = 5
	owner.add_child(sprite)
	var rig: Node3D = actor.attach(sprite, "Pikachu", 1.0, false, true)
	check(rig.is_in_group("pending_web_model") and sprite.layers == 5 and not rig.visible, "sprite fallback")
	rig.set_enabled(false)
	var second := Sprite3D.new()
	owner.add_child(second)
	var live: Node3D = actor.attach(second, "Pikachu", 1.0, false, true)
	# An outfit/species switch may detach the old rig before its pack arrives.
	var replaced := Sprite3D.new()
	replaced.layers = 3
	owner.add_child(replaced)
	var retired: Node3D = actor.attach(replaced, "Eevee", 1.0, false, true)
	replaced.remove_child(retired)
	var current: Node3D = actor.attach(replaced, "Pikachu", 1.0)
	current.set_enabled(true)
	actor.set_subject_opacity(0.4, replaced)
	var sight := Vector4(1, 2, 3, 0.87)
	var flash := Color(0.1, 0.3, 0.8)
	live.protect_fighter(sight, true)
	live.trigger_hit_flash(0.75, flash)
	live.clear_sight(0.28)
	actor.set_subject_opacity(0.0, second)
	await process_frame
	check(not retired._model_ready and not retired._enabled, "detached rig reactivated")
	retired.free()
	check(current._enabled and current.visible and replaced.layers == 0, "replacement visibility")
	check(current.scale.is_equal_approx(Vector3.ONE * 0.4), "fade progress before mount")
	current.set_enabled(false)
	check(replaced.layers == 3, "replacement preserved original sprite layers")
	check(rig._model_ready and not rig._enabled and sprite.layers == 5, "late completion overrode disable")
	check(live._model_ready and not live.is_in_group("pending_web_model"), "load completion")
	check(live._enabled and second.layers == 0 and not live.visible, "late model ignored fade-out")
	check(not live._cel_mats.is_empty(), "missing materials")
	live.protect_fighter(sight, true)
	var mat: ShaderMaterial = live._cel_mats[0]
	check(mat.get_shader_parameter("controlled_body") == true, "controlled highlight")
	check(mat.get_shader_parameter("fighter_sightline") == sight, "occlusion protection")
	check(mat.get_shader_parameter("hit_flash_color") == flash, "pending impact color")
	check(mat.get_shader_parameter("hit_flash") == live._hit_flash, "pending impact strength")
	check(is_equal_approx(mat.get_shader_parameter("crowd_fade"), 0.28), "crowd fade")
	actor.set_subject_opacity(1.0, second)
	check(live.visible and live.scale.is_equal_approx(Vector3.ONE), "fade-in")
	live.protect_fighter(Vector4.ZERO, false)
	check(mat.get_shader_parameter("controlled_body") == false and mat.get_shader_parameter("fighter_sightline") == Vector4.ZERO, "release control")
	rig.set_enabled(true)
	check(rig.visible and sprite.layers == 0, "enable after load")
	rig.set_enabled(false)
	check(not rig.visible and sprite.layers == 5, "restore sprite layers")
	owner.free()
	print("MODEL_STREAM_STATE failures=", failures)
	quit(1 if failures else 0)
