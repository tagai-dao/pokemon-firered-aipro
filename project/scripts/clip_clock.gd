extends RefCounted
## Switch between event-driven sampling and free playback without losing phase.
static func apply(player: AnimationPlayer, clip: StringName, changed: bool, blend: float, phase: float, progress: float) -> void:
	var manual := progress >= 0.0
	var length := player.get_animation(clip).length
	if changed:
		player.play(clip, blend, 0.0 if manual else 1.0)
		if phase >= 0.0 and not manual:
			player.seek(phase * length)
	elif manual != bool(player.get_meta(&"manual_clock", false)):
		var position := player.current_animation_position
		player.play(clip, 0.0, 0.0 if manual else 1.0)
		if not manual:
			player.seek(position if position < length else 0.0, true)
	if changed or manual != bool(player.get_meta(&"manual_clock", false)):
		player.set_meta(&"manual_clock", manual)
	if manual:
		player.seek(length * clampf(progress, 0.0, 1.0), true)
