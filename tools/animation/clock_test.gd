extends SceneTree
const Clock = preload("../../project/scripts/clip_clock.gd")

func _initialize():
	call_deferred("run")

func run():
	var player := AnimationPlayer.new()
	root.add_child(player)
	var lib := AnimationLibrary.new()
	for key in ["Walk","Run"]:
		var anim := Animation.new()
		anim.length = 2 if key=="Walk" else 1
		anim.loop_mode = Animation.LOOP_LINEAR
		lib.add_animation(key,anim)
	player.add_animation_library("",lib)
	Clock.apply(player,"Walk",true,0,0.25,-1)
	player.advance(0.25)
	assert(is_equal_approx(player.current_animation_position,0.75))
	Clock.apply(player,"Run",true,0.1,player.current_animation_position/2,-1)
	player.advance(0.125)
	assert(is_equal_approx(player.current_animation_position,0.5))
	for fps in [30,60,120]:
		Clock.apply(player,"Run",false,0,-1,0.25)
		player.advance(0.2)
		assert(is_equal_approx(player.current_animation_position,0.25))
		Clock.apply(player,"Run",false,0,-1,-1)
		for i in fps/2:
			player.advance(1.0/fps)
		assert(is_equal_approx(player.current_animation_position,0.75))
	print("PASS clip clock")
	quit()
