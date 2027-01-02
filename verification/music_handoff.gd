extends SceneTree

var music
var overlap := 0

func _initialize() -> void:
	call_deferred("_check")

func _sample(seconds: float) -> void:
	var until := Time.get_ticks_msec() + roundi(seconds * 1000)
	while Time.get_ticks_msec() < until:
		await process_frame
		var active := 0
		for child in music.get_children():
			if child is AudioStreamPlayer and child.bus == &"Music" and child.playing \
					and not child.stream_paused and child.volume_db > -48.0:
				active += 1
		if active > 1:
			overlap += 1

func _check() -> void:
	music = root.get_node("Audio")
	music.set_area_music("music/pallet_town", 0.0)
	await _sample(0.1)
	assert(music.current_music == "music/pallet_town")
	music.set_area_music("music/route_1", 0.6)
	await _sample(0.8)
	print("map transition overlapping frames: ",overlap)
	assert(music.current_music == "music/route_1")
	music.push_music("test", "music/battle_wild", 0.2)
	await _sample(0.04)
	music.pop_music("test", 0.2)
	await _sample(0.35)
	assert(music.current_music == "music/route_1")
	music.jingle("music/badge_get")
	await _sample(0.22)
	music.set_area_music("music/pallet_town", 0.08)
	music.clear_jingles()
	await _sample(0.8)
	assert(not music._jingle_active)
	assert(music.current_music == "music/pallet_town")
	assert(music._music_player.playing and not music._music_player.stream_paused)
	music.jingle("music/badge_get")
	music.clear_jingles()
	await _sample(0.2)
	assert(not music._jingle_active and not music._jingle.playing)
	assert(music._music_player.playing and not music._music_player.stream_paused)
	music.push_music("test", "music/battle_wild", 0.2)
	await _sample(0.35)
	assert(music.current_music == "music/battle_wild")
	music.pop_music("test", 0.2)
	await _sample(0.35)
	assert(music.current_music == "music/pallet_town")
	music.stop_music(0.1)
	await _sample(0.2)
	assert(music.current_music == "")
	var rain = load("res://scripts/world/rain.gd").new()
	root.add_child(rain)
	assert(not rain._audio.playing)
	rain._set_audio(0.8)
	assert(rain._audio.playing)
	rain._set_audio(0.0)
	assert(not rain._audio.playing)
	rain.queue_free()
	print("battle return, cancelled jingle and rain start/stop passed")
	print("total overlapping frames: ",overlap)
	await preload("audio_shutdown.gd").drain(self)
	quit(0 if overlap == 0 else 1)
