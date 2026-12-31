extends SceneTree
## Run without a graphics device. No input, save or model resources involved.
const Route := preload("res://scripts/coast/regatta.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("COAST_RACE_FAIL ",message)
		failures += 1

func _initialize() -> void:
	var ref := 0.
	for hz in [15.,30.,60.,120.,144.]:
		var r := Route.new(2)
		var last := 0.
		for mark in r.markers:
			check(mark.at>last and mark.at<Route.END,"ordered route")
			last = mark.at
		for i in int(hz*80.):
			r.step(1./hz,0.,false)
			if r.done: break
		if ref==0.: ref=r.time
		check(r.done and r.stage==2 and r.splits.size()==2,"finish all segments")
		check(absf(ref-r.time)<.002,"frame independent clock")
		check(r.stamps.size()==330,"ghost checkpoint count")
		print("COAST_RACE_HZ ",hz," time=",r.time," shards=",r.shards," gates=",r.gates)
	for team in 3:
		var r := Route.new(team)
		var first := true
		for i in 6100:
			if r.done: break
			var lane := 0.
			for k in range(r._next,r.markers.size()):
				if r.markers[k].kind!=Route.Kind.REEF:
					lane = r.markers[k].x
					break
			var steer := clampf((lane-r.across-r.velocity*.061)*1.48,-1.,1.)
			r.step(1./60.,steer,i%3==0 and r.charge>=Route.PRICE and r.turbo<=.015)
			if first and r.turbo>0.:
				first = false
				check(r.charge < 19.,"boost consumes energy")
			check(absf(r.across)<=Route.EDGE,"track bounds")
		check(r.done and r.time<ref and r.form==2 and r.knocks==0,"fast line and forms")
		check(r.collected==r.markers.size()-6 and r.gates==9,"all checkpoints collected")
		print("COAST_RACE_FAST ",team," time=",r.time," gates=",r.gates," chain=",r.best_streak," hits=",r.knocks)
	var barrier := Route.new()
	for j in 4000:
		var lane := 0.
		for k in range(barrier._next,barrier.markers.size()):
			if barrier.markers[k].kind==Route.Kind.REEF:
				lane=barrier.markers[k].x
				break
		barrier.step(1./30.,clampf(lane-barrier.across,-1.,1.),false)
		if barrier.done:break
	check(barrier.knocks==6 and barrier.done,"obstacles have a penalty, never strand the player")
	var c := Route.new()
	for j in 400:
		c.step(.02,1.,true)
	check(c.across==Route.EDGE and c.turbo<=0.,"no retrigger from a held tap")
	print("COAST_RACE_PHYSICS_DONE failures=",failures)
	quit(1 if failures else 0)
